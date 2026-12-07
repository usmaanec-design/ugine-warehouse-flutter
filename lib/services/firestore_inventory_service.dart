import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/constants/app_constants.dart';
import '../core/utils/date_utils.dart';
import '../models/inventory_item.dart';
import '../models/invoice.dart';
import '../models/model_summary.dart';
import '../models/recycle_bin_item.dart';
import '../models/stock_transaction.dart';

class StockAllocation {
  final String warehouseNumber;
  final int quantity;
  const StockAllocation({required this.warehouseNumber, required this.quantity});
}

class StockAllocationResult {
  final bool success;
  final String? error;
  final Map<String, int> nextMap;
  final List<StockAllocation> allocations;

  const StockAllocationResult({
    required this.success,
    this.error,
    required this.nextMap,
    required this.allocations,
  });
}

class SaleLineInput {
  final String modelNumber;
  final String itemName;
  final String warehouseNumber;
  final int quantity;
  const SaleLineInput({
    required this.modelNumber,
    required this.itemName,
    required this.warehouseNumber,
    required this.quantity,
  });
}

class PurchaseLineInput {
  final String modelNumber;
  final String itemName;
  final String oracleCode;
  final String category;
  final String warehouseNumber;
  final int quantity;
  const PurchaseLineInput({
    required this.modelNumber,
    required this.itemName,
    this.oracleCode = '',
    this.category = '',
    required this.warehouseNumber,
    required this.quantity,
  });
}

class BulkImportRow {
  final String modelNumber;
  final String itemName;
  final String oracleCode;
  final String warehouseNumber;
  final int quantity;
  final String notes;
  final String? dateAdded;
  const BulkImportRow({
    required this.modelNumber,
    required this.itemName,
    this.oracleCode = '',
    required this.warehouseNumber,
    required this.quantity,
    this.notes = '',
    this.dateAdded,
  });
}

class ServiceResult<T> {
  final bool success;
  final String? error;
  final T? data;
  const ServiceResult({required this.success, this.error, this.data});

  factory ServiceResult.ok([T? data]) => ServiceResult(success: true, data: data);
  factory ServiceResult.fail(String message) =>
      ServiceResult(success: false, error: message);
}

class _BatchOp {
  final bool isDelete;
  final String collection;
  final String docId;
  final Map<String, dynamic>? data;
  final bool merge;

  const _BatchOp.set(this.collection, this.docId, this.data, {this.merge = false})
      : isDelete = false;
  const _BatchOp.delete(this.collection, this.docId)
      : isDelete = true,
        data = null,
        merge = false;
}

class FirestoreInventoryService {
  final bool useFirebase;
  FirebaseFirestore? _db;
  SharedPreferences? _prefs;
  final Random _rng = Random();

  final _itemsController = StreamController<List<InventoryItem>>.broadcast();
  final _invoicesController = StreamController<List<Invoice>>.broadcast();
  final _transactionsController =
      StreamController<List<StockTransaction>>.broadcast();
  final _recycleBinController =
      StreamController<List<RecycleBinEntry>>.broadcast();
  final _auditLogsController =
      StreamController<List<AuditLogEntry>>.broadcast();

  List<InventoryItem> _items = [];
  List<Invoice> _invoices = [];
  List<StockTransaction> _transactions = [];
  List<RecycleBinEntry> _recycleBin = [];
  List<AuditLogEntry> _auditLogs = [];
  Map<String, int> _localCounters = {
    'soldCounter': 0,
    'purchaseCounter': 0,
    'returnCounter': 0,
  };

  bool _initialized = false;
  bool _legacyReturnSynced = false;
  bool _invoicesLoaded = false;
  bool _transactionsLoaded = false;
  bool _initialPushDone = false;

  Timer? _cacheSaveTimer;
  Future<void> _firestoreWriteChain = Future.value();

  StreamSubscription? _itemsSub;
  StreamSubscription? _invoicesSub;
  StreamSubscription? _txSub;
  StreamSubscription? _countersSub;
  StreamSubscription? _recycleBinSub;
  StreamSubscription? _auditLogsSub;

  FirestoreInventoryService({required this.useFirebase});

  List<InventoryItem> get currentItems => List.unmodifiable(_items);
  List<Invoice> get currentInvoices => List.unmodifiable(_invoices);
  List<StockTransaction> get currentTransactions =>
      List.unmodifiable(_transactions);
  List<RecycleBinEntry> get currentRecycleBin => List.unmodifiable(_recycleBin);
  List<AuditLogEntry> get currentAuditLogs => List.unmodifiable(_auditLogs);

  Stream<List<InventoryItem>> watchItems() async* {
    await ensureInitialized();
    yield List.unmodifiable(_items);
    yield* _itemsController.stream;
  }

  Stream<List<Invoice>> watchInvoices() async* {
    await ensureInitialized();
    yield List.unmodifiable(_invoices);
    yield* _invoicesController.stream;
  }

  Stream<List<StockTransaction>> watchTransactions() async* {
    await ensureInitialized();
    yield List.unmodifiable(_transactions);
    yield* _transactionsController.stream;
  }

  Stream<List<RecycleBinEntry>> watchRecycleBin() async* {
    await ensureInitialized();
    yield List.unmodifiable(_recycleBin);
    yield* _recycleBinController.stream;
  }

  Stream<List<AuditLogEntry>> watchAuditLogs() async* {
    await ensureInitialized();
    yield List.unmodifiable(_auditLogs);
    yield* _auditLogsController.stream;
  }

  Future<void> ensureInitialized() async {
    if (_initialized) return;
    _initialized = true;
    _prefs = await SharedPreferences.getInstance();
    await _loadFromCache();

    if (useFirebase) {
      try {
        _db = kFirestoreDatabaseId.isEmpty || kFirestoreDatabaseId == '(default)'
            ? FirebaseFirestore.instance
            : FirebaseFirestore.instanceFor(
                app: Firebase.app(),
                databaseId: kFirestoreDatabaseId,
              );
        // Enable durable offline persistence so writes are queued safely & reads are instant
        try {
          _db!.settings = const Settings(
            persistenceEnabled: true,
            cacheSizeBytes: Settings.CACHE_SIZE_UNLIMITED,
          );
        } catch (_) {}
        _startFirestoreListeners();
      } catch (_) {
        _db = null;
      }
    }
  }

  void _startFirestoreListeners() {
    final db = _db;
    if (db == null) return;

    _countersSub = db
        .collection(kCountersCollection)
        .doc(kInvoicesCounterDoc)
        .snapshots()
        .listen((snap) {
      final data = snap.data();
      if (data != null) {
        for (final key in ['soldCounter', 'purchaseCounter', 'returnCounter']) {
          final v = (data[key] as num?)?.toInt() ?? 0;
          if (v > (_localCounters[key] ?? 0)) {
            _localCounters[key] = v;
          }
        }
        _scheduleCacheSave();
      }
    }, onError: (_) {});

    _itemsSub = db.collection(kItemsCollection).snapshots().listen((snap) {
      if (snap.docs.isEmpty && _items.isNotEmpty && !_initialPushDone) {
        // Cloud DB was just enabled and is empty while browser already has local data:
        // auto-upload local data to Cloud Firestore so zero data is lost!
        _initialPushDone = true;
        _pushLocalDataToFirestore();
        return;
      }
      _initialPushDone = true;
      _items = snap.docs
          .map((d) => InventoryItem.fromMap(d.data(), docId: d.id))
          .toList();
      _itemsController.add(List.unmodifiable(_items));
      _scheduleCacheSave();
    }, onError: (_) {});

    _invoicesSub = db.collection(kInvoicesCollection).snapshots().listen((snap) {
      if (snap.docs.isEmpty && _invoices.isNotEmpty && !_initialPushDone) {
        return;
      }
      _invoices = snap.docs
          .map((d) => Invoice.fromMap(d.data(), docId: d.id))
          .toList();
      _invoicesLoaded = true;
      _invoicesController.add(List.unmodifiable(_invoices));
      _scheduleCacheSave();
      _maybeRunLegacyReturnSync();
    }, onError: (_) {});

    _txSub = db.collection(kTransactionsCollection).snapshots().listen((snap) {
      if (snap.docs.isEmpty && _transactions.isNotEmpty && !_initialPushDone) {
        return;
      }
      _transactions = snap.docs
          .map((d) => StockTransaction.fromMap(d.data(), docId: d.id))
          .toList();
      _transactionsLoaded = true;
      _transactionsController.add(List.unmodifiable(_transactions));
      _scheduleCacheSave();
      _maybeRunLegacyReturnSync();
    }, onError: (_) {});

    _recycleBinSub =
        db.collection(kRecycleBinCollection).snapshots().listen((snap) {
      _recycleBin = snap.docs
          .map((d) => RecycleBinEntry.fromMap(d.data(), docId: d.id))
          .toList()
        ..sort((a, b) => b.deletedAt.compareTo(a.deletedAt));
      _recycleBinController.add(List.unmodifiable(_recycleBin));
      _scheduleCacheSave();
    }, onError: (_) {});

    _auditLogsSub =
        db.collection(kAuditLogsCollection).snapshots().listen((snap) {
      _auditLogs = snap.docs
          .map((d) => AuditLogEntry.fromMap(d.data(), docId: d.id))
          .toList()
        ..sort((a, b) => b.timestamp.compareTo(a.timestamp));
      _auditLogsController.add(List.unmodifiable(_auditLogs));
      _scheduleCacheSave();
    }, onError: (_) {});
  }

  /// Automatically uploads any pre-existing local browser data to Firestore once DB is enabled.
  void _pushLocalDataToFirestore() {
    final ops = <_BatchOp>[
      for (final item in _items)
        _BatchOp.set(kItemsCollection, item.id, item.toMap()),
      for (final inv in _invoices)
        _BatchOp.set(kInvoicesCollection, inv.invoiceNumber, inv.toMap()),
      for (final tx in _transactions)
        _BatchOp.set(kTransactionsCollection, tx.id, tx.toMap()),
      _BatchOp.set(
        kCountersCollection,
        kInvoicesCounterDoc,
        Map<String, dynamic>.from(_localCounters),
        merge: true,
      ),
    ];
    if (ops.isNotEmpty) {
      _enqueueFirestoreBatch(ops);
    }
  }

