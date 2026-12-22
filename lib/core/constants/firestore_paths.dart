/// Canonical Firestore paths for the MamboPoint data model.
///
/// Every repository reads its location from here so the multi-tenant layout
/// (`businesses/{businessId}/...`) is declared in exactly one place.
/// See `docs/FIRESTORE_DATA_MODEL.md`.
class FirestorePaths {
  const FirestorePaths._();

  // --- Collection / document ids ------------------------------------
  static const String usersCollection = 'users';
  static const String businessesCollection = 'businesses';
  static const String membersCollection = 'members';
  static const String categoriesCollection = 'categories';
  static const String productsCollection = 'products';

  static const String invitationsCollection = 'invitations';

  // Business-scoped collections reserved for the multi-tenant layout.
  // Paths are declared here so future modules never hand-roll them; the
  // security rules currently deny access to these until their features
  // land (member-only placeholders are in firestore.rules).
  static const String salesCollection = 'sales';
  static const String customersCollection = 'customers';
  static const String inventoryMovementsCollection = 'inventory_movements';
  static const String settingsCollection = 'settings';
  static const String countersCollection = 'counters';
  static const String skuIndexCollection = 'skuIndex';
  static const String barcodeIndexCollection = 'barcodeIndex';


  static const String purchasesCollection = 'purchases';
  static const String suppliersCollection = 'suppliers';

  static String purchases(String businessId) =>
      '${business(businessId)}/$purchasesCollection';

  static String suppliers(String businessId) =>
      '${business(businessId)}/$suppliersCollection';



  /// Document id of the transactional SKU sequence counter.
  static const String skuCounterDoc = 'sku';

  // --- Readable paths (useful for logs and error messages) ----------
  static String user(String uid) => '$usersCollection/$uid';

  static String business(String businessId) =>
      '$businessesCollection/$businessId';

  static String members(String businessId) =>
      '${business(businessId)}/$membersCollection';

  static String invitations(String businessId) =>
      '${business(businessId)}/$invitationsCollection';

  static String categories(String businessId) =>
      '${business(businessId)}/$categoriesCollection';

  static String products(String businessId) =>
      '${business(businessId)}/$productsCollection';

  static String sales(String businessId) =>
      '${business(businessId)}/$salesCollection';

  static String customers(String businessId) =>
      '${business(businessId)}/$customersCollection';

  static String inventoryMovements(String businessId) =>
      '${business(businessId)}/$inventoryMovementsCollection';

  static String settings(String businessId) =>
      '${business(businessId)}/$settingsCollection';

  static String counters(String businessId) =>
      '${business(businessId)}/$countersCollection';

  static String skuIndex(String businessId) =>
      '${business(businessId)}/$skuIndexCollection';

  static String barcodeIndex(String businessId) =>
      '${business(businessId)}/$barcodeIndexCollection';
  
}
