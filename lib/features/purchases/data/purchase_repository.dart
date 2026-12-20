import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/firestore_paths.dart';
import '../../../core/providers/firebase_providers.dart';
import '../../sales/data/sale_models.dart';
import 'purchase_models.dart';

final Provider<PurchaseRepository> purchaseRepositoryProvider =
    Provider<PurchaseRepository>((ref) {
  return PurchaseRepository(ref.watch(firestoreProvider));
});

class PurchaseRepository {
  PurchaseRepository(this._firestore);

  final FirebaseFirestore _firestore;

  /// Maximum number of purchase lines allowed.
  ///
  /// Receiving creates two writes per distinct product, plus one purchase
  /// update. This keeps the transaction below Firestore's 500-write limit.
  static const int maxPurchaseLines = 19;

  /// Saves a purchase draft.
  ///
  /// Saving a draft never changes product stock.
  Future<String> saveDraft(Purchase purchase) async {
    if (purchase.businessId.trim().isEmpty) {
      throw ArgumentError('Business ID is required.');
    }

    if (purchase.items.isEmpty ||
        purchase.items.length > maxPurchaseLines) {
      throw ArgumentError(
        'A purchase must contain between 1 and $maxPurchaseLines items.',
      );
    }

    if (purchase.items.any(
      (item) =>
          item.productId.trim().isEmpty ||
          item.quantity <= 0 ||
          item.quantity > 1000000000 ||
          !item.buyingPrice.isFinite ||
          item.buyingPrice < 0,
    )) {
      throw ArgumentError('Purchase contains invalid items.');
    }

    if (purchase.status != 'draft') {
      throw ArgumentError('Only draft purchases can be saved here.');
    }

    final document = _firestore
        .collection(FirestorePaths.purchases(purchase.businessId))
        .doc();

    final data = purchase.toMap();

    data['id'] = document.id;
    data['businessId'] = purchase.businessId;
    data['status'] = 'draft';
    data['receivedAt'] = null;
    data['receivedBy'] = null;
    data['createdAt'] = FieldValue.serverTimestamp();
    data['updatedAt'] = FieldValue.serverTimestamp();

    await document.set(data);

    return document.id;
  }

  /// Streams purchases belonging to a specific business.
  Stream<List<Purchase>> watchPurchases(String businessId) {
    if (businessId.trim().isEmpty) {
      return Stream.error(
        ArgumentError('Business ID is required.'),
      );
    }

    return _firestore
        .collection(FirestorePaths.purchases(businessId))
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map((snapshot) {
      return snapshot.docs.map((doc) {
        return Purchase.fromMap(doc.id, doc.data());
      }).toList();
    });
  }

