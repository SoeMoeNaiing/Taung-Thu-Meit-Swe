/// Centralized Appwrite configuration.
/// Override via --dart-define if needed.
class AppwriteConfig {
  const AppwriteConfig._();

  static const String endpoint = String.fromEnvironment(
    'APPWRITE_ENDPOINT',
    defaultValue: 'https://sgp.cloud.appwrite.io/v1',
  );

  static const String projectId = String.fromEnvironment(
    'APPWRITE_PROJECT_ID',
    defaultValue: '6b1fa5950009d0da20b3',
  );

  static const String apiKey = String.fromEnvironment(
    'APPWRITE_API_KEY',
    defaultValue: '',
  );

  static const String databaseId = String.fromEnvironment(
    'APPWRITE_DATABASE_ID',
    defaultValue: 'agrilink',
  );

  static const String observationsCollectionId = String.fromEnvironment(
    'APPWRITE_OBSERVATIONS_COLLECTION_ID',
    defaultValue: 'farmer_observations',
  );

  // Alias for TablesDb-based callers (newer SDK naming: table == collection).
  static const String observationsTableId = observationsCollectionId;

  static const String profilesCollectionId = String.fromEnvironment(
    'APPWRITE_PROFILES_COLLECTION_ID',
    defaultValue: 'profiles',
  );

  static const String shopOrdersCollectionId = String.fromEnvironment(
    'APPWRITE_SHOP_ORDERS_COLLECTION_ID',
    defaultValue: 'shop_orders',
  );

  static const String inventoryTransactionsTableId = String.fromEnvironment(
    'APPWRITE_INVENTORY_TRANSACTIONS_TABLE_ID',
    defaultValue: 'inventory_transactions',
  );

  static const String newsUpdatesTableId = String.fromEnvironment(
    'APPWRITE_NEWS_UPDATES_TABLE_ID',
    defaultValue: 'news_updates',
  );

  static const String shopsBucketId = String.fromEnvironment(
    'APPWRITE_SHOPS_BUCKET_ID',
    defaultValue: 'agricultural-documents',
  );

  /// Public Node function that fronts trusted backend workflows.
  static const String apiFunctionId = String.fromEnvironment(
    'APPWRITE_API_FUNCTION_ID',
    defaultValue: 'agrilink-api',
  );
}
