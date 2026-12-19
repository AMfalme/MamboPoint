import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../data/purchase_models.dart';

/// Purchase repository behind a provider.
/// Currently implements local state only — no Firestore writes.
/// A real implementation would write to `businesses/{businessId}/purchases/{purchaseId}`.
final Provider<PurchaseRepository> purchaseRepositoryProvider =
    Provider<PurchaseRepository>((ref) => PurchaseRepository());

class PurchaseRepository {
  PurchaseRepository();

  /// Returns the current draft purchase, or null if none is in progress.
  /// In a full implementation this would read from Firestore.
  Purchase? getCurrentDraft(String businessId) {
    // Local state only - return null for now.
    // The actual draft is managed by the AddPurchasePage notifier.
    return null;
  }

  /// Save a purchase draft to Firestore (placeholder - not implemented).
  /// In a full implementation this would write to Firestore.
  Future<void> saveDraft(Purchase purchase) async {
    // UI-only implementation - no database write.
    // The form state is managed locally and can be saved externally
    // when the full database architecture is in place.
  }

  /// Cancel the current draft and reset state.
  void cancelDraft() {
    // No-op for local state only.
  }
}
