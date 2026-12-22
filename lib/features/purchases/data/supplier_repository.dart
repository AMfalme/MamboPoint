import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../core/constants/firestore_paths.dart';
import '../../../core/utils/error_mapper.dart';
import '../../../models/supplier.dart';

/// Reads and writes suppliers for the Purchases module.
///
/// Suppliers are stored separately from purchases (spec section) so they
/// can be managed and reused. Reads are tenant-scoped and enforced by
/// `firestore.rules`.
class SupplierRepository {
  SupplierRepository(this._firestore);

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> _suppliersRef(String businessId) =>
      _firestore.collection(FirestorePaths.suppliers(businessId));

  /// Watches suppliers ordered by name.
  ///
  /// A live stream is used because the purchase form's supplier picker must
  /// react to a quick-created supplier without the user leaving the purchase
  /// workflow.
  Stream<List<Supplier>> watchSuppliers({
    required String businessId,
    bool includeInactive = false,
  }) {
    Query<Map<String, dynamic>> query = _suppliersRef(businessId);
    if (!includeInactive) {
      query = query.where('isActive', isEqualTo: true);
    }

    return query
        .orderBy('nameLower')
        .snapshots()
        .map(
          (QuerySnapshot<Map<String, dynamic>> snapshot) =>
              snapshot.docs.map(Supplier.fromDocument).toList(growable: false),
        )
        .handleError(
          (Object error, StackTrace stackTrace) {
            logError(
              error,
              stackTrace,
              context: 'SupplierRepository.watchSuppliers',
            );
            throw mapError(
              error,
              fallbackMessage: ErrorMessages.loadSuppliers,
            );
          },
        );
  }

  /// One-shot read, for callers that cannot await a stream.
  Future<List<Supplier>> fetchSuppliers({
    required String businessId,
    bool includeInactive = false,
  }) async {
    try {
      Query<Map<String, dynamic>> query = _suppliersRef(businessId);
      if (!includeInactive) {
        query = query.where('isActive', isEqualTo: true);
      }

      final QuerySnapshot<Map<String, dynamic>> snapshot = await query
          .orderBy('nameLower')
          .get();

      return snapshot.docs.map(Supplier.fromDocument).toList(growable: false);
    } on AppException {
      rethrow;
    } catch (error, stackTrace) {
      logError(
        error,
        stackTrace,
        context: 'SupplierRepository.fetchSuppliers',
      );
      throw mapError(error, fallbackMessage: ErrorMessages.loadSuppliers);
    }
  }

  /// Resolves a supplier by id.
  Future<Supplier?> getSupplier({
    required String businessId,
    required String supplierId,
  }) async {
    try {
      final DocumentSnapshot<Map<String, dynamic>> doc = await _suppliersRef(
        businessId,
      ).doc(supplierId).get();
      if (!doc.exists) return null;
      return Supplier.fromDocument(doc);
    } on AppException {
      rethrow;
    } catch (error, stackTrace) {
      logError(error, stackTrace, context: 'SupplierRepository.getSupplier');
      throw mapError(error, fallbackMessage: ErrorMessages.loadSuppliers);
    }
  }

  // -------------------------------------------------------------------
  // Writes. Rules: create/update require canManageCategories
  // (owner/admin/manager); hard delete is denied - deactivation only.
  // -------------------------------------------------------------------

  static const int maxNameLength = 120;
  static const int maxContactLength = 120;

  /// Normalized duplicate check: same `nameLower` among suppliers
  /// (active or inactive - a deactivated name stays reserved so it can
  /// be reactivated instead of silently duplicated).
  Future<bool> _nameTaken(
    String businessId,
    String nameLower, {
    String? exceptSupplierId,
  }) async {
    final QuerySnapshot<Map<String, dynamic>> snapshot = await _suppliersRef(
      businessId,
    ).where('nameLower', isEqualTo: nameLower).limit(5).get();
    return snapshot.docs.any(
      (QueryDocumentSnapshot<Map<String, dynamic>> doc) =>
          doc.id != exceptSupplierId,
    );
  }

