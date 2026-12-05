import 'inventory_item.dart';

class WarehouseStockBreakdown {
  final String warehouseNumber;
  final int inStockQuantity;
  final int soldQuantity;

  const WarehouseStockBreakdown({
    required this.warehouseNumber,
    required this.inStockQuantity,
    required this.soldQuantity,
  });

  WarehouseStockBreakdown copyWith({
    int? inStockQuantity,
    int? soldQuantity,
  }) {
    return WarehouseStockBreakdown(
      warehouseNumber: warehouseNumber,
      inStockQuantity: inStockQuantity ?? this.inStockQuantity,
      soldQuantity: soldQuantity ?? this.soldQuantity,
    );
  }
}

class ModelSummary {
  final String modelNumber;
  final String itemName;
  final String category;
  final String oracleCode;
  final int totalInWarehouse;
  final int totalSold; // Net sold (gross sold - returns, clamped >= 0)
  final int totalPurchased;
  final int totalReturned;
  final int totalQuantity; // totalInWarehouse + totalSold
  final String primaryWarehouse;
  final String latestDateAdded;
  final String? notes;
  final Map<String, WarehouseStockBreakdown> warehouseBreakdown;
  final List<InventoryItem> itemRecords;

  const ModelSummary({
    required this.modelNumber,
    required this.itemName,
    required this.category,
    required this.oracleCode,
    required this.totalInWarehouse,
    required this.totalSold,
    required this.totalPurchased,
    required this.totalReturned,
    required this.totalQuantity,
    required this.primaryWarehouse,
    required this.latestDateAdded,
    this.notes,
    required this.warehouseBreakdown,
    required this.itemRecords,
  });
}