  Future<void> _loadFromCache() async {
    final prefs = _prefs;
    if (prefs == null) return;

    try {
      final rawItems = prefs.getString(kCacheItemsKey);
      if (rawItems != null) {
        final list = jsonDecode(rawItems) as List;
        _items = list
            .whereType<Map>()
            .map((e) => InventoryItem.fromMap(Map<String, dynamic>.from(e)))
            .toList();
      }
      final rawInvoices = prefs.getString(kCacheInvoicesKey);
      if (rawInvoices != null) {
        final list = jsonDecode(rawInvoices) as List;
        _invoices = list
            .whereType<Map>()
            .map((e) => Invoice.fromMap(Map<String, dynamic>.from(e)))
            .toList();
      }
      final rawTx = prefs.getString(kCacheTransactionsKey);
      if (rawTx != null) {
        final list = jsonDecode(rawTx) as List;
        _transactions = list
            .whereType<Map>()
            .map((e) => StockTransaction.fromMap(Map<String, dynamic>.from(e)))
            .toList();
      }
      final rawCounters = prefs.getString(kCacheCountersKey);
      if (rawCounters != null) {
        final map = jsonDecode(rawCounters) as Map;
        _localCounters = {
          'soldCounter': (map['soldCounter'] as num?)?.toInt() ?? 0,
          'purchaseCounter': (map['purchaseCounter'] as num?)?.toInt() ?? 0,
          'returnCounter': (map['returnCounter'] as num?)?.toInt() ?? 0,
        };
      }
      final rawBin = prefs.getString(kCacheRecycleBinKey);
      if (rawBin != null) {
        final list = jsonDecode(rawBin) as List;
        _recycleBin = list
            .whereType<Map>()
            .map((e) => RecycleBinEntry.fromMap(Map<String, dynamic>.from(e)))
            .toList()
          ..sort((a, b) => b.deletedAt.compareTo(a.deletedAt));
      }
      final rawAudit = prefs.getString(kCacheAuditLogsKey);
      if (rawAudit != null) {
        final list = jsonDecode(rawAudit) as List;
        _auditLogs = list
            .whereType<Map>()
            .map((e) => AuditLogEntry.fromMap(Map<String, dynamic>.from(e)))
            .toList()
          ..sort((a, b) => b.timestamp.compareTo(a.timestamp));
      }
    } catch (_) {}

    if (!useFirebase) {
      _invoicesLoaded = true;
      _transactionsLoaded = true;
      _maybeRunLegacyReturnSync();
    }
  }

  void _scheduleCacheSave() {
    _cacheSaveTimer?.cancel();
    _cacheSaveTimer = Timer(const Duration(milliseconds: 350), _saveCache);
  }

  Future<void> _saveCache() async {
    final prefs = _prefs;
    if (prefs == null) return;
    try {
      await prefs.setString(
        kCacheItemsKey,
        jsonEncode(_items.map((e) => e.toMap()).toList()),
      );
      await prefs.setString(
        kCacheInvoicesKey,
        jsonEncode(_invoices.map((e) => e.toMap()).toList()),
      );
      await prefs.setString(
        kCacheTransactionsKey,
        jsonEncode(_transactions.map((e) => e.toMap()).toList()),
      );
      await prefs.setString(kCacheCountersKey, jsonEncode(_localCounters));
      await prefs.setString(
        kCacheRecycleBinKey,
        jsonEncode(_recycleBin.map((e) => e.toMap()).toList()),
      );
      await prefs.setString(
        kCacheAuditLogsKey,
        jsonEncode(_auditLogs.map((e) => e.toMap()).toList()),
      );
    } catch (_) {}
  }

  void _emitLocal() {
    _itemsController.add(List.unmodifiable(_items));
    _invoicesController.add(List.unmodifiable(_invoices));
    _transactionsController.add(List.unmodifiable(_transactions));
    _recycleBinController.add(List.unmodifiable(_recycleBin));
    _auditLogsController.add(List.unmodifiable(_auditLogs));
    _scheduleCacheSave();
  }

  String _genId(String prefix) {
    final ts = DateTime.now().millisecondsSinceEpoch;
    final rand = _rng.nextInt(999999).toString().padLeft(6, '0');
    return '$prefix-$ts-$rand';
  }

  // ===========================================================================
  // 5. EXACT INVOICE NUMBERING ENGINE
  // ===========================================================================

  ({String prefix, String counterField}) _invoiceMeta(String type) {
    switch (type) {
      case 'Purchase':
        return (prefix: 'P', counterField: 'purchaseCounter');
      case 'Return':
        return (prefix: 'R', counterField: 'returnCounter');
      case 'Sold':
      default:
        return (prefix: 'S', counterField: 'soldCounter');
    }
  }

  int _scanLocalMaxInvoice(String prefix) {
    final regex = RegExp('^$prefix-?(\\d+)\$', caseSensitive: false);
    var localMax = 0;
    for (final inv in _invoices) {
      final m = regex.firstMatch(inv.invoiceNumber.trim());
      if (m != null) {
        final numVal = int.tryParse(m.group(1) ?? '0') ?? 0;
        if (numVal > localMax) localMax = numVal;
      }
    }
    return localMax;
  }

  /// Instant 0ms next invoice preview using live synced counters.
  Future<String> getNextInvoiceNumber(String type) async {
    await ensureInitialized();
    final meta = _invoiceMeta(type);
    final localMax = _scanLocalMaxInvoice(meta.prefix);
    final dbCounter = _localCounters[meta.counterField] ?? 0;
    final next = max(1, max(localMax + 1, dbCounter + 1));
    return '${meta.prefix}-$next';
  }

  /// Instant 0ms invoice number allocation with immediate durable Firestore sync.
  Future<String> allocateInvoiceNumber(
    String type, {
    String? customOverride,
  }) async {
    await ensureInitialized();
    if (customOverride != null && customOverride.trim().isNotEmpty) {
      final trimmed = customOverride.trim();
      final upper = trimmed.toUpperCase();
      if (!upper.startsWith('S') &&
          !upper.startsWith('P') &&
          !upper.startsWith('R')) {
        return trimmed;
      }
    }

    final meta = _invoiceMeta(type);
    final localMax = _scanLocalMaxInvoice(meta.prefix);
    final dbCounter = _localCounters[meta.counterField] ?? 0;
    final nextNumber = max(1, max(localMax + 1, dbCounter + 1));

    _localCounters[meta.counterField] = nextNumber;
    _scheduleCacheSave();

    // Persist counter atomically to Cloud Firestore without blocking UI
    if (_db != null) {
      _enqueueFirestoreBatch([
        _BatchOp.set(
          kCountersCollection,
          kInvoicesCounterDoc,
          {meta.counterField: nextNumber},
          merge: true,
        ),
      ]);
    }
    return '${meta.prefix}-$nextNumber';
  }

  // ===========================================================================
  // 6A. MULTI-WAREHOUSE STOCK ALLOCATION
  // ===========================================================================

  static StockAllocationResult allocateStock({
    required Map<String, int> warehouseQuantities,
    required String preferredWarehouse,
    required int quantity,
  }) {
    final cleaned = InventoryItem.cleanWarehouseMap(warehouseQuantities);
    final total = InventoryItem.sumWarehouseMap(cleaned);

    if (total < quantity) {
      return StockAllocationResult(
        success: false,
        error:
            'Only $total unit(s) are available in warehouse stock. Cannot process $quantity.',
        nextMap: cleaned,
        allocations: const [],
      );
    }

    final pref = preferredWarehouse.trim().isEmpty
        ? kDefaultWarehouse
        : preferredWarehouse.trim();

    final others = cleaned.keys.where((k) => k != pref).toList()..sort();
    final priorityOrder = [pref, ...others];

    final nextMap = Map<String, int>.from(cleaned);
    final allocations = <StockAllocation>[];
    var remaining = quantity;

    for (final wh in priorityOrder) {
      if (remaining <= 0) break;
      final avail = nextMap[wh] ?? 0;
      if (avail <= 0) continue;
      final take = min(avail, remaining);
      allocations.add(StockAllocation(warehouseNumber: wh, quantity: take));
      final left = avail - take;
      if (left > 0) {
        nextMap[wh] = left;
      } else {
        nextMap.remove(wh);
      }
      remaining -= take;
    }

    return StockAllocationResult(
      success: true,
      nextMap: nextMap,
      allocations: allocations,
    );
  }

  // ===========================================================================
  // BATCH COMMITTER (CHUNKED AT 350 OPS)
  // ===========================================================================

  void _enqueueFirestoreBatch(List<_BatchOp> ops) {
    final db = _db;
    if (db == null || ops.isEmpty) return;

    // Chain batches sequentially so ordering is strictly preserved & zero writes drop
    _firestoreWriteChain = _firestoreWriteChain.then((_) async {
      for (var i = 0; i < ops.length; i += kFirestoreBatchLimit) {
        final chunk = ops.sublist(i, min(i + kFirestoreBatchLimit, ops.length));
        try {
          final batch = db.batch();
          for (final op in chunk) {
            final ref = db.collection(op.collection).doc(op.docId);
            if (op.isDelete) {
              batch.delete(ref);
            } else {
              batch.set(ref, op.data!, SetOptions(merge: op.merge));
            }
          }
          await batch.commit();
        } catch (_) {
          // Firestore offline persistence retains queued writes automatically
        }
      }
    });
  }

  Future<void> _commitOps(List<_BatchOp> ops) async {
    if (ops.isEmpty) return;

    // 1. Apply synchronously to local memory & UI stream (0ms latency!)
    for (final op in ops) {
      switch (op.collection) {
        case kItemsCollection:
          _items.removeWhere((e) => e.id == op.docId);
          if (!op.isDelete && op.data != null) {
            _items.add(InventoryItem.fromMap(op.data!, docId: op.docId));
          }
          break;
        case kInvoicesCollection:
          _invoices.removeWhere((e) => e.invoiceNumber == op.docId);
          if (!op.isDelete && op.data != null) {
            _invoices.add(Invoice.fromMap(op.data!, docId: op.docId));
          }
          break;
        case kTransactionsCollection:
          _transactions.removeWhere((e) => e.id == op.docId);
          if (!op.isDelete && op.data != null) {
            _transactions
                .add(StockTransaction.fromMap(op.data!, docId: op.docId));
          }
          break;
        case kCountersCollection:
          if (!op.isDelete && op.data != null) {
            op.data!.forEach((k, v) {
              if (v is num) _localCounters[k] = v.toInt();
            });
          }
          break;
        case kRecycleBinCollection:
          _recycleBin.removeWhere((e) => e.id == op.docId);
          if (!op.isDelete && op.data != null) {
            _recycleBin
                .insert(0, RecycleBinEntry.fromMap(op.data!, docId: op.docId));
          }
          break;
        case kAuditLogsCollection:
          _auditLogs.removeWhere((e) => e.id == op.docId);
          if (!op.isDelete && op.data != null) {
            _auditLogs
                .insert(0, AuditLogEntry.fromMap(op.data!, docId: op.docId));
          }
          break;
      }
    }
    _emitLocal();

    // 2. Non-blocking durable Cloud Firestore sync (zero loading spinner!)
    _enqueueFirestoreBatch(ops);
  }

