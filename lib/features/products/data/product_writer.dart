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
}