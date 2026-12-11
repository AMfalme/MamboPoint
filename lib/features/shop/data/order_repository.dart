import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../core/constants/firestore_paths.dart';
import '../../../core/utils/error_mapper.dart';
import '../../../models/cart_item.dart';
import '../../../models/order.dart';

/// Creates guest checkout orders in Firestore.
///
/// Orders are written to `businesses/{businessId}/orders/{orderId}`. The
/// server validates prices, stock and totals before accepting — the client
/// submits only what it knows, never prices or payment status.
class OrderRepository {
  OrderRepository(this._firestore);

  final FirebaseFirestore _firestore;

  /// Creates a pending order for [businessId] from [submission].
  ///
  /// The order document is created with a server-generated ID and
  /// `status: 'pending'`. Prices and stock are validated by Firestore
  /// security rules (see `firestore.rules`) before the write is accepted.
  Future<String> createOrder({
    required String businessId,
    required OrderSubmission submission,
  }) async {
    try {
      final CollectionReference<Map<String, dynamic>> ordersRef =
          _firestore
              .collection(FirestorePaths.businessesCollection)
              .doc(businessId)
              .collection('orders');

      final DocumentReference<Map<String, dynamic>> orderRef = ordersRef.doc();

      await orderRef.set(submission.toMap()..['id'] = orderRef.id);

      return orderRef.id;
    } on FirebaseException catch (e) {
      throw mapError(e, fallbackMessage: 'Unable to place your order.');
    } catch (e) {
      throw mapError(e, fallbackMessage: 'Unable to place your order.');
    }
  }
}
