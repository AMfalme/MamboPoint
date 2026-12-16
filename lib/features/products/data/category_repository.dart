import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../core/constants/firestore_paths.dart';
import '../../../core/utils/error_mapper.dart';
import '../../../models/category.dart';

/// Reads categories for the Product Management module.
///
/// Categories are stored separately from products (spec section 5.4) so they
/// can be managed and reused. Reads are tenant-scoped and enforced by
/// `firestore.rules`.
class CategoryRepository {
  CategoryRepository(this._firestore);

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> _categoriesRef(String businessId) =>
      _firestore.collection(FirestorePaths.categories(businessId));

  /// Watches categories ordered by name.
  ///
  /// A live stream is used because the category filter and the product form's
  /// category picker must both react to a quick-created category without the
  /// user leaving the product workflow (spec section 5.4).
  Stream<List<Category>> watchCategories({
    required String businessId,
    bool includeInactive = false,
  }) {
    Query<Map<String, dynamic>> query = _categoriesRef(businessId);
    if (!includeInactive) {
      query = query.where('isActive', isEqualTo: true);
    }

    return query
        .orderBy('nameLower')
        .snapshots()
        .map(
          (QuerySnapshot<Map<String, dynamic>> snapshot) =>
              snapshot.docs.map(Category.fromDocument).toList(growable: false),
        )
        .handleError((Object error, StackTrace stackTrace) {
          logError(
            error,
            stackTrace,
            context: 'CategoryRepository.watchCategories',
          );
          throw mapError(error, fallbackMessage: ErrorMessages.loadCategories);
        });
  }

  /// One-shot read, for callers that cannot await a stream.
  Future<List<Category>> fetchCategories({
    required String businessId,
    bool includeInactive = false,
  }) async {
    try {
      Query<Map<String, dynamic>> query = _categoriesRef(businessId);
      if (!includeInactive) {
        query = query.where('isActive', isEqualTo: true);
      }

      final QuerySnapshot<Map<String, dynamic>> snapshot = await query
          .orderBy('nameLower')
          .get();

      return snapshot.docs.map(Category.fromDocument).toList(growable: false);
    } on AppException {
      rethrow;
    } catch (error, stackTrace) {
      logError(
        error,
        stackTrace,
        context: 'CategoryRepository.fetchCategories',
      );
      throw mapError(error, fallbackMessage: ErrorMessages.loadCategories);
    }
  }

  /// Resolves a category by id, used to keep `Product.categoryName` in sync.
  Future<Category?> getCategory({
    required String businessId,
    required String categoryId,
  }) async {
    try {
      final DocumentSnapshot<Map<String, dynamic>> doc = await _categoriesRef(
        businessId,
      ).doc(categoryId).get();
      if (!doc.exists) return null;
      return Category.fromDocument(doc);
    } on AppException {
      rethrow;
    } catch (error, stackTrace) {
      logError(error, stackTrace, context: 'CategoryRepository.getCategory');
      throw mapError(error, fallbackMessage: ErrorMessages.loadCategories);
    }
  }

  // -------------------------------------------------------------------
  // Writes (Phase A). Rules: create/update require canManageCategories
  // (owner/admin/manager); hard delete is denied - deactivation only.
  // Diagnostics label the failing step + path business context.
  // -------------------------------------------------------------------

  static const int maxNameLength = 120;
  static const int maxDescriptionLength = 1000;

  /// Normalized duplicate check: same `nameLower` among categories
  /// (active or inactive - a deactivated name stays reserved so it can
  /// be reactivated instead of silently duplicated).
  Future<bool> _nameTaken(
    String businessId,
    String nameLower, {
    String? exceptCategoryId,
  }) async {
    final QuerySnapshot<Map<String, dynamic>> snapshot = await _categoriesRef(
      businessId,
    ).where('nameLower', isEqualTo: nameLower).limit(5).get();
    return snapshot.docs.any(
      (QueryDocumentSnapshot<Map<String, dynamic>> doc) =>
          doc.id != exceptCategoryId,
    );
  }