  List<InventoryItem> _inWarehouseDocsForModel(String modelNumber) {
    final norm = modelNumber.trim().toUpperCase();
    return _items
        .where((e) => e.isInWarehouse && e.modelNumber.trim().toUpperCase() == norm)
        .toList();
  }

  Map<String, int> _mergeWarehouseMaps(List<InventoryItem> docs) {
    final merged = <String, int>{};
    for (final doc in docs) {
      doc.effectiveWarehouseQuantities.forEach((wh, qty) {
        if (qty > 0) merged[wh] = (merged[wh] ?? 0) + qty;
      });
    }
    return merged;
  }

  // ===========================================================================
  // LEGACY RETURN AUTO-SYNC
  // ===========================================================================

  Future<void> _maybeRunLegacyReturnSync() async {
    if (_legacyReturnSynced || !_invoicesLoaded || !_transactionsLoaded) return;
    _legacyReturnSynced = true;

    final existingInvNums =
        _invoices.map((e) => e.invoiceNumber.trim().toUpperCase()).toSet();

    final orphanReturns = _transactions.where((tx) {
      if (!tx.isReturn) return false;
      final inv = (tx.invoiceNumber ?? '').trim().toUpperCase();
      if (inv.isEmpty) return true;
      return !existingInvNums.contains(inv);
    }).toList();

    if (orphanReturns.isEmpty) return;

    orphanReturns.sort((a, b) => a.date.compareTo(b.date));

    var nextNum = _scanLocalMaxInvoice('R');
    if (_db != null) {
      try {
        final snap = await _db!
            .collection(kCountersCollection)
            .doc(kInvoicesCounterDoc)
            .get();
        final dbCounter = (snap.data()?['returnCounter'] as num?)?.toInt() ?? 0;
        nextNum = max(nextNum, dbCounter);
      } catch (_) {}
    } else {
      nextNum = max(nextNum, _localCounters['returnCounter'] ?? 0);
    }

    final ops = <_BatchOp>[];
    for (final tx in orphanReturns) {
      nextNum += 1;
      final invNo = 'R-$nextNum';
      final updatedTx = tx.copyWith(invoiceNumber: invNo);
      ops.add(_BatchOp.set(kTransactionsCollection, tx.id, updatedTx.toMap()));

      final inv = Invoice(
        invoiceNumber: invNo,
        invoiceType: 'Return',
        customerName: (tx.customerName ?? '').isNotEmpty
            ? tx.customerName!
            : 'Return Stock',
        vehicleType: tx.vehicleType ?? 'Ref',
        vehicleNumber: tx.vehicleNumber,
        saleDate: tx.date,
        createdAt: DateTime.now().toIso8601String(),
        notes: tx.note.isNotEmpty ? tx.note : null,
        items: [
          InvoiceLineItem(
            modelNumber: tx.modelNumber,
            itemName: tx.itemName,
            warehouseNumber: tx.warehouseNumber,
            quantity: tx.quantity,
          ),
        ],
        totalQuantity: tx.quantity,
      );
      ops.add(_BatchOp.set(kInvoicesCollection, invNo, inv.toMap()));
    }

    ops.add(_BatchOp.set(
      kCountersCollection,
      kInvoicesCounterDoc,
      {'returnCounter': nextNum},
      merge: true,
    ));

    await _commitOps(ops);
  }

  // ===========================================================================
  // 6C. ADD ITEM (WITH CONSOLIDATION & DEDUPLICATION)
  // ===========================================================================

  Future<ServiceResult<InventoryItem>> addItem({
    required String modelNumber,
    required String itemName,
    String category = '',
    String oracleCode = '',
    String warehouseNumber = kDefaultWarehouse,
    required int quantity,
    String? dateAdded,
    String? notes,
  }) async {
    await ensureInitialized();
    final model = modelNumber.trim().toUpperCase();
    if (model.isEmpty) return ServiceResult.fail('Model number is required.');
    final qty = max(1, quantity);
    final wh = warehouseNumber.trim().isEmpty
        ? kDefaultWarehouse
        : warehouseNumber.trim();
    final date = (dateAdded == null || dateAdded.trim().isEmpty)
        ? AppDateUtils.today()
        : dateAdded.trim();
    final resolvedName = itemName.trim().isEmpty ? 'Item $model' : itemName.trim();

    final existing = _inWarehouseDocsForModel(model);
    final ops = <_BatchOp>[];
    late InventoryItem resultItem;

    if (existing.isEmpty) {
      final id = _genId('item');
      resultItem = InventoryItem(
        id: id,
        modelNumber: model,
        itemName: resolvedName,
        category: category.trim(),
        oracleCode: oracleCode.trim(),
        warehouseNumber: wh,
        warehouseQuantities: {wh: qty},
        quantity: qty,
        originalQuantity: qty,
        status: 'In Warehouse',
        dateAdded: date,
        notes: (notes != null && notes.trim().isNotEmpty) ? notes.trim() : null,
      );
      ops.add(_BatchOp.set(kItemsCollection, id, resultItem.toMap()));
    } else {
      final primary = existing.first;
      final merged = _mergeWarehouseMaps(existing);
      merged[wh] = (merged[wh] ?? 0) + qty;
      final totalQty = InventoryItem.sumWarehouseMap(merged);
      final origQty = (primary.originalQuantity ?? primary.quantity) + qty;

      resultItem = primary.copyWith(
        modelNumber: model,
        itemName: itemName.trim().isNotEmpty ? itemName.trim() : primary.itemName,
        category: category.trim().isNotEmpty ? category.trim() : primary.category,
        oracleCode:
            oracleCode.trim().isNotEmpty ? oracleCode.trim() : primary.oracleCode,
        warehouseNumber: InventoryItem.primaryWarehouseFromMap(merged),
        warehouseQuantities: merged,
        quantity: totalQty,
        originalQuantity: origQty,
        dateAdded: date,
        notes: (notes != null && notes.trim().isNotEmpty)
            ? notes.trim()
            : primary.notes,
      );
      ops.add(_BatchOp.set(kItemsCollection, primary.id, resultItem.toMap()));
      for (final dup in existing.skip(1)) {
        ops.add(_BatchOp.delete(kItemsCollection, dup.id));
      }
    }

    await _commitOps(ops);
    return ServiceResult.ok(resultItem);
  }

  // ===========================================================================
  // 6D. UPDATE ITEM DETAILS (BOTH IN WAREHOUSE & STOCK-SAFE SOLD)
  // ===========================================================================

  Future<ServiceResult<void>> updateItemDetails(
    String id, {
    required String modelNumber,
    required String itemName,
    String category = '',
    String oracleCode = '',
    required String warehouseNumber,
    required int quantity,
    required String dateAdded,
    String? saleDate,
    String? customerName,
    String? vehicleType,
    String? vehicleNumber,
    String? notes,
  }) async {
    await ensureInitialized();
    final idx = _items.indexWhere((e) => e.id == id);
    if (idx == -1) return ServiceResult.fail('Item not found.');
    final oldItem = _items[idx];
    final newModel = modelNumber.trim().toUpperCase();
    final newWh = warehouseNumber.trim().isEmpty
        ? kDefaultWarehouse
        : warehouseNumber.trim();
    final newQty = max(0, quantity);

    final ops = <_BatchOp>[];

    if (oldItem.isInWarehouse) {
      final existing = _inWarehouseDocsForModel(oldItem.modelNumber);
      final merged = _mergeWarehouseMaps(existing);
      if (newQty > 0) {
        merged[newWh] = newQty;
      } else {
        merged.remove(newWh);
      }
      final totalQty = InventoryItem.sumWarehouseMap(merged);
      final updated = oldItem.copyWith(
        modelNumber: newModel,
        itemName: itemName.trim().isEmpty ? 'Item $newModel' : itemName.trim(),
        category: category.trim(),
        oracleCode: oracleCode.trim(),
        warehouseNumber: merged.isNotEmpty
            ? InventoryItem.primaryWarehouseFromMap(merged)
            : newWh,
        warehouseQuantities: merged,
        quantity: totalQty,
        dateAdded: dateAdded,
        notes: (notes != null && notes.trim().isNotEmpty) ? notes.trim() : null,
      );
      ops.add(_BatchOp.set(kItemsCollection, oldItem.id, updated.toMap()));
      for (final dup in existing.where((d) => d.id != oldItem.id)) {
        ops.add(_BatchOp.delete(kItemsCollection, dup.id));
      }
      await _commitOps(ops);
      return ServiceResult.ok();
    } else {
      // Sold item: stock-safe adjustment
      final oldModel = oldItem.modelNumber.trim().toUpperCase();
      final oldWh = oldItem.warehouseNumber.trim().isEmpty
          ? kDefaultWarehouse
          : oldItem.warehouseNumber.trim();
      final oldQty = oldItem.quantity;

      final modelMaps = <String, Map<String, int>>{};
      final modelDocs = <String, List<InventoryItem>>{};

      for (final m in {oldModel, newModel}) {
        final docs = _inWarehouseDocsForModel(m);
        modelDocs[m] = docs;
        modelMaps[m] = _mergeWarehouseMaps(docs);
      }

      // 1. Restore old sold quantity back to old (model, wh)
      modelMaps[oldModel]![oldWh] = (modelMaps[oldModel]![oldWh] ?? 0) + oldQty;

      // 2. Check availability for new (model, wh)
      final avail = modelMaps[newModel]![newWh] ?? 0;
      if (avail < newQty) {
        return ServiceResult.fail(
          'Only $avail unit(s) available in warehouse $newWh. Cannot set sold quantity to $newQty.',
        );
      }

      // 3. Deduct newQty
      final left = avail - newQty;
      if (left > 0) {
        modelMaps[newModel]![newWh] = left;
      } else {
        modelMaps[newModel]!.remove(newWh);
      }

      // 4. Commit affected In Warehouse docs
      for (final m in {oldModel, newModel}) {
        final docs = modelDocs[m]!;
        final map = InventoryItem.cleanWarehouseMap(modelMaps[m]);
        final total = InventoryItem.sumWarehouseMap(map);

        if (docs.isEmpty) {
          if (total > 0) {
            final newId = _genId('item');
            final restored = InventoryItem(
              id: newId,
              modelNumber: m,
              itemName: m == newModel ? itemName : oldItem.itemName,
              category: oldItem.category,
              oracleCode: oldItem.oracleCode,
              warehouseNumber: InventoryItem.primaryWarehouseFromMap(map),
              warehouseQuantities: map,
              quantity: total,
              originalQuantity: total,
              status: 'In Warehouse',
              dateAdded: oldItem.dateAdded,
            );
            ops.add(_BatchOp.set(kItemsCollection, newId, restored.toMap()));
          }
        } else {
          final primary = docs.first;
          if (total <= 0) {
            for (final d in docs) {
              ops.add(_BatchOp.delete(kItemsCollection, d.id));
            }
          } else {
            final updatedPrimary = primary.copyWith(
              warehouseQuantities: map,
              warehouseNumber: InventoryItem.primaryWarehouseFromMap(map),
              quantity: total,
            );
            ops.add(_BatchOp.set(
                kItemsCollection, primary.id, updatedPrimary.toMap()));
            for (final dup in docs.skip(1)) {
              ops.add(_BatchOp.delete(kItemsCollection, dup.id));
            }
          }
        }
      }

      final updatedSold = oldItem.copyWith(
        modelNumber: newModel,
        itemName: itemName.trim().isEmpty ? 'Item $newModel' : itemName.trim(),
        category: category.trim(),
        oracleCode: oracleCode.trim(),
        warehouseNumber: newWh,
        quantity: newQty,
        dateAdded: dateAdded,
        saleDate: saleDate ?? oldItem.saleDate,
        customerName: customerName ?? oldItem.customerName,
        vehicleType: vehicleType ?? oldItem.vehicleType,
        vehicleNumber: vehicleNumber?.trim().toUpperCase(),
        notes: (notes != null && notes.trim().isNotEmpty) ? notes.trim() : null,
      );
      ops.add(_BatchOp.set(kItemsCollection, oldItem.id, updatedSold.toMap()));
      await _commitOps(ops);
      return ServiceResult.ok();
    }
  }