  /// Receives a draft purchase and increases stock atomically.
  ///
  /// For every distinct product:
  /// - Reads its current stock.
  /// - Increases stock by the purchased quantity.
  /// - Creates an inventory movement.
  ///
  /// The purchase is marked received in the same transaction.
  ///
  /// A purchase cannot be received twice. The status check prevents
  /// duplicate stock increases if the user retries the operation.
  Future<void> receivePurchase({
    required String businessId,
    required String purchaseId,
    required String receivedBy,
  }) async {
    if (businessId.trim().isEmpty) {
      throw ArgumentError('Business ID is required.');
    }

    if (purchaseId.trim().isEmpty) {
      throw ArgumentError('Purchase ID is required.');
    }

    if (receivedBy.trim().isEmpty) {
      throw ArgumentError('Receiving user ID is required.');
    }

    final purchasesRef = _firestore.collection(
      FirestorePaths.purchases(businessId),
    );

    final productsRef = _firestore.collection(
      FirestorePaths.products(businessId),
    );

    final movementsRef = _firestore.collection(
      FirestorePaths.inventoryMovements(businessId),
    );

    final purchaseRef = purchasesRef.doc(purchaseId);

    await _firestore.runTransaction((transaction) async {
      // Read the purchase first.
      final purchaseSnapshot = await transaction.get(purchaseRef);

      if (!purchaseSnapshot.exists) {
        throw StateError('Purchase could not be found.');
      }

      final purchaseData = purchaseSnapshot.data();

      if (purchaseData == null) {
        throw StateError('Purchase data is unavailable.');
      }

      if (purchaseData['businessId'] != businessId) {
        throw StateError('Purchase belongs to another business.');
      }

      if (purchaseData['status'] != 'draft') {
        throw StateError('Only draft purchases can be received.');
      }

      final rawItems = purchaseData['items'];

      if (rawItems is! List || rawItems.isEmpty) {
        throw StateError('Purchase contains no items.');
      }

      if (rawItems.length > maxPurchaseLines) {
        throw StateError('Purchase contains too many items to receive.');
      }

      // Aggregate quantities in case legacy data contains duplicate
      // product lines.
      final Map<String, int> quantities = {};

      for (final rawItem in rawItems) {
        if (rawItem is! Map) {
          throw StateError('Purchase contains an invalid item.');
        }

        final productId = rawItem['productId'];
        final quantity = rawItem['quantity'];

        if (productId is! String ||
            productId.trim().isEmpty ||
            quantity is! int ||
            quantity <= 0) {
          throw StateError('Purchase contains an invalid item.');
        }

        final updatedQuantity =
            (quantities[productId] ?? 0) + quantity;

        if (updatedQuantity > 1000000000) {
          throw StateError('Purchase quantity exceeds the allowed limit.');
        }

        quantities[productId] = updatedQuantity;
      }

      if (quantities.length > maxPurchaseLines) {
        throw StateError('Purchase contains too many distinct products.');
      }

      // Read every product before performing any transaction writes.
      final Map<String, DocumentSnapshot<Map<String, dynamic>>>
          productSnapshots = {};

      for (final productId in quantities.keys) {
        final productRef = productsRef.doc(productId);
        final snapshot = await transaction.get(productRef);

        if (!snapshot.exists) {
          throw StateError(
            'A product in this purchase no longer exists: $productId',
          );
        }

        productSnapshots[productId] = snapshot;
      }

      // Validate all stock calculations before writing anything.
      final Map<String, int> previousStocks = {};
      final Map<String, int> resultingStocks = {};

      for (final entry in quantities.entries) {
        final productId = entry.key;
        final quantity = entry.value;
        final productData = productSnapshots[productId]!.data();

        if (productData == null) {
          throw StateError('Product data is unavailable: $productId');
        }

        final previousStock = productData['stockQuantity'];

        if (previousStock is! int ||
            previousStock < 0 ||
            previousStock > 1000000000) {
          throw StateError('Product has an invalid stock quantity.');
        }

        final resultingStock = previousStock + quantity;

        if (resultingStock > 1000000000) {
          throw StateError(
            'Receiving this purchase would exceed the stock limit.',
          );
        }

        previousStocks[productId] = previousStock;
        resultingStocks[productId] = resultingStock;
      }

      // All reads are complete. Perform the transaction writes.
      for (final entry in quantities.entries) {
        final productId = entry.key;
        final quantity = entry.value;

        final productRef = productsRef.doc(productId);
        final movementId = '${purchaseId}_$productId';
        final movementRef = movementsRef.doc(movementId);

        final previousStock = previousStocks[productId]!;
        final resultingStock = resultingStocks[productId]!;

        transaction.update(productRef, {
          'stockQuantity': resultingStock,
          'updatedAt': FieldValue.serverTimestamp(),
          'updatedBy': receivedBy,
          'stockMovementId': movementId,
        });

        final movement = InventoryMovement(
          id: movementId,
          businessId: businessId,
          productId: productId,
          saleId: '',
          quantityDelta: quantity,
          resultingStock: resultingStock,
          reason: InventoryMovement.reasonPurchaseReceived,
          createdBy: receivedBy,
          previousStock: previousStock,
          purchaseId: purchaseId,
        );

        transaction.set(movementRef, {
          ...movement.toMap(),
          'createdAt': FieldValue.serverTimestamp(),
        });
      }

      transaction.update(purchaseRef, {
        'status': 'received',
        'receivedAt': FieldValue.serverTimestamp(),
        'receivedBy': receivedBy,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    });
  }
}