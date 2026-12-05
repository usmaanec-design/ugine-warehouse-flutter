import 'dart:math';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/utils/date_utils.dart';
import '../models/inventory_item.dart';
import '../models/invoice.dart';
import '../models/model_summary.dart';
import '../models/recycle_bin_item.dart';
import '../models/stock_transaction.dart';
import '../services/firestore_inventory_service.dart';
import 'app_settings_provider.dart';

/// Set in main.dart via ProviderScope overrides after Firebase.initializeApp().
final firebaseReadyProvider = Provider<bool>((ref) => false);

final inventoryServiceProvider = Provider<FirestoreInventoryService>((ref) {
  final useFirebase = ref.watch(firebaseReadyProvider);
  final service = FirestoreInventoryService(useFirebase: useFirebase);
  ref.onDispose(service.dispose);
  return service;
});

final itemsStreamProvider = StreamProvider<List<InventoryItem>>((ref) {
  return ref.watch(inventoryServiceProvider).watchItems();
});

final invoicesStreamProvider = StreamProvider<List<Invoice>>((ref) {
  return ref.watch(inventoryServiceProvider).watchInvoices();
});

final transactionsStreamProvider = StreamProvider<List<StockTransaction>>((ref) {
  return ref.watch(inventoryServiceProvider).watchTransactions();
});

final recycleBinStreamProvider = StreamProvider<List<RecycleBinEntry>>((ref) {
  return ref.watch(inventoryServiceProvider).watchRecycleBin();
});

final auditLogsStreamProvider = StreamProvider<List<AuditLogEntry>>((ref) {
  return ref.watch(inventoryServiceProvider).watchAuditLogs();
});

final itemsListProvider = Provider<List<InventoryItem>>((ref) {
  return ref.watch(itemsStreamProvider).valueOrNull ??
      ref.watch(inventoryServiceProvider).currentItems;
});

final invoicesListProvider = Provider<List<Invoice>>((ref) {
  return ref.watch(invoicesStreamProvider).valueOrNull ??
      ref.watch(inventoryServiceProvider).currentInvoices;
});

final transactionsListProvider = Provider<List<StockTransaction>>((ref) {
  return ref.watch(transactionsStreamProvider).valueOrNull ??
      ref.watch(inventoryServiceProvider).currentTransactions;
});

final recycleBinListProvider = Provider<List<RecycleBinEntry>>((ref) {
  return ref.watch(recycleBinStreamProvider).valueOrNull ??
      ref.watch(inventoryServiceProvider).currentRecycleBin;
});

final auditLogsListProvider = Provider<List<AuditLogEntry>>((ref) {
  return ref.watch(auditLogsStreamProvider).valueOrNull ??
      ref.watch(inventoryServiceProvider).currentAuditLogs;
});

class DashboardMetrics {
  final int totalItems;
  final int inWarehouse;
  final int soldToday;
  final Map<String, int> warehouseTotals;

  const DashboardMetrics({
    required this.totalItems,
    required this.inWarehouse,
    required this.soldToday,
    required this.warehouseTotals,
  });
}

final dashboardMetricsProvider = Provider<DashboardMetrics>((ref) {
  final items = ref.watch(itemsListProvider);
  final transactions = ref.watch(transactionsListProvider);
  final configuredWhs = ref.watch(appSettingsProvider).warehouses;
  final today = AppDateUtils.today();

  var totalItems = 0;
  var inWarehouse = 0;
  var grossSoldToday = 0;
  final whTotals = {for (final wh in configuredWhs) wh: 0};

  for (final item in items) {
    totalItems += item.quantity;
    if (item.isInWarehouse) {
      inWarehouse += item.quantity;
      item.effectiveWarehouseQuantities.forEach((wh, qty) {
        whTotals[wh] = (whTotals[wh] ?? 0) + qty;
      });
    } else if (item.isSold && item.saleDate == today) {
      grossSoldToday += item.quantity;
    }
  }

  var returnsToday = 0;
  for (final tx in transactions) {
    if (tx.isReturn && tx.date == today) {
      returnsToday += tx.quantity;
    }
  }

  return DashboardMetrics(
    totalItems: totalItems,
    inWarehouse: inWarehouse,
    soldToday: max(0, grossSoldToday - returnsToday),
    warehouseTotals: whTotals,
  );
});

/// Unique model summaries across all active/historical models.
final modelSummariesProvider = Provider<List<ModelSummary>>((ref) {
  final items = ref.watch(itemsListProvider);
  final transactions = ref.watch(transactionsListProvider);

  final models = <String>{};
  for (final item in items) {
    if (item.modelNumber.trim().isNotEmpty) {
      models.add(item.modelNumber.trim().toUpperCase());
    }
  }
  for (final tx in transactions) {
    if (tx.modelNumber.trim().isNotEmpty) {
      models.add(tx.modelNumber.trim().toUpperCase());
    }
  }

  final list = models
      .map((m) => FirestoreInventoryService.getModelSummary(
            modelNumber: m,
            allItems: items,
            allTransactions: transactions,
          ))
      .toList();

  list.sort((a, b) => a.modelNumber.compareTo(b.modelNumber));
  return list;
});

/// Invoices sorted Newest -> Oldest by saleDate, then createdAt, then numeric invoiceNumber.
final sortedInvoicesProvider = Provider<List<Invoice>>((ref) {
  final invoices = List<Invoice>.from(ref.watch(invoicesListProvider));
  invoices.sort((a, b) {
    final dateCmp = b.saleDate.compareTo(a.saleDate);
    if (dateCmp != 0) return dateCmp;
    final createdCmp = b.createdAt.compareTo(a.createdAt);
    if (createdCmp != 0) return createdCmp;
    return b.numericSequence.compareTo(a.numericSequence);
  });
  return invoices;
});

// UI navigation state
final activeTabProvider = StateProvider<int>((ref) => 0);
final inventoryWarehouseFilterProvider = StateProvider<String?>((ref) => null);
final inventorySubTabProvider = StateProvider<int>((ref) => 0);