  // ===========================================================================
  // 6E. SELL MULTIPLE ITEMS (DISPATCH)
  // ===========================================================================

  Future<ServiceResult<Invoice>> sellMultipleItems({
    required String customerName,
    String? vehicleType,
    String? vehicleNumber,
    required String saleDate,
    String? notes,
    required List<SaleLineInput> saleItems,
    String? templateId,
    int? templateVersion,
  }) async {
    await ensureInitialized();
    final trimmedCustomer = customerName.trim();
    if (trimmedCustomer.isEmpty) {
      return ServiceResult.fail('Customer name is required.');
    }
    if (saleItems.isEmpty) {
      return ServiceResult.fail('Please add at least one item to sell.');
    }

    // Build in-memory maps of all affected In Warehouse models
    final modelDocs = <String, List<InventoryItem>>{};
    final workingMaps = <String, Map<String, int>>{};
    final modelMeta = <String, InventoryItem>{};

    for (final line in saleItems) {
      final model = line.modelNumber.trim().toUpperCase();
      if (!workingMaps.containsKey(model)) {
        final docs = _inWarehouseDocsForModel(model);
        modelDocs[model] = docs;
        workingMaps[model] = _mergeWarehouseMaps(docs);
        if (docs.isNotEmpty) modelMeta[model] = docs.first;
      }
    }

    // Validate & allocate sequentially
    final plannedAllocations = <({SaleLineInput line, List<StockAllocation> allocs})>[];
    for (final line in saleItems) {
      final model = line.modelNumber.trim().toUpperCase();
      if (line.quantity <= 0) {
        return ServiceResult.fail('Quantity for $model must be at least 1.');
      }
      final res = allocateStock(
        warehouseQuantities: workingMaps[model] ?? {},
        preferredWarehouse: line.warehouseNumber,
        quantity: line.quantity,
      );
      if (!res.success) {
        return ServiceResult.fail('$model: ${res.error}');
      }
      workingMaps[model] = res.nextMap;
      plannedAllocations.add((line: line, allocs: res.allocations));
    }

    final invoiceNumber = await allocateInvoiceNumber('Sold');
    final ops = <_BatchOp>[];

    // Update affected In Warehouse docs
    for (final entry in workingMaps.entries) {
      final model = entry.key;
      final docs = modelDocs[model] ?? [];
      if (docs.isEmpty) continue;
      final primary = docs.first;
      final nextMap = InventoryItem.cleanWarehouseMap(entry.value);
      final total = InventoryItem.sumWarehouseMap(nextMap);

      final updatedPrimary = primary.copyWith(
        warehouseQuantities: nextMap,
        warehouseNumber: nextMap.isNotEmpty
            ? InventoryItem.primaryWarehouseFromMap(nextMap)
            : primary.warehouseNumber,
        quantity: total,
      );
      ops.add(_BatchOp.set(kItemsCollection, primary.id, updatedPrimary.toMap()));
      for (final dup in docs.skip(1)) {
        ops.add(_BatchOp.delete(kItemsCollection, dup.id));
      }
    }

    // Create Sold docs and invoice line items
    final invoiceLines = <InvoiceLineItem>[];
    final normVehicleNo =
        (vehicleNumber != null && vehicleNumber.trim().isNotEmpty)
            ? vehicleNumber.trim().toUpperCase()
            : null;
    final normVehicleType = (vehicleType != null && vehicleType.trim().isNotEmpty)
        ? vehicleType.trim()
        : 'Vehicle#';

    for (final entry in plannedAllocations) {
      final line = entry.line;
      final model = line.modelNumber.trim().toUpperCase();
      final meta = modelMeta[model];
      final itemName = line.itemName.trim().isNotEmpty
          ? line.itemName.trim()
          : (meta?.itemName ?? 'Item $model');

      for (final alloc in entry.allocs) {
        final soldId = _genId('sale');
        final soldDoc = InventoryItem(
          id: soldId,
          modelNumber: model,
          itemName: itemName,
          category: meta?.category ?? '',
          oracleCode: meta?.oracleCode ?? '',
          warehouseNumber: alloc.warehouseNumber,
          quantity: alloc.quantity,
          status: 'Sold',
          dateAdded: meta?.dateAdded ?? saleDate,
          saleDate: saleDate,
          customerName: trimmedCustomer,
          vehicleType: normVehicleType,
          vehicleNumber: normVehicleNo,
          invoiceNumber: invoiceNumber,
          notes: (notes != null && notes.trim().isNotEmpty) ? notes.trim() : null,
        );
        ops.add(_BatchOp.set(kItemsCollection, soldId, soldDoc.toMap()));

        invoiceLines.add(InvoiceLineItem(
          modelNumber: model,
          itemName: itemName,
          warehouseNumber: alloc.warehouseNumber,
          quantity: alloc.quantity,
        ));
      }
    }

    final totalQty = invoiceLines.fold<int>(0, (s, l) => s + l.quantity);
    final invoice = Invoice(
      invoiceNumber: invoiceNumber,
      invoiceType: 'Sold',
      customerName: trimmedCustomer,
      vehicleType: normVehicleType,
      vehicleNumber: normVehicleNo,
      saleDate: saleDate,
      createdAt: DateTime.now().toIso8601String(),
      notes: (notes != null && notes.trim().isNotEmpty) ? notes.trim() : null,
      items: invoiceLines,
      totalQuantity: totalQty,
      templateId: templateId,
      templateVersion: templateVersion,
    );
    ops.add(_BatchOp.set(kInvoicesCollection, invoiceNumber, invoice.toMap()));

    await _commitOps(ops);
    return ServiceResult.ok(invoice);
  }

  // ===========================================================================
  // 6F. PURCHASE / RETURN MULTIPLE ITEMS
  // ===========================================================================

  Future<ServiceResult<Invoice>> purchaseMultipleItems({
    required String supplierName,
    required String purchaseDate,
    String? notes,
    required String transactionType, // "Purchase" | "Return"
    String? vehicleType,
    String? vehicleNumber,
    required List<PurchaseLineInput> purchaseItems,
    String? templateId,
    int? templateVersion,
  }) async {
    await ensureInitialized();
    if (purchaseItems.isEmpty) {
      return ServiceResult.fail('Please add at least one item.');
    }

    final resolvedType = transactionType == 'Return' ? 'Return' : 'Purchase';
    final partyName = supplierName.trim().isEmpty
        ? (resolvedType == 'Return' ? 'Return Stock' : 'Supplier')
        : supplierName.trim();

    final invoiceNumber = await allocateInvoiceNumber(resolvedType);
    final ops = <_BatchOp>[];

    final modelDocs = <String, List<InventoryItem>>{};
    final workingMaps = <String, Map<String, int>>{};
    final modelMeta = <String, PurchaseLineInput>{};

    for (final line in purchaseItems) {
      final model = line.modelNumber.trim().toUpperCase();
      if (!workingMaps.containsKey(model)) {
        final docs = _inWarehouseDocsForModel(model);
        modelDocs[model] = docs;
        workingMaps[model] = _mergeWarehouseMaps(docs);
      }
      final wh = line.warehouseNumber.trim().isEmpty
          ? kDefaultWarehouse
          : line.warehouseNumber.trim();
      workingMaps[model]![wh] = (workingMaps[model]![wh] ?? 0) + max(1, line.quantity);
      modelMeta[model] = line;
    }

    // Upsert In Warehouse docs
    for (final entry in workingMaps.entries) {
      final model = entry.key;
      final map = InventoryItem.cleanWarehouseMap(entry.value);
      final total = InventoryItem.sumWarehouseMap(map);
      final docs = modelDocs[model] ?? [];
      final meta = modelMeta[model]!;
      final addedQty = purchaseItems
          .where((p) => p.modelNumber.trim().toUpperCase() == model)
          .fold<int>(0, (s, p) => s + max(1, p.quantity));

      if (docs.isEmpty) {
        final newId = _genId('item');
        final newItem = InventoryItem(
          id: newId,
          modelNumber: model,
          itemName:
              meta.itemName.trim().isEmpty ? 'Item $model' : meta.itemName.trim(),
          category: meta.category.trim(),
          oracleCode: meta.oracleCode.trim(),
          warehouseNumber: InventoryItem.primaryWarehouseFromMap(map),
          warehouseQuantities: map,
          quantity: total,
          originalQuantity: total,
          status: 'In Warehouse',
          dateAdded: purchaseDate,
          notes: (notes != null && notes.trim().isNotEmpty) ? notes.trim() : null,
        );
        ops.add(_BatchOp.set(kItemsCollection, newId, newItem.toMap()));
      } else {
        final primary = docs.first;
        final updated = primary.copyWith(
          itemName: meta.itemName.trim().isNotEmpty
              ? meta.itemName.trim()
              : primary.itemName,
          category: meta.category.trim().isNotEmpty
              ? meta.category.trim()
              : primary.category,
          oracleCode: meta.oracleCode.trim().isNotEmpty
              ? meta.oracleCode.trim()
              : primary.oracleCode,
          warehouseNumber: InventoryItem.primaryWarehouseFromMap(map),
          warehouseQuantities: map,
          quantity: total,
          originalQuantity: (primary.originalQuantity ?? primary.quantity) + addedQty,
        );
        ops.add(_BatchOp.set(kItemsCollection, primary.id, updated.toMap()));
        for (final dup in docs.skip(1)) {
          ops.add(_BatchOp.delete(kItemsCollection, dup.id));
        }
      }
    }

    // Create transactions + invoice lines
    final invoiceLines = <InvoiceLineItem>[];
    final normVehNo = (vehicleNumber != null && vehicleNumber.trim().isNotEmpty)
        ? vehicleNumber.trim().toUpperCase()
        : null;
    final normVehType = (vehicleType != null && vehicleType.trim().isNotEmpty)
        ? vehicleType.trim()
        : 'Ref';

    for (final line in purchaseItems) {
      final model = line.modelNumber.trim().toUpperCase();
      final wh = line.warehouseNumber.trim().isEmpty
          ? kDefaultWarehouse
          : line.warehouseNumber.trim();
      final qty = max(1, line.quantity);
      final name =
          line.itemName.trim().isEmpty ? 'Item $model' : line.itemName.trim();

      final txId = _genId('tx');
      final tx = StockTransaction(
        id: txId,
        transactionType: resolvedType,
        modelNumber: model,
        itemName: name,
        oracleCode: line.oracleCode.trim(),
        warehouseNumber: wh,
        quantity: qty,
        date: purchaseDate,
        note: notes?.trim() ?? '',
        invoiceNumber: invoiceNumber,
        customerName: partyName,
        vehicleType: normVehType,
        vehicleNumber: normVehNo,
      );
      ops.add(_BatchOp.set(kTransactionsCollection, txId, tx.toMap()));

      invoiceLines.add(InvoiceLineItem(
        modelNumber: model,
        itemName: name,
        warehouseNumber: wh,
        quantity: qty,
      ));
    }

    final invoice = Invoice(
      invoiceNumber: invoiceNumber,
      invoiceType: resolvedType,
      customerName: partyName,
      vehicleType: normVehType,
      vehicleNumber: normVehNo,
      saleDate: purchaseDate,
      createdAt: DateTime.now().toIso8601String(),
      notes: (notes != null && notes.trim().isNotEmpty) ? notes.trim() : null,
      items: invoiceLines,
      totalQuantity: invoiceLines.fold<int>(0, (s, l) => s + l.quantity),
      templateId: templateId,
      templateVersion: templateVersion,
    );
    ops.add(_BatchOp.set(kInvoicesCollection, invoiceNumber, invoice.toMap()));

    await _commitOps(ops);
    return ServiceResult.ok(invoice);
  }

