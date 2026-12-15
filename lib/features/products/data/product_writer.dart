import '../../../models/product.dart';

/// Write operations for product management.
abstract interface class ProductWriter {
  /// Creates a product under the specified business.
  ///
  /// Returns the generated Firestore document ID.
  Future<String> createProduct({
    required String businessId,
    required Product product,
    required String createdBy,
  });

  /// Updates an existing product under [businessId].
  ///
  /// [product.id] identifies the document. Audit stamps are applied by
  /// the implementation (`updatedAt` server timestamp, `updatedBy` =
  /// [updatedBy]); `createdAt`/`createdBy` are never rewritten, which
  /// the security rules also enforce.
  Future<void> updateProduct({
    required String businessId,
    required Product product,
    required String updatedBy,
  });

  /// Deletes (soft-deletes) a product under [businessId].
  ///
  /// Firestore rules deny hard deletes (`allow delete: if false`), so
  /// deletion is implemented as deactivation: `isActive` becomes false
  /// and the record is retained. Products remain visible to managers
  /// via the inactive filter and never appear on the public storefront.
  Future<void> deleteProduct({
    required String businessId,
    required String productId,
    required String updatedBy,
  });
}