  /// Creates a supplier. [name] is trimmed; duplicates (case-insensitive)
  /// are rejected with `duplicate-supplier` before any write.
  Future<String> createSupplier({
    required String businessId,
    required String name,
    String? contactPerson,
    String? phone,
    String? email,
    String? address,
    String? notes,
    required String createdBy,
  }) async {
    final String trimmedName = name.trim();
    if (trimmedName.isEmpty || trimmedName.length > maxNameLength) {
      throw const AppException(
        userMessage: 'Enter a supplier name (1-120 characters).',
        code: 'invalid-supplier-name',
      );
    }

    String step = 'step0:prepare';
    try {
      step = 'step1:duplicate-check';
      if (await _nameTaken(businessId, trimmedName.toLowerCase())) {
        throw const AppException(
          userMessage: 'A supplier with this name already exists.',
          code: 'duplicate-supplier',
        );
      }

      step = 'step2:create-supplier';
      final DocumentReference<Map<String, dynamic>> ref = _suppliersRef(
        businessId,
      ).doc();
      await ref.set(
        Supplier(
          id: ref.id,
          name: trimmedName,
          contactPerson: contactPerson,
          phone: phone,
          email: email,
          address: address,
          notes: notes,
        ).toCreateMap(
          uid: createdBy.trim(),
          documentId: ref.id,
          serverTimestamp: FieldValue.serverTimestamp(),
        ),
      );
      return ref.id;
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
            'SupplierRepository.createSupplier '
            '[diagnostic step=$step firebaseCode=${firebaseCode ?? 'n/a'}]',
        data: <String, Object?>{'businessId': businessId},
      );
      throw mapError(error, fallbackMessage: ErrorMessages.saveSupplier);
    }
  }

  /// Updates an existing supplier (full-document write preserving
  /// `createdAt`/`createdBy`). Renames are duplicate-checked.
  Future<void> updateSupplier({
    required String businessId,
    required Supplier supplier,
    required String updatedBy,
  }) async {
    final String trimmedName = supplier.name.trim();
    if (trimmedName.isEmpty || trimmedName.length > maxNameLength) {
      throw const AppException(
        userMessage: 'Enter a supplier name (1-120 characters).',
        code: 'invalid-supplier-name',
      );
    }

    String step = 'step0:prepare';
    try {
      final DocumentReference<Map<String, dynamic>> ref = _suppliersRef(
        businessId,
      ).doc(supplier.id);

      step = 'step1:read-existing';
      final DocumentSnapshot<Map<String, dynamic>> existing = await ref.get();
      if (!existing.exists) {
        throw const NotFoundException();
      }
      final Supplier stored = Supplier.fromDocument(existing);

      step = 'step2:duplicate-check';
      if (trimmedName.toLowerCase() != stored.nameLower &&
          await _nameTaken(
            businessId,
            trimmedName.toLowerCase(),
            exceptSupplierId: supplier.id,
          )) {
        throw const AppException(
          userMessage: 'A supplier with this name already exists.',
          code: 'duplicate-supplier',
        );
      }

      step = 'step3:update-supplier';
      await ref.set(
        supplier
            .copyWith(
              name: trimmedName,
              createdAt: stored.createdAt,
              createdBy: stored.createdBy,
            )
            .toUpdateMap(
              uid: updatedBy.trim(),
              serverTimestamp: FieldValue.serverTimestamp(),
            ),
      );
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
            'SupplierRepository.updateSupplier '
            '[diagnostic step=$step firebaseCode=${firebaseCode ?? 'n/a'}]',
        data: <String, Object?>{
          'businessId': businessId,
          'supplierId': supplier.id,
        },
      );
      throw mapError(error, fallbackMessage: ErrorMessages.saveSupplier);
    }
  }

  /// Deactivates a supplier (soft-delete: rules deny hard deletes).
  Future<void> deactivateSupplier({
    required String businessId,
    required String supplierId,
    required String updatedBy,
  }) async {
    try {
      final DocumentReference<Map<String, dynamic>> ref = _suppliersRef(
        businessId,
      ).doc(supplierId);
      final DocumentSnapshot<Map<String, dynamic>> existing = await ref.get();
      if (!existing.exists) throw const NotFoundException();
      final Supplier stored = Supplier.fromDocument(existing);
      if (!stored.isActive) return; // Already inactive: idempotent.

      await ref.set(
        stored
            .copyWith(isActive: false)
            .toUpdateMap(
              uid: updatedBy.trim(),
              serverTimestamp: FieldValue.serverTimestamp(),
            ),
      );
    } on AppException {
      rethrow;
    } catch (error, stackTrace) {
      logError(
        error,
        stackTrace,
        context: 'SupplierRepository.deactivateSupplier',
      );
      throw mapError(error, fallbackMessage: ErrorMessages.saveSupplier);
    }
  }

  /// Reactivates a previously deactivated supplier.
  Future<void> reactivateSupplier({
    required String businessId,
    required String supplierId,
    required String updatedBy,
  }) async {
    try {
      final DocumentReference<Map<String, dynamic>> ref = _suppliersRef(
        businessId,
      ).doc(supplierId);
      final DocumentSnapshot<Map<String, dynamic>> existing = await ref.get();
      if (!existing.exists) throw const NotFoundException();
      final Supplier stored = Supplier.fromDocument(existing);
      if (stored.isActive) return;
      await ref.set(
        stored
            .copyWith(isActive: true)
            .toUpdateMap(
              uid: updatedBy.trim(),
              serverTimestamp: FieldValue.serverTimestamp(),
            ),
      );
    } on AppException {
      rethrow;
    } catch (error, stackTrace) {
      logError(
        error,
        stackTrace,
        context: 'SupplierRepository.reactivateSupplier',
      );
      throw mapError(error, fallbackMessage: ErrorMessages.saveSupplier);
    }
  }
}
