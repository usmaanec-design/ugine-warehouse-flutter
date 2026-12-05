import '../core/constants/app_constants.dart';
import '../core/utils/date_utils.dart';

class InventoryItem {
  final String id;
  final String modelNumber;
  final String itemName;
  final String category;
  final String oracleCode;
  final String warehouseNumber;
  final Map<String, int>? warehouseQuantities;
  final int quantity;
  final int? originalQuantity;
  final String status; // "In Warehouse" | "Sold"
  final String dateAdded;
  final String? saleDate;
  final String? customerName;
  final String? vehicleType;
  final String? vehicleNumber;
  final String? invoiceNumber;
  final String? notes;

  const InventoryItem({
    required this.id,
    required this.modelNumber,
    required this.itemName,
    this.category = '',
    this.oracleCode = '',
    required this.warehouseNumber,
    this.warehouseQuantities,
    required this.quantity,
    this.originalQuantity,
    required this.status,
    required this.dateAdded,
    this.saleDate,
    this.customerName,
    this.vehicleType,
    this.vehicleNumber,
    this.invoiceNumber,
    this.notes,
  });

  bool get isInWarehouse => status == 'In Warehouse';
  bool get isSold => status == 'Sold';

  /// Returns normalized positive-only warehouseQuantities map for In Warehouse items.
  Map<String, int> get effectiveWarehouseQuantities {
    if (!isInWarehouse) return {};
    final cleaned = cleanWarehouseMap(warehouseQuantities);
    if (cleaned.isNotEmpty) return cleaned;
    if (quantity > 0) {
      final wh = warehouseNumber.trim().isEmpty
          ? kDefaultWarehouse
          : warehouseNumber.trim();
      return {wh: quantity};
    }
    return {};
  }

  static Map<String, int> cleanWarehouseMap(Map<String, int>? input) {
    if (input == null) return {};
    final out = <String, int>{};
    input.forEach((key, val) {
      final wh = key.trim();
      if (wh.isNotEmpty && val > 0) {
        out[wh] = val;
      }
    });
    return out;
  }

  static String primaryWarehouseFromMap(Map<String, int> map) {
    for (final wh in kWarehouses) {
      if ((map[wh] ?? 0) > 0) return wh;
    }
    for (final entry in map.entries) {
      if (entry.value > 0) return entry.key;
    }
    return kDefaultWarehouse;
  }

  static int sumWarehouseMap(Map<String, int> map) {
    var total = 0;
    for (final v in map.values) {
      if (v > 0) total += v;
    }
    return total;
  }

  InventoryItem copyWith({
    String? id,
    String? modelNumber,
    String? itemName,
    String? category,
    String? oracleCode,
    String? warehouseNumber,
    Map<String, int>? warehouseQuantities,
    int? quantity,
    int? originalQuantity,
    String? status,
    String? dateAdded,
    String? saleDate,
    String? customerName,
    String? vehicleType,
    String? vehicleNumber,
    String? invoiceNumber,
    String? notes,
  }) {
    return InventoryItem(
      id: id ?? this.id,
      modelNumber: modelNumber ?? this.modelNumber,
      itemName: itemName ?? this.itemName,
      category: category ?? this.category,
      oracleCode: oracleCode ?? this.oracleCode,
      warehouseNumber: warehouseNumber ?? this.warehouseNumber,
      warehouseQuantities: warehouseQuantities ?? this.warehouseQuantities,
      quantity: quantity ?? this.quantity,
      originalQuantity: originalQuantity ?? this.originalQuantity,
      status: status ?? this.status,
      dateAdded: dateAdded ?? this.dateAdded,
      saleDate: saleDate ?? this.saleDate,
      customerName: customerName ?? this.customerName,
      vehicleType: vehicleType ?? this.vehicleType,
      vehicleNumber: vehicleNumber ?? this.vehicleNumber,
      invoiceNumber: invoiceNumber ?? this.invoiceNumber,
      notes: notes ?? this.notes,
    );
  }