  Future<ServiceResult<Invoice>> purchaseReturnItem({
    required String modelNumber,
    required String itemName,
    String oracleCode = '',
    String category = '',
    required String warehouseNumber,
    required int quantity,
    required String date,
    String? notes,
    String transactionType = 'Purchase',
    String supplierName = 'Direct Purchase',
  }) {
    return purchaseMultipleItems(
      supplierName: supplierName,
      purchaseDate: date,
      notes: notes,
      transactionType: transactionType,
      purchaseItems: [
        PurchaseLineInput(
          modelNumber: modelNumber,
          itemName: itemName,
          oracleCode: oracleCode,
          category: category,
          warehouseNumber: warehouseNumber,
          quantity: quantity,
        ),
      ],
    );
  }

  // ===========================================================================
  // 6G. UPDATE INVOICE (FULL DELTA RECONCILIATION)
  // ===========================================================================

  Future<ServiceResult<Invoice>> updateInvoice(
    String invoiceNumber,
    Invoice updatedData, {
    String modifiedBy = 'Admin',
  }) async {
    await ensureInitialized();
    final idx = _invoices.indexWhere((e) => e.invoiceNumber == invoiceNumber);
    if (idx == -1) return ServiceResult.fail('Invoice $invoiceNumber not found.');
    final oldInv = _invoices[idx];
    final invType = oldInv.resolvedType;

    Map<String, int> aggregateByKey(List<InvoiceLineItem> lines) {
      final out = <String, int>{};
      for (final l in lines) {
        final key =
            '${l.modelNumber.trim().toUpperCase()}__${l.warehouseNumber.trim().isEmpty ? kDefaultWarehouse : l.warehouseNumber.trim()}';
        out[key] = (out[key] ?? 0) + l.quantity;
      }
      return out;
    }

    final oldAgg = aggregateByKey(oldInv.items);
    final newAgg = aggregateByKey(updatedData.items);
    final allKeys = {...oldAgg.keys, ...newAgg.keys};

    // Gather affected models
    final affectedModels = <String>{};
    for (final k in allKeys) {
      affectedModels.add(k.split('__').first);
    }

    final modelDocs = <String, List<InventoryItem>>{};
    final workingMaps = <String, Map<String, int>>{};
    for (final m in affectedModels) {
      final docs = _inWarehouseDocsForModel(m);
      modelDocs[m] = docs;
      workingMaps[m] = _mergeWarehouseMaps(docs);
    }

    final ops = <_BatchOp>[];

    if (invType == 'Purchase' || invType == 'Return') {
      for (final key in allKeys) {
        final parts = key.split('__');
        final model = parts[0];
        final wh = parts[1];
        final delta = (newAgg[key] ?? 0) - (oldAgg[key] ?? 0);
        if (delta == 0) continue;
        final current = workingMaps[model]![wh] ?? 0;
        final next = max(0, current + delta);
        if (next > 0) {
          workingMaps[model]![wh] = next;
        } else {
          workingMaps[model]!.remove(wh);
        }
      }

      // Commit In Warehouse docs
      _appendWarehouseDocOps(
        ops: ops,
        affectedModels: affectedModels,
        modelDocs: modelDocs,
        workingMaps: workingMaps,
        fallbackItems: updatedData.items,
        fallbackDate: updatedData.saleDate,
      );

      // Update linked transactions to stay in sync
      for (final tx in _transactions
          .where((t) => t.invoiceNumber == invoiceNumber)) {
        ops.add(_BatchOp.delete(kTransactionsCollection, tx.id));
      }
      for (final line in updatedData.items) {
        final txId = _genId('tx');
        final tx = StockTransaction(
          id: txId,
          transactionType: invType,
          modelNumber: line.modelNumber.trim().toUpperCase(),
          itemName: line.itemName,
          warehouseNumber: line.warehouseNumber,
          quantity: line.quantity,
          date: updatedData.saleDate,
          note: updatedData.notes ?? '',
          invoiceNumber: invoiceNumber,
          customerName: updatedData.customerName,
          vehicleType: updatedData.vehicleType,
          vehicleNumber: updatedData.vehicleNumber,
        );
        ops.add(_BatchOp.set(kTransactionsCollection, txId, tx.toMap()));
      }
    } else {
      // Sold invoice delta check
      for (final key in allKeys) {
        final parts = key.split('__');
        final model = parts[0];
        final wh = parts[1];
        final delta = (newAgg[key] ?? 0) - (oldAgg[key] ?? 0);
        if (delta > 0) {
          final avail = workingMaps[model]![wh] ?? 0;
          if (avail < delta) {
            return ServiceResult.fail(
              'Insufficient stock for model "$model" in warehouse $wh. Available: $avail, Additional needed: $delta.',
            );
          }
        }
      }

      // Apply deltas (current - delta)
      for (final key in allKeys) {
        final parts = key.split('__');
        final model = parts[0];
        final wh = parts[1];
        final delta = (newAgg[key] ?? 0) - (oldAgg[key] ?? 0);
        if (delta == 0) continue;
        final current = workingMaps[model]![wh] ?? 0;
        final next = max(0, current - delta);
        if (next > 0) {
          workingMaps[model]![wh] = next;
        } else {
          workingMaps[model]!.remove(wh);
        }
      }

      _appendWarehouseDocOps(
        ops: ops,
        affectedModels: affectedModels,
        modelDocs: modelDocs,
        workingMaps: workingMaps,
        fallbackItems: updatedData.items,
        fallbackDate: updatedData.saleDate,
      );

      // Delete previous Sold docs linked to this invoice
      final oldSoldDocs = _items.where((item) {
        if (!item.isSold) return false;
        if (item.invoiceNumber == invoiceNumber) return true;
        if ((item.invoiceNumber ?? '').isEmpty &&
            item.customerName == oldInv.customerName &&
            item.saleDate == oldInv.saleDate) {
          return true;
        }
        return false;
      });
      for (final s in oldSoldDocs) {
        ops.add(_BatchOp.delete(kItemsCollection, s.id));
      }

      // Insert fresh Sold docs
      for (final line in updatedData.items) {
        final soldId = _genId('sale');
        final soldDoc = InventoryItem(
          id: soldId,
          modelNumber: line.modelNumber.trim().toUpperCase(),
          itemName: line.itemName,
          warehouseNumber: line.warehouseNumber,
          quantity: line.quantity,
          status: 'Sold',
          dateAdded: updatedData.saleDate,
          saleDate: updatedData.saleDate,
          customerName: updatedData.customerName,
          vehicleType: updatedData.vehicleType ?? 'Vehicle#',
          vehicleNumber: updatedData.vehicleNumber?.trim().toUpperCase(),
          invoiceNumber: invoiceNumber,
          notes: updatedData.notes,
        );
        ops.add(_BatchOp.set(kItemsCollection, soldId, soldDoc.toMap()));
      }
    }

    final finalInvoice = updatedData.copyWith(
      invoiceNumber: invoiceNumber,
      invoiceType: invType,
      isModified: true,
      lastModifiedAt: DateTime.now().toIso8601String(),
      lastModifiedBy: modifiedBy,
      templateId: oldInv.templateId,
      templateVersion: oldInv.templateVersion,
    );
    ops.add(_BatchOp.set(
        kInvoicesCollection, invoiceNumber, finalInvoice.toMap()));

    await _commitOps(ops);
    return ServiceResult.ok(finalInvoice);
  }