  /// Creates a category. [name] is trimmed; duplicates (case-insensitive)
  /// are rejected with `duplicate-category` before any write.
  Future<String> createCategory({
    required String businessId,
    required String name,
    String? description,
    required String createdBy,
  }) async {
    final String trimmedName = name.trim();
    if (trimmedName.isEmpty || trimmedName.length > maxNameLength) {
      throw const AppException(
        userMessage: 'Enter a category name (1-120 characters).',
        code: 'invalid-category-name',
      );
    }
    if ((description ?? '').trim().length > maxDescriptionLength) {
      throw const AppException(
        userMessage: 'Category description is too long.',
        code: 'invalid-category-description',
      );
    }

    String step = 'step0:prepare';
    try {
      step = 'step1:duplicate-check';
      if (await _nameTaken(businessId, trimmedName.toLowerCase())) {
        throw const AppException(
          userMessage: 'A category with this name already exists.',
          code: 'duplicate-category',
        );
      }

      step = 'step2:create-category';
      final DocumentReference<Map<String, dynamic>> ref = _categoriesRef(
        businessId,
      ).doc();
      await ref.set(
        Category(
          id: ref.id,
          name: trimmedName,
          description: description,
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
            'CategoryRepository.createCategory '
            '[diagnostic step=$step firebaseCode=${firebaseCode ?? 'n/a'}]',
        data: <String, Object?>{'businessId': businessId},
      );
      throw mapError(error, fallbackMessage: ErrorMessages.saveCategory);
    }
  }

  /// Updates an existing category (full-document write preserving
  /// `createdAt`/`createdBy`). Renames are duplicate-checked.
  Future<void> updateCategory({
    required String businessId,
    required Category category,
    required String updatedBy,
  }) async {
    final String trimmedName = category.name.trim();
    if (trimmedName.isEmpty || trimmedName.length > maxNameLength) {
      throw const AppException(
        userMessage: 'Enter a category name (1-120 characters).',
        code: 'invalid-category-name',
      );
    }

    String step = 'step0:prepare';
    try {
      final DocumentReference<Map<String, dynamic>> ref = _categoriesRef(
        businessId,
      ).doc(category.id);

      step = 'step1:read-existing';
      final DocumentSnapshot<Map<String, dynamic>> existing = await ref.get();
      if (!existing.exists) {
        throw const NotFoundException();
      }
      final Category stored = Category.fromDocument(existing);

      step = 'step2:duplicate-check';
      if (trimmedName.toLowerCase() != stored.nameLower &&
          await _nameTaken(
            businessId,
            trimmedName.toLowerCase(),
            exceptCategoryId: category.id,
          )) {
        throw const AppException(
          userMessage: 'A category with this name already exists.',
          code: 'duplicate-category',
        );
      }

      step = 'step3:update-category';
      await ref.set(
        category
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
            'CategoryRepository.updateCategory '
            '[diagnostic step=$step firebaseCode=${firebaseCode ?? 'n/a'}]',
        data: <String, Object?>{
          'businessId': businessId,
          'categoryId': category.id,
        },
      );
      throw mapError(error, fallbackMessage: ErrorMessages.saveCategory);
    }
  }

  /// Number of products referencing [categoryId] in this business.
  /// Used to block (never cascade) deactivation.
  Future<int> countProductsReferencing({
    required String businessId,
    required String categoryId,
  }) async {
    try {
      final AggregateQuerySnapshot snapshot = await _firestore
          .collection(FirestorePaths.products(businessId))
          .where('categoryId', isEqualTo: categoryId)
          .count()
          .get();
      return snapshot.count ?? 0;
    } catch (error, stackTrace) {
      logError(
        error,
        stackTrace,
        context: 'CategoryRepository.countProductsReferencing',
      );
      throw mapError(error, fallbackMessage: ErrorMessages.loadProducts);
    }
  }

  /// Deactivates a category (soft-delete: rules deny hard deletes).
  /// Refuses while any product still references it - products are
  /// never cascade-deleted or silently orphaned.
  Future<void> deactivateCategory({
    required String businessId,
    required String categoryId,
    required String updatedBy,
  }) async {
    String step = 'step0:prepare';
    try {
      step = 'step1:count-references';
      final int refs = await countProductsReferencing(
        businessId: businessId,
        categoryId: categoryId,
      );
      if (refs > 0) {
        throw AppException(
          userMessage:
              'This category is used by $refs product${refs == 1 ? '' : 's'}. '
              'Reassign or delete those products first.',
          code: 'category-in-use',
        );
      }

      step = 'step2:read-existing';
      final DocumentReference<Map<String, dynamic>> ref = _categoriesRef(
        businessId,
      ).doc(categoryId);
      final DocumentSnapshot<Map<String, dynamic>> existing = await ref.get();
      if (!existing.exists) throw const NotFoundException();
      final Category stored = Category.fromDocument(existing);
      if (!stored.isActive) return; // Already inactive: idempotent.

      step = 'step3:deactivate';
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
      final String? firebaseCode = error is FirebaseException
          ? error.code
          : null;
      logError(
        error,
        stackTrace,
        context:
            'CategoryRepository.deactivateCategory '
            '[diagnostic step=$step firebaseCode=${firebaseCode ?? 'n/a'}]',
        data: <String, Object?>{
          'businessId': businessId,
          'categoryId': categoryId,
        },
      );
      throw mapError(error, fallbackMessage: ErrorMessages.saveCategory);
    }
  }

  /// Reactivates a previously deactivated category.
  Future<void> reactivateCategory({
    required String businessId,
    required String categoryId,
    required String updatedBy,
  }) async {
    try {
      final DocumentReference<Map<String, dynamic>> ref = _categoriesRef(
        businessId,
      ).doc(categoryId);
      final DocumentSnapshot<Map<String, dynamic>> existing = await ref.get();
      if (!existing.exists) throw const NotFoundException();
      final Category stored = Category.fromDocument(existing);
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
        context: 'CategoryRepository.reactivateCategory',
      );
      throw mapError(error, fallbackMessage: ErrorMessages.saveCategory);
    }
  }
}
