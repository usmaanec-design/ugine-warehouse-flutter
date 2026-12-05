const List<String> kWarehouses = ['10', '26', '25', '21', '19'];
const String kDefaultWarehouse = '10';

const List<String> kVehicleTypes = [
  'Vehicle#',
  'Order#',
  'Shipment#',
  'Mics',
];

const String kSecurityPin = String.fromEnvironment(
  'WAREHOUSE_PIN',
  defaultValue: '3278',
);

const String kPinSessionStorageKey = 'warehouse_app_pin_auth';

// Configurable Cloud Firestore database ID ('(default)' for standard Firestore)
const String kFirestoreDatabaseId = String.fromEnvironment(
  'FIRESTORE_DATABASE_ID',
  defaultValue: '(default)',
);

// Firestore collection & document names
const String kItemsCollection = 'items';
const String kInvoicesCollection = 'invoices';
const String kTransactionsCollection = 'transactions';
const String kCountersCollection = 'counters';
const String kInvoicesCounterDoc = 'invoices';
const String kRecycleBinCollection = 'recycle_bin';
const String kAuditLogsCollection = 'audit_logs';

// Batch chunk limit (below Firestore's 500-op hard limit)
const int kFirestoreBatchLimit = 350;

// Local cache keys
const String kCacheItemsKey = 'ugine_cache_items_v1';
const String kCacheInvoicesKey = 'ugine_cache_invoices_v1';
const String kCacheTransactionsKey = 'ugine_cache_transactions_v1';
const String kCacheCountersKey = 'ugine_cache_counters_v1';
const String kCacheRecycleBinKey = 'ugine_cache_recycle_bin_v1';
const String kCacheAuditLogsKey = 'ugine_cache_audit_logs_v1';