  void _appendWarehouseDocOps({
    required List<_BatchOp> ops,
    required Set<String> affectedModels,
    required Map<String, List<InventoryItem>> modelDocs,
    required Map<String, Map<String, int>> workingMaps,
    required List<InvoiceLineItem> fallbackItems,
    required String fallbackDate,
  }) {
    for (final m in affectedModels) {
      final docs = modelDocs[m] ?? [];
      final map = InventoryItem.cleanWarehouseMap(workingMaps[m]);
      final total = InventoryItem.sumWarehouseMap(map);

      if (docs.isEmpty) {
        if (total > 0) {
          final matchLine = fallbackItems.cast<InvoiceLineItem?>().firstWhere(
                (l) => l!.modelNumber.trim().toUpperCase() == m,
                orElse: () => null,
              );
          final newId = _genId('item');
          final restored = InventoryItem(
            id: newId,
            modelNumber: m,
            itemName: matchLine?.itemName ?? 'Item $m',
            warehouseNumber: InventoryItem.primaryWarehouseFromMap(map),
            warehouseQuantities: map,
            quantity: total,
            originalQuantity: total,
            status: 'In Warehouse',
            dateAdded: fallbackDate,
          );
          ops.add(_BatchOp.set(kItemsCollection, newId, restored.toMap()));
        }
      } else {
        if (total <= 0) {
          for (final d in docs) {
            ops.add(_BatchOp.delete(kItemsCollection, d.id));
          }
        } else {
          final primary = docs.first;
          final updated = primary.copyWith(
            warehouseQuantities: map,
            warehouseNumber: InventoryItem.primaryWarehouseFromMap(map),
            quantity: total,
          );
          ops.add(_BatchOp.set(kItemsCollection, primary.id, updated.toMap()));
          for (final dup in docs.skip(1)) {
            ops.add(_BatchOp.delete(kItemsCollection, dup.id));
          }
        }
      }
    }
  }

  // ===========================================================================
  // 6H. DELETE INVOICE (FULL STOCK ROLLBACK)
  // ===========================================================================

  Future<ServiceResult<void>> deleteInvoice(
    String invoiceNumber, {
    String deletedBy = 'Admin',
    String sourceModule = 'Invoice Management',
  }) async {
    await ensureInitialized();
    final idx = _invoices.indexWhere((e) => e.invoiceNumber == invoiceNumber);
    if (idx == -1) return ServiceResult.fail('Invoice not found.');
    final inv = _invoices[idx];
    final invType = inv.resolvedType;
    final ops = <_BatchOp>[];

    // Move full invoice record to Recycle Bin before removing from active invoices
    final binId = _genId('bin_inv');
    final binEntry = RecycleBinEntry(
      id: binId,
      recordType: 'invoice',
      recordId: inv.invoiceNumber,
      recordName: 'Invoice #${inv.invoiceNumber} — ${inv.customerName}',
      subtitle:
          '$invType • ${inv.saleDate} • ${inv.items.length} line(s) • ${inv.totalQuantity} PCS',
      sourceModule: sourceModule,
      deletedBy: deletedBy,
      deletedAt: DateTime.now().toIso8601String(),
      payload: inv.toMap(),
    );
    ops.add(_BatchOp.set(kRecycleBinCollection, binId, binEntry.toMap()));
    ops.add(_BatchOp.delete(kInvoicesCollection, invoiceNumber));

    final affectedModels =
        inv.items.map((l) => l.modelNumber.trim().toUpperCase()).toSet();
    final modelDocs = <String, List<InventoryItem>>{};
    final workingMaps = <String, Map<String, int>>{};
    for (final m in affectedModels) {
      final docs = _inWarehouseDocsForModel(m);
      modelDocs[m] = docs;
      workingMaps[m] = _mergeWarehouseMaps(docs);
    }

    if (invType == 'Purchase' || invType == 'Return') {
      for (final tx
          in _transactions.where((t) => t.invoiceNumber == invoiceNumber)) {
        ops.add(_BatchOp.delete(kTransactionsCollection, tx.id));
      }
      for (final line in inv.items) {
        final m = line.modelNumber.trim().toUpperCase();
        final wh = line.warehouseNumber.trim().isEmpty
            ? kDefaultWarehouse
            : line.warehouseNumber.trim();
        final current = workingMaps[m]![wh] ?? 0;
        final next = max(0, current - line.quantity);
        if (next > 0) {
          workingMaps[m]![wh] = next;
        } else {
          workingMaps[m]!.remove(wh);
        }
      }
    } else {
      // Sold invoice: delete linked Sold docs & restore stock
      for (final s in _items.where((i) =>
          i.isSold &&
          (i.invoiceNumber == invoiceNumber ||
              ((i.invoiceNumber ?? '').isEmpty &&
                  i.customerName == inv.customerName &&
                  i.saleDate == inv.saleDate)))) {
        ops.add(_BatchOp.delete(kItemsCollection, s.id));
      }
      for (final line in inv.items) {
        final m = line.modelNumber.trim().toUpperCase();
        final wh = line.warehouseNumber.trim().isEmpty
            ? kDefaultWarehouse
            : line.warehouseNumber.trim();
        workingMaps[m]![wh] = (workingMaps[m]![wh] ?? 0) + line.quantity;
      }
    }

    _appendWarehouseDocOps(
      ops: ops,
      affectedModels: affectedModels,
      modelDocs: modelDocs,
      workingMaps: workingMaps,
      fallbackItems: inv.items,
      fallbackDate: inv.saleDate,
    );

    await _commitOps(ops);
    return ServiceResult.ok();
  }

  // ===========================================================================
  // 6I. TRANSACTIONS & BULK ITEM DELETION
  // ===========================================================================

  Future<ServiceResult<void>> updateTransaction(
    String txId, {
    required int quantity,
    required String warehouseNumber,
    required String date,
    required String note,
  }) async {
    await ensureInitialized();
    final idx = _transactions.indexWhere((t) => t.id == txId);
    if (idx == -1) return ServiceResult.fail('Transaction not found.');
    final oldTx = _transactions[idx];
    final model = oldTx.modelNumber.trim().toUpperCase();
    final oldWh = oldTx.warehouseNumber.trim().isEmpty
        ? kDefaultWarehouse
        : oldTx.warehouseNumber.trim();
    final newWh = warehouseNumber.trim().isEmpty
        ? kDefaultWarehouse
        : warehouseNumber.trim();
    final newQty = max(1, quantity);

    final docs = _inWarehouseDocsForModel(model);
    final map = _mergeWarehouseMaps(docs);

    final availOldWh = map[oldWh] ?? 0;
    if (availOldWh < oldTx.quantity) {
      return ServiceResult.fail(
        'Cannot edit transaction: only $availOldWh unit(s) remain in WH #$oldWh (need ${oldTx.quantity} to adjust).',
      );
    }

    final afterDeduct = availOldWh - oldTx.quantity;
    if (afterDeduct > 0) {
      map[oldWh] = afterDeduct;
    } else {
      map.remove(oldWh);
    }
    map[newWh] = (map[newWh] ?? 0) + newQty;

    final ops = <_BatchOp>[];
    _appendWarehouseDocOps(
      ops: ops,
      affectedModels: {model},
      modelDocs: {model: docs},
      workingMaps: {model: map},
      fallbackItems: [
        InvoiceLineItem(
          modelNumber: model,
          itemName: oldTx.itemName,
          warehouseNumber: newWh,
          quantity: newQty,
        ),
      ],
      fallbackDate: date,
    );

    final updatedTx = oldTx.copyWith(
      quantity: newQty,
      warehouseNumber: newWh,
      date: date,
      note: note.trim(),
    );
    ops.add(_BatchOp.set(kTransactionsCollection, txId, updatedTx.toMap()));
    await _commitOps(ops);
    return ServiceResult.ok();
  }

  Future<ServiceResult<void>> deleteTransactions(
    List<String> txIds, {
    String deletedBy = 'Admin',
    String sourceModule = 'Stock History',
  }) async {
    await ensureInitialized();
    if (txIds.isEmpty) return ServiceResult.ok();
    final targets =
        _transactions.where((t) => txIds.contains(t.id)).toList();
    if (targets.isEmpty) return ServiceResult.ok();

    final affectedModels =
        targets.map((t) => t.modelNumber.trim().toUpperCase()).toSet();
    final modelDocs = <String, List<InventoryItem>>{};
    final workingMaps = <String, Map<String, int>>{};
    for (final m in affectedModels) {
      final docs = _inWarehouseDocsForModel(m);
      modelDocs[m] = docs;
      workingMaps[m] = _mergeWarehouseMaps(docs);
    }

    final ops = <_BatchOp>[];
    for (final tx in targets) {
      final binId = _genId('bin_tx');
      final binEntry = RecycleBinEntry(
        id: binId,
        recordType: 'transaction',
        recordId: tx.id,
        recordName: '${tx.transactionType}: ${tx.modelNumber} (${tx.quantity} PCS)',
        subtitle: 'WH #${tx.warehouseNumber} • ${tx.date}',
        sourceModule: sourceModule,
        deletedBy: deletedBy,
        deletedAt: DateTime.now().toIso8601String(),
        payload: tx.toMap(),
      );
      ops.add(_BatchOp.set(kRecycleBinCollection, binId, binEntry.toMap()));
      ops.add(_BatchOp.delete(kTransactionsCollection, tx.id));
      final m = tx.modelNumber.trim().toUpperCase();
      final map = workingMaps[m]!;
      var remaining = tx.quantity;
      final pref = tx.warehouseNumber.trim().isEmpty
          ? kDefaultWarehouse
          : tx.warehouseNumber.trim();
      final order = [pref, ...map.keys.where((k) => k != pref).toList()..sort()];
      for (final wh in order) {
        if (remaining <= 0) break;
        final avail = map[wh] ?? 0;
        if (avail <= 0) continue;
        final take = min(avail, remaining);
        final left = avail - take;
        if (left > 0) {
          map[wh] = left;
        } else {
          map.remove(wh);
        }
        remaining -= take;
      }
    }

    _appendWarehouseDocOps(
      ops: ops,
      affectedModels: affectedModels,
      modelDocs: modelDocs,
      workingMaps: workingMaps,
      fallbackItems: const [],
      fallbackDate: AppDateUtils.today(),
    );

    await _commitOps(ops);
    return ServiceResult.ok();
  }