  factory InventoryItem.fromMap(Map<String, dynamic> map, {String? docId}) {
    final model = (map['modelNumber'] ?? '').toString().trim().toUpperCase();
    final rawName = (map['itemName'] ?? '').toString().trim();
    final status = (map['status'] ?? 'In Warehouse').toString();
    final rawWh = (map['warehouseNumber'] ?? kDefaultWarehouse).toString().trim();
    final wh = rawWh.isEmpty ? kDefaultWarehouse : rawWh;
    final qty = _toInt(map['quantity']);

    Map<String, int>? whMap;
    if (map['warehouseQuantities'] is Map) {
      whMap = {};
      (map['warehouseQuantities'] as Map).forEach((k, v) {
        final parsed = _toInt(v);
        if (parsed > 0 && k.toString().trim().isNotEmpty) {
          whMap![k.toString().trim()] = parsed;
        }
      });
    }

    int effectiveQty = qty;
    if (status == 'In Warehouse') {
      if (whMap != null && whMap.isNotEmpty) {
        effectiveQty = sumWarehouseMap(whMap);
      } else if (qty > 0) {
        whMap = {wh: qty};
      } else {
        whMap = {};
      }
    }

    return InventoryItem(
      id: (docId ?? map['id'] ?? '').toString(),
      modelNumber: model,
      itemName: rawName.isEmpty ? 'Item $model' : rawName,
      category: (map['category'] ?? '').toString(),
      oracleCode: (map['oracleCode'] ?? '').toString(),
      warehouseNumber: status == 'In Warehouse' && whMap != null && whMap.isNotEmpty
          ? primaryWarehouseFromMap(whMap)
          : wh,
      warehouseQuantities: whMap,
      quantity: effectiveQty,
      originalQuantity: map['originalQuantity'] != null
          ? _toInt(map['originalQuantity'])
          : null,
      status: status,
      dateAdded: (map['dateAdded'] ?? AppDateUtils.today()).toString(),
      saleDate: map['saleDate']?.toString(),
      customerName: map['customerName']?.toString(),
      vehicleType: map['vehicleType']?.toString(),
      vehicleNumber: map['vehicleNumber']?.toString(),
      invoiceNumber: map['invoiceNumber']?.toString(),
      notes: map['notes']?.toString(),
    );
  }

  Map<String, dynamic> toMap() {
    final cleanedWh = isInWarehouse ? effectiveWarehouseQuantities : null;
    final data = <String, dynamic>{
      'id': id,
      'modelNumber': modelNumber.trim().toUpperCase(),
      'itemName': itemName.trim().isEmpty
          ? 'Item ${modelNumber.trim().toUpperCase()}'
          : itemName.trim(),
      'category': category,
      'oracleCode': oracleCode,
      'warehouseNumber': isInWarehouse && cleanedWh != null && cleanedWh.isNotEmpty
          ? primaryWarehouseFromMap(cleanedWh)
          : warehouseNumber,
      'quantity': isInWarehouse && cleanedWh != null
          ? sumWarehouseMap(cleanedWh)
          : quantity,
      'status': status,
      'dateAdded': dateAdded,
    };
    if (isInWarehouse && cleanedWh != null) {
      data['warehouseQuantities'] = cleanedWh;
    }
    if (originalQuantity != null) {
      data['originalQuantity'] = originalQuantity;
    }
    if (saleDate != null && saleDate!.isNotEmpty) {
      data['saleDate'] = saleDate;
    }
    if (customerName != null && customerName!.isNotEmpty) {
      data['customerName'] = customerName;
    }
    if (vehicleType != null && vehicleType!.isNotEmpty) {
      data['vehicleType'] = vehicleType;
    }
    if (vehicleNumber != null && vehicleNumber!.isNotEmpty) {
      data['vehicleNumber'] = vehicleNumber!.trim().toUpperCase();
    }
    if (invoiceNumber != null && invoiceNumber!.isNotEmpty) {
      data['invoiceNumber'] = invoiceNumber;
    }
    if (notes != null && notes!.isNotEmpty) {
      data['notes'] = notes;
    }
    return data;
  }

  static int _toInt(dynamic value) {
    if (value == null) return 0;
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value.toString()) ?? 0;
  }
}
