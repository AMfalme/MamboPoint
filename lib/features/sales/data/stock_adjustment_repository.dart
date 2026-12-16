import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../core/constants/firestore_paths.dart';
import '../../../core/utils/error_mapper.dart';
import '../../../models/product.dart';
import 'sale_models.dart';

/// Manual stock adjustments + movement history. [adjustStock] mirrors
/// `SaleRepository`: re-reads live stock in a transaction, recomputes
/// there (UI snapshots never trusted), commits stock update + movement
/// atomically, and is idempotent per caller-supplied adjustment id.
/// Rules require canAdjustStock (owner/admin/manager/inventory_manager).
class StockAdjustmentRepository {
  StockAdjustmentRepository(this._firestore);

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> _movementsRef(String businessId) =>
      _firestore.collection(FirestorePaths.inventoryMovements(businessId));

  /// Applies a manual adjustment. [enteredQuantity]: delta for
  /// increase/decrease, counted on-hand for correction.
  Future<InventoryMovement> adjustStock({
    required String businessId,
    required String productId,
    required AdjustmentType type,
    required int enteredQuantity,
    required AdjustmentReason reasonCode,
    String? notes,
    String? reference,
    required String adjustedBy,
    required String adjustmentId,
  }) async {
    if (businessId.trim().isEmpty || productId.trim().isEmpty) {
      throw const AppException(
        userMessage: 'We could not start this adjustment. Please try again.',
        code: 'invalid-adjustment',
      );
    }
    if (adjustedBy.trim().isEmpty) {
      throw const AppException(
        userMessage: ErrorMessages.sessionExpired,
        code: 'no-session',
      );
    }
    if (adjustmentId.trim().isEmpty) {
      throw const AppException(
        userMessage: 'We could not start this adjustment. Please try again.',
        code: 'missing-adjustment-id',
      );
    }
    final String trimmedNotes = (notes ?? '').trim();
    if (trimmedNotes.length > 500) {
      throw const AppException(
        userMessage: 'Adjustment notes are too long.',
        code: 'invalid-adjustment-notes',
      );
    }
    final String trimmedReference = (reference ?? '').trim();
    if (trimmedReference.length > 64) {
      throw const AppException(
        userMessage: 'Adjustment reference is too long.',
        code: 'invalid-adjustment-reference',
      );
    }

    final DocumentReference<Map<String, dynamic>> productRef = _firestore
        .collection(FirestorePaths.products(businessId))
        .doc(productId);
    final DocumentReference<Map<String, dynamic>> movementRef = _movementsRef(
      businessId,
    ).doc(adjustmentId);

    String step = 'step0:prepare';
    try {
      return await _firestore.runTransaction<InventoryMovement>((
        Transaction transaction,
      ) async {
        step = 'step1:check-existing-movement';
        final DocumentSnapshot<Map<String, dynamic>> existing =
            await transaction.get(movementRef);
        if (existing.exists) {
          return InventoryMovement.fromDocument(existing);
        }

        step = 'step2:read-product $productId';
        final DocumentSnapshot<Map<String, dynamic>> snapshot =
            await transaction.get(productRef);
        if (!snapshot.exists) {
          throw const AppException(
            userMessage: 'That product is no longer available.',
            code: 'product-not-found',
          );
        }
        final Product product = Product.fromDocument(snapshot);
        final int previousStock = product.stockQuantity;

        step = 'step3:validate-adjustment';
        final ({int delta, int resulting})? computed = computeAdjustment(
          previousStock: previousStock,
          type: type,
          entered: enteredQuantity,
        );
        if (computed == null) {
          throw AppException(
            userMessage: type == AdjustmentType.correction
                ? 'The counted quantity matches the current stock '
                      '($previousStock). Nothing to adjust.'
                : enteredQuantity < 1
                ? 'Enter a quantity of at least 1.'
                : 'That adjustment would make stock negative. '
                      'Only $previousStock available.',
            code: 'invalid-adjustment-quantity',
          );
        }

        step = 'step4:write-stock-and-movement';
        // `stockAdjustmentId` links this write to the movement below:
        // the product rule's adjustment branch requires the movement
        // in the same transaction (getAfter), so stock can never move
        // without its audit record. Normal product writes emit null.
        transaction.update(productRef, <String, dynamic>{
          'stockQuantity': computed.resulting,
          'updatedAt': FieldValue.serverTimestamp(),
          'updatedBy': adjustedBy.trim(),
          'stockAdjustmentId': adjustmentId,
        });

        final InventoryMovement movement = InventoryMovement(
          id: adjustmentId,
          businessId: businessId,
          productId: product.id,
          saleId: '',
          quantityDelta: computed.delta,
          resultingStock: computed.resulting,
          reason: InventoryMovement.reasonAdjustment,
          createdBy: adjustedBy.trim(),
          previousStock: previousStock,
          adjustmentType: type,
          reasonCode: reasonCode,
          notes: trimmedNotes.isEmpty ? null : trimmedNotes,
          reference: trimmedReference.isEmpty ? null : trimmedReference,
        );
        transaction.set(
          movementRef,
          movement.toMap()..['createdAt'] = FieldValue.serverTimestamp(),
        );
        return movement;
      });
    } on AppException {
      rethrow;
    } catch (error, stackTrace) {
      final String? firebaseCode = error is FirebaseException
          ? error.code
          : null;
      logError(
        error,
        stackTrace,
        context:
            'StockAdjustmentRepository.adjustStock '
            '[diagnostic step=$step firebaseCode=${firebaseCode ?? 'n/a'}]',
        data: <String, Object?>{
          'businessId': businessId,
          'productPath': FirestorePaths.products(businessId),
          'productId': productId,
          'adjustmentId': adjustmentId,
          'type': type.value,
        },
      );
      final AppException mapped = mapError(
        error,
        fallbackMessage:
            'We could not record this adjustment. Please try again.',
      );
      if (firebaseCode != null &&
          mapped.code != firebaseCode &&
          mapped.technicalMessage == null) {
        throw AppException(
          userMessage: mapped.userMessage,
          technicalMessage: error.toString(),
          code: firebaseCode,
        );
      }
      throw mapped;
    }
  }