  Future<ServiceResult<void>> deleteMultipleItems(
    List<String> ids, {
    String deletedBy = 'Admin',
    String sourceModule = 'Inventory Management',
  }) async {
    await ensureInitialized();
    if (ids.isEmpty) return ServiceResult.ok();
    final idSet = ids.toSet();
    final selected = _items.where((i) => idSet.contains(i.id)).toList();
    if (selected.isEmpty) return ServiceResult.ok();

    final ops = <_BatchOp>[];

    // In-Warehouse deletions: soft-delete to Recycle Bin then remove active docs
    final inWhModelsToDelete = selected
        .where((i) => i.isInWarehouse)
        .map((i) => i.modelNumber.trim().toUpperCase())
        .toSet();
    for (final m in inWhModelsToDelete) {
      for (final doc in _inWarehouseDocsForModel(m)) {
        final binId = _genId('bin_item');
        final binEntry = RecycleBinEntry(
          id: binId,
          recordType: 'item',
          recordId: doc.id,
          recordName: '${doc.modelNumber} — ${doc.itemName}',
          subtitle: 'In Warehouse • WH #${doc.warehouseNumber} • ${doc.quantity} PCS',
          sourceModule: sourceModule,
          deletedBy: deletedBy,
          deletedAt: DateTime.now().toIso8601String(),
          payload: doc.toMap(),
        );
        ops.add(_BatchOp.set(kRecycleBinCollection, binId, binEntry.toMap()));
        ops.add(_BatchOp.delete(kItemsCollection, doc.id));
      }
    }

    // Sold deletions: soft-delete to Recycle Bin & restore quantities back to In Warehouse
    final soldToDelete = selected.where((i) => i.isSold).toList();
    if (soldToDelete.isNotEmpty) {
      final restoreModels =
          soldToDelete.map((s) => s.modelNumber.trim().toUpperCase()).toSet();
      final modelDocs = <String, List<InventoryItem>>{};
      final workingMaps = <String, Map<String, int>>{};
      for (final m in restoreModels) {
        final docs = _inWarehouseDocsForModel(m);
        modelDocs[m] = docs;
        workingMaps[m] = _mergeWarehouseMaps(docs);
      }

      for (final s in soldToDelete) {
        final binId = _genId('bin_item');
        final binEntry = RecycleBinEntry(
          id: binId,
          recordType: 'item',
          recordId: s.id,
          recordName: '${s.modelNumber} — ${s.itemName}',
          subtitle: 'Sold Record • WH #${s.warehouseNumber} • ${s.quantity} PCS',
          sourceModule: sourceModule,
          deletedBy: deletedBy,
          deletedAt: DateTime.now().toIso8601String(),
          payload: s.toMap(),
        );
        ops.add(_BatchOp.set(kRecycleBinCollection, binId, binEntry.toMap()));
        ops.add(_BatchOp.delete(kItemsCollection, s.id));
        final m = s.modelNumber.trim().toUpperCase();
        final wh = s.warehouseNumber.trim().isEmpty
            ? kDefaultWarehouse
            : s.warehouseNumber.trim();
        workingMaps[m]![wh] = (workingMaps[m]![wh] ?? 0) + s.quantity;
      }

      _appendWarehouseDocOps(
        ops: ops,
        affectedModels: restoreModels,
        modelDocs: modelDocs,
        workingMaps: workingMaps,
        fallbackItems: soldToDelete
            .map((s) => InvoiceLineItem(
                  modelNumber: s.modelNumber,
                  itemName: s.itemName,
                  warehouseNumber: s.warehouseNumber,
                  quantity: s.quantity,
                ))
            .toList(),
        fallbackDate: AppDateUtils.today(),
      );
    }

    await _commitOps(ops);
    return ServiceResult.ok();
  }

  Future<ServiceResult<void>> deleteModelsFromWarehouse(
    List<String> modelNumbers, {
    String deletedBy = 'Admin',
    String sourceModule = 'Warehouse Inventory',
  }) async {
    await ensureInitialized();
    final normSet = modelNumbers.map((m) => m.trim().toUpperCase()).toSet();
    final ops = <_BatchOp>[];
    for (final item in _items) {
      if (item.isInWarehouse &&
          normSet.contains(item.modelNumber.trim().toUpperCase())) {
        final binId = _genId('bin_item');
        final binEntry = RecycleBinEntry(
          id: binId,
          recordType: 'item',
          recordId: item.id,
          recordName: '${item.modelNumber} — ${item.itemName}',
          subtitle: 'In Warehouse • WH #${item.warehouseNumber} • ${item.quantity} PCS',
          sourceModule: sourceModule,
          deletedBy: deletedBy,
          deletedAt: DateTime.now().toIso8601String(),
          payload: item.toMap(),
        );
        ops.add(_BatchOp.set(kRecycleBinCollection, binId, binEntry.toMap()));
        ops.add(_BatchOp.delete(kItemsCollection, item.id));
      }
    }
    await _commitOps(ops);
    return ServiceResult.ok();
  }

  // ===========================================================================
  // RECYCLE BIN: RESTORE & ADMIN PERMANENT DELETE (WITH IMMUTABLE AUDIT LOGS)
  // ===========================================================================

  Future<ServiceResult<void>> restoreFromRecycleBin(
    String binId, {
    String restoredBy = 'Admin',
  }) async {
    await ensureInitialized();
    final idx = _recycleBin.indexWhere((e) => e.id == binId);
    if (idx == -1) return ServiceResult.fail('Recycle Bin item not found.');
    final entry = _recycleBin[idx];
    final ops = <_BatchOp>[];

    if (entry.recordType == 'invoice') {
      final inv = Invoice.fromMap(entry.payload, docId: entry.recordId);
      if (_invoices.any((i) => i.invoiceNumber == inv.invoiceNumber)) {
        return ServiceResult.fail(
            'Invoice #${inv.invoiceNumber} already exists in active records.');
      }

      // Re-apply stock & linked docs cleanly
      final affectedModels =
          inv.items.map((l) => l.modelNumber.trim().toUpperCase()).toSet();
      final modelDocs = <String, List<InventoryItem>>{};
      final workingMaps = <String, Map<String, int>>{};
      for (final m in affectedModels) {
        final docs = _inWarehouseDocsForModel(m);
        modelDocs[m] = docs;
        workingMaps[m] = _mergeWarehouseMaps(docs);
      }

      if (inv.resolvedType == 'Purchase' || inv.resolvedType == 'Return') {
        for (final line in inv.items) {
          final m = line.modelNumber.trim().toUpperCase();
          final wh = line.warehouseNumber.trim().isEmpty
              ? kDefaultWarehouse
              : line.warehouseNumber.trim();
          workingMaps[m]![wh] = (workingMaps[m]![wh] ?? 0) + line.quantity;
          final txId = _genId('tx');
          final tx = StockTransaction(
            id: txId,
            transactionType: inv.resolvedType,
            modelNumber: m,
            itemName: line.itemName,
            warehouseNumber: wh,
            quantity: line.quantity,
            date: inv.saleDate,
            note: inv.notes ?? '',
            invoiceNumber: inv.invoiceNumber,
            customerName: inv.customerName,
            vehicleType: inv.vehicleType,
            vehicleNumber: inv.vehicleNumber,
          );
          ops.add(_BatchOp.set(kTransactionsCollection, txId, tx.toMap()));
        }
      } else {
        for (final line in inv.items) {
          final m = line.modelNumber.trim().toUpperCase();
          final wh = line.warehouseNumber.trim().isEmpty
              ? kDefaultWarehouse
              : line.warehouseNumber.trim();
          final avail = workingMaps[m]![wh] ?? 0;
          final next = max(0, avail - line.quantity);
          if (next > 0) {
            workingMaps[m]![wh] = next;
          } else {
            workingMaps[m]!.remove(wh);
          }
          final soldId = _genId('sale');
          final soldDoc = InventoryItem(
            id: soldId,
            modelNumber: m,
            itemName: line.itemName,
            warehouseNumber: wh,
            quantity: line.quantity,
            status: 'Sold',
            dateAdded: inv.saleDate,
            saleDate: inv.saleDate,
            customerName: inv.customerName,
            vehicleType: inv.vehicleType ?? 'Vehicle#',
            vehicleNumber: inv.vehicleNumber,
            invoiceNumber: inv.invoiceNumber,
            notes: inv.notes,
          );
          ops.add(_BatchOp.set(kItemsCollection, soldId, soldDoc.toMap()));
        }
      }

      _appendWarehouseDocOps(
        ops: ops,
        affectedModels: affectedModels,
        modelDocs: modelDocs,
        workingMaps: workingMaps,
        fallbackItems: inv.items,
        fallbackDate: inv.saleDate,
      );
      ops.add(
          _BatchOp.set(kInvoicesCollection, inv.invoiceNumber, inv.toMap()));
    } else if (entry.recordType == 'item') {
      final item = InventoryItem.fromMap(entry.payload, docId: entry.recordId);
      final targetId = _items.any((i) => i.id == item.id)
          ? _genId('item')
          : item.id;
      ops.add(_BatchOp.set(
          kItemsCollection, targetId, item.copyWith(id: targetId).toMap()));
    } else if (entry.recordType == 'transaction') {
      final tx = StockTransaction.fromMap(entry.payload, docId: entry.recordId);
      final targetId = _transactions.any((t) => t.id == tx.id)
          ? _genId('tx')
          : tx.id;
      ops.add(_BatchOp.set(kTransactionsCollection, targetId,
          tx.copyWith(id: targetId).toMap()));
    }

    ops.add(_BatchOp.delete(kRecycleBinCollection, binId));
    final auditId = _genId('audit');
    final audit = AuditLogEntry(
      id: auditId,
      action: 'RESTORE',
      recordType: entry.recordType,
      recordId: entry.recordId,
      recordName: entry.recordName,
      sourceModule: entry.sourceModule,
      performedBy: restoredBy,
      timestamp: DateTime.now().toIso8601String(),
      details: 'Restored from Recycle Bin to ${entry.sourceModule}',
    );
    ops.add(_BatchOp.set(kAuditLogsCollection, auditId, audit.toMap()));
    await _commitOps(ops);
    return ServiceResult.ok();
  }

  /// Admin-only permanent deletion from Recycle Bin + immutable Audit Log entry.
  Future<ServiceResult<void>> permanentlyDeleteFromRecycleBin(
    String binId, {
    required String adminName,
  }) async {
    await ensureInitialized();
    final idx = _recycleBin.indexWhere((e) => e.id == binId);
    if (idx == -1) return ServiceResult.fail('Recycle Bin item not found.');
    final entry = _recycleBin[idx];

    final auditId = _genId('audit');
    final audit = AuditLogEntry(
      id: auditId,
      action: 'PERMANENT_DELETE',
      recordType: entry.recordType,
      recordId: entry.recordId,
      recordName: entry.recordName,
      sourceModule: entry.sourceModule,
      performedBy: adminName,
      timestamp: DateTime.now().toIso8601String(),
      details:
          'Permanently purged from database (originally deleted by ${entry.deletedBy})',
    );

    final ops = <_BatchOp>[
      _BatchOp.delete(kRecycleBinCollection, binId),
      _BatchOp.set(kAuditLogsCollection, auditId, audit.toMap()),
    ];
    await _commitOps(ops);
    return ServiceResult.ok();
  }

  /// Admin-only: delete a single old audit log entry from Firestore & local cache.
  Future<ServiceResult<void>> deleteAuditLog(String auditId) async {
    await ensureInitialized();
    await _commitOps([_BatchOp.delete(kAuditLogsCollection, auditId)]);
    return ServiceResult.ok();
  }

  /// Admin-only: clear all audit log entries from Firestore & local cache.
  Future<ServiceResult<int>> clearAllAuditLogs() async {
    await ensureInitialized();
    if (_auditLogs.isEmpty) return ServiceResult.ok(0);
    final count = _auditLogs.length;
    final ops = _auditLogs
        .map((log) => _BatchOp.delete(kAuditLogsCollection, log.id))
        .toList();
    await _commitOps(ops);
    return ServiceResult.ok(count);
  }

