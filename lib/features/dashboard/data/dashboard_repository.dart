import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../core/constants/firestore_paths.dart';
import '../../../core/utils/error_mapper.dart';
import '../../../models/product.dart';
import '../../../features/sales/data/sale_models.dart';

/// Reads dashboard metrics from Firestore.
///
/// Queries `businesses/{businessId}/sales` and
/// `businesses/{businessId}/products` with real-time streams.
///
/// The sales query orders by `createdAt` descending, which requires a
/// composite index on the `sales` collection. Firestore surfaces a
/// `failed-precondition` error (with the index-creation URL) when the
/// index is missing; see `index checks` below.
class DashboardRepository {
  DashboardRepository(this._firestore);

  final FirebaseFirestore _firestore;

  /// Watches all sales for [businessId], newest first.
  ///
  /// Requires a composite index on `createdAt` (descending) in the
  /// `businesses/{businessId}/sales` collection.
  Stream<List<Sale>> watchSales(String businessId) {
    return _firestore
        .collection(FirestorePaths.sales(businessId))
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map(
          (snapshot) => snapshot.docs
              .map((doc) => Sale.fromDocument(doc))
              .toList(growable: false),
        )
        .handleError(
          (Object error, StackTrace stackTrace) {
            logError(
              error,
              stackTrace,
              context: 'DashboardRepository.watchSales',
              data: <String, Object?>{'businessId': businessId},
            );
            throw mapError(
              error,
              fallbackMessage: 'We couldn\'t load your sales. Please try again.',
            );
          },
        );
  }

  /// Watches all products for [businessId].
  Stream<List<Product>> watchProducts(String businessId) {
    return _firestore
        .collection(FirestorePaths.products(businessId))
        .snapshots()
        .map(
          (snapshot) => snapshot.docs
              .map((doc) => Product.fromDocument(doc))
              .toList(growable: false),
        )
        .handleError(
          (Object error, StackTrace stackTrace) {
            logError(
              error,
              stackTrace,
              context: 'DashboardRepository.watchProducts',
              data: <String, Object?>{'businessId': businessId},
            );
            throw mapError(
              error,
              fallbackMessage: 'We couldn\'t load your products. Please try again.',
            );
          },
        );
  }
}