  /// One page of adjustment movements, newest first. Query:
  /// `reason == 'adjustment'` + `createdAt desc` (composite index in
  /// `firestore.indexes.json`). Date-range refinement is client-side.
  Future<({List<InventoryMovement> movements, Object? cursor, bool hasMore})>
  fetchAdjustments({
    required String businessId,
    int limit = 50,
    Object? cursor,
  }) async {
    String step = 'step0:prepare';
    try {
      step = 'step1:query-adjustments';
      Query<Map<String, dynamic>> query = _movementsRef(businessId)
          .where('reason', isEqualTo: InventoryMovement.reasonAdjustment)
          .orderBy('createdAt', descending: true);
      if (cursor is DocumentSnapshot<Map<String, dynamic>>) {
        query = query.startAfterDocument(cursor);
      }
      final QuerySnapshot<Map<String, dynamic>> snapshot = await query
          .limit(limit + 1)
          .get();
      final List<InventoryMovement> movements = snapshot.docs
          .map(InventoryMovement.fromDocument)
          .toList(growable: false);
      final bool hasMore = movements.length > limit;
      final List<InventoryMovement> page = hasMore
          ? movements.sublist(0, limit)
          : movements;
      return (
        movements: page,
        cursor: snapshot.docs.isEmpty
            ? null
            : snapshot.docs[page.isEmpty ? 0 : page.length - 1],
        hasMore: hasMore,
      );
    } catch (error, stackTrace) {
      final String? firebaseCode = error is FirebaseException
          ? error.code
          : null;
      logError(
        error,
        stackTrace,
        context:
            'StockAdjustmentRepository.fetchAdjustments '
            '[diagnostic step=$step firebaseCode=${firebaseCode ?? 'n/a'}]',
        data: <String, Object?>{'businessId': businessId},
      );
      throw mapError(
        error,
        fallbackMessage: 'We could not load stock adjustments.',
      );
    }
  }

  /// Streams recent adjustment movements (live history list).
  Stream<List<InventoryMovement>> watchAdjustments({
    required String businessId,
    int limit = 100,
  }) {
    return _movementsRef(businessId)
        .where('reason', isEqualTo: InventoryMovement.reasonAdjustment)
        .orderBy('createdAt', descending: true)
        .limit(limit)
        .snapshots()
        .map(
          (QuerySnapshot<Map<String, dynamic>> snapshot) => snapshot.docs
              .map(InventoryMovement.fromDocument)
              .toList(growable: false),
        )
        .handleError((Object error, StackTrace stackTrace) {
          logError(
            error,
            stackTrace,
            context: 'StockAdjustmentRepository.watchAdjustments',
          );
          throw mapError(
            error,
            fallbackMessage: 'We could not load stock adjustments.',
          );
        });
  }
}