  // ===========================================================================
  // BULK EXCEL IMPORT (CHUNKED AT 350 OPS)
  // ===========================================================================

  Future<ServiceResult<int>> importBulkItems(
    List<BulkImportRow> rows, {
    bool replaceExistingStock = false,
  }) async {
    await ensureInitialized();
    if (rows.isEmpty) return ServiceResult.fail('No valid rows to import.');

    // Group rows by model
    final grouped = <String, List<BulkImportRow>>{};
    for (final r in rows) {
      final m = r.modelNumber.trim().toUpperCase();
      if (m.isEmpty) continue;
      grouped.putIfAbsent(m, () => []).add(r);
    }

    final ops = <_BatchOp>[];
    final today = AppDateUtils.today();
    var importedCount = 0;

    for (final entry in grouped.entries) {
      final model = entry.key;
      final modelRows = entry.value;
      final existing = _inWarehouseDocsForModel(model);
      final merged = replaceExistingStock
          ? <String, int>{}
          : _mergeWarehouseMaps(existing);

      var addedTotal = 0;
      String latestName = '';
      String latestOracle = '';
      String latestNotes = '';
      String latestDate = '';

      for (final r in modelRows) {
        final wh = r.warehouseNumber.trim().isEmpty
            ? kDefaultWarehouse
            : r.warehouseNumber.trim();
        final qty = max(1, r.quantity);
        merged[wh] = (merged[wh] ?? 0) + qty;
        addedTotal += qty;
        if (r.itemName.trim().isNotEmpty) latestName = r.itemName.trim();
        if (r.oracleCode.trim().isNotEmpty) latestOracle = r.oracleCode.trim();
        if (r.notes.trim().isNotEmpty) latestNotes = r.notes.trim();
        if (r.dateAdded != null && r.dateAdded!.trim().isNotEmpty) {
          latestDate = r.dateAdded!.trim();
        }
        importedCount++;
      }

      final total = InventoryItem.sumWarehouseMap(merged);
      final resolvedDate = latestDate.isNotEmpty ? latestDate : today;
      if (existing.isEmpty) {
        final id = _genId('item');
        final item = InventoryItem(
          id: id,
          modelNumber: model,
          itemName: latestName.isEmpty ? 'Item $model' : latestName,
          oracleCode: latestOracle,
          warehouseNumber: InventoryItem.primaryWarehouseFromMap(merged),
          warehouseQuantities: merged,
          quantity: total,
          originalQuantity: total,
          status: 'In Warehouse',
          dateAdded: resolvedDate,
          notes: latestNotes.isNotEmpty ? latestNotes : null,
        );
        ops.add(_BatchOp.set(kItemsCollection, id, item.toMap()));
      } else {
        final primary = existing.first;
        final updated = primary.copyWith(
          itemName: latestName.isNotEmpty ? latestName : primary.itemName,
          oracleCode:
              latestOracle.isNotEmpty ? latestOracle : primary.oracleCode,
          warehouseNumber: InventoryItem.primaryWarehouseFromMap(merged),
          warehouseQuantities: merged,
          quantity: total,
          originalQuantity: replaceExistingStock
              ? total
              : (primary.originalQuantity ?? primary.quantity) + addedTotal,
          dateAdded: latestDate.isNotEmpty ? latestDate : primary.dateAdded,
          notes: latestNotes.isNotEmpty ? latestNotes : primary.notes,
        );
        ops.add(_BatchOp.set(kItemsCollection, primary.id, updated.toMap()));
        for (final dup in existing.skip(1)) {
          ops.add(_BatchOp.delete(kItemsCollection, dup.id));
        }
      }
    }

    await _commitOps(ops);
    return ServiceResult.ok(importedCount);
  }

  // ===========================================================================
  // RENAME WAREHOUSE ACROSS ALL ITEMS, INVOICES & TRANSACTIONS
  // ===========================================================================

  Future<ServiceResult<int>> renameWarehouse({
    required String oldWarehouse,
    required String newWarehouse,
  }) async {
    await ensureInitialized();
    final oldWh = oldWarehouse.trim().toUpperCase();
    final newWh = newWarehouse.trim().toUpperCase();
    if (oldWh.isEmpty || newWh.isEmpty || oldWh == newWh) {
      return ServiceResult.ok(0);
    }

    final ops = <_BatchOp>[];
    var touched = 0;

    // 1. Migrate all items (In Warehouse + Sold)
    for (final item in _items) {
      var changed = false;
      var nextWh = item.warehouseNumber;
      if (nextWh.trim().toUpperCase() == oldWh) {
        nextWh = newWh;
        changed = true;
      }

      Map<String, int>? nextMap;
      if (item.isInWarehouse) {
        final curMap = Map<String, int>.from(item.effectiveWarehouseQuantities);
        final matchingKey = curMap.keys.cast<String?>().firstWhere(
              (k) => k!.trim().toUpperCase() == oldWh,
              orElse: () => null,
            );
        if (matchingKey != null) {
          final qty = curMap.remove(matchingKey) ?? 0;
          if (qty > 0) {
            curMap[newWh] = (curMap[newWh] ?? 0) + qty;
          }
          changed = true;
        }
        nextMap = curMap;
      }

      if (changed) {
        final updated = item.copyWith(
          warehouseNumber: nextWh,
          warehouseQuantities: nextMap ?? item.warehouseQuantities,
        );
        ops.add(_BatchOp.set(kItemsCollection, item.id, updated.toMap()));
        touched++;
      }
    }

    // 2. Migrate all invoices
    for (final inv in _invoices) {
      var invChanged = false;
      final nextLines = inv.items.map((line) {
        if (line.warehouseNumber.trim().toUpperCase() == oldWh) {
          invChanged = true;
          return line.copyWith(warehouseNumber: newWh);
        }
        return line;
      }).toList();
      if (invChanged) {
        final updatedInv = inv.copyWith(items: nextLines);
        ops.add(_BatchOp.set(
            kInvoicesCollection, inv.invoiceNumber, updatedInv.toMap()));
        touched++;
      }
    }

    // 3. Migrate all transactions
    for (final tx in _transactions) {
      if (tx.warehouseNumber.trim().toUpperCase() == oldWh) {
        final updatedTx = tx.copyWith(warehouseNumber: newWh);
        ops.add(_BatchOp.set(kTransactionsCollection, tx.id, updatedTx.toMap()));
        touched++;
      }
    }

    await _commitOps(ops);
    return ServiceResult.ok(touched);
  }

  // ===========================================================================
  // 6J. MODEL SUMMARY (NET SOLD CALCULATION)
  // ===========================================================================

  static ModelSummary getModelSummary({
    required String modelNumber,
    required List<InventoryItem> allItems,
    required List<StockTransaction> allTransactions,
  }) {
    final norm = modelNumber.trim().toUpperCase();
    final matchingItems = allItems
        .where((i) => i.modelNumber.trim().toUpperCase() == norm)
        .toList();
    final matchingTx = allTransactions
        .where((t) => t.modelNumber.trim().toUpperCase() == norm)
        .toList();

    final inStockByWh = <String, int>{};
    final soldByWh = <String, int>{};

    String itemName = 'Item $norm';
    String category = '';
    String oracleCode = '';
    String latestDate = '';
    String? notes;

    for (final item in matchingItems) {
      if (item.itemName.trim().isNotEmpty && item.itemName != 'Item $norm') {
        itemName = item.itemName;
      }
      if (item.category.trim().isNotEmpty) category = item.category;
      if (item.oracleCode.trim().isNotEmpty) oracleCode = item.oracleCode;
      if (item.dateAdded.compareTo(latestDate) > 0) latestDate = item.dateAdded;
      if (item.isInWarehouse && (item.notes ?? '').trim().isNotEmpty) {
        notes = item.notes;
      }

      if (item.isInWarehouse) {
        item.effectiveWarehouseQuantities.forEach((wh, q) {
          if (q > 0) inStockByWh[wh] = (inStockByWh[wh] ?? 0) + q;
        });
      } else if (item.isSold) {
        final wh = item.warehouseNumber.trim().isEmpty
            ? kDefaultWarehouse
            : item.warehouseNumber.trim();
        soldByWh[wh] = (soldByWh[wh] ?? 0) + item.quantity;
      }
    }

    var totalPurchased = 0;
    var totalReturned = 0;
    for (final tx in matchingTx) {
      if (tx.itemName.trim().isNotEmpty && itemName == 'Item $norm') {
        itemName = tx.itemName;
      }
      if (tx.isPurchase) {
        totalPurchased += tx.quantity;
      } else if (tx.isReturn) {
        totalReturned += tx.quantity;
        final wh = tx.warehouseNumber.trim().isEmpty
            ? kDefaultWarehouse
            : tx.warehouseNumber.trim();
        final curSold = soldByWh[wh] ?? 0;
        soldByWh[wh] = max(0, curSold - tx.quantity);
      }
    }

    final allWhKeys = {...inStockByWh.keys, ...soldByWh.keys};
    final breakdown = <String, WarehouseStockBreakdown>{};
    var totalInWh = 0;
    var totalNetSold = 0;

    for (final wh in allWhKeys) {
      final inQ = inStockByWh[wh] ?? 0;
      final soldQ = soldByWh[wh] ?? 0;
      totalInWh += inQ;
      totalNetSold += soldQ;
      breakdown[wh] = WarehouseStockBreakdown(
        warehouseNumber: wh,
        inStockQuantity: inQ,
        soldQuantity: soldQ,
      );
    }

    return ModelSummary(
      modelNumber: norm,
      itemName: itemName,
      category: category,
      oracleCode: oracleCode,
      totalInWarehouse: totalInWh,
      totalSold: totalNetSold,
      totalPurchased: totalPurchased,
      totalReturned: totalReturned,
      totalQuantity: totalInWh + totalNetSold,
      primaryWarehouse: InventoryItem.primaryWarehouseFromMap(inStockByWh),
      latestDateAdded:
          latestDate.isEmpty ? AppDateUtils.today() : latestDate,
      notes: notes,
      warehouseBreakdown: breakdown,
      itemRecords: matchingItems,
    );
  }

  void dispose() {
    _cacheSaveTimer?.cancel();
    _itemsSub?.cancel();
    _invoicesSub?.cancel();
    _txSub?.cancel();
    _countersSub?.cancel();
    _recycleBinSub?.cancel();
    _auditLogsSub?.cancel();
    _itemsController.close();
    _invoicesController.close();
    _transactionsController.close();
    _recycleBinController.close();
    _auditLogsController.close();
  }
}
