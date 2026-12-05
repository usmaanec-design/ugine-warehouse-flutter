import '../core/constants/app_constants.dart';
import '../core/utils/date_utils.dart';

class InvoiceLineItem {
  final String modelNumber;
  final String itemName;
  final String warehouseNumber;
  final int quantity;

  const InvoiceLineItem({
    required this.modelNumber,
    required this.itemName,
    required this.warehouseNumber,
    required this.quantity,
  });

  InvoiceLineItem copyWith({
    String? modelNumber,
    String? itemName,
    String? warehouseNumber,
    int? quantity,
  }) {
    return InvoiceLineItem(
      modelNumber: modelNumber ?? this.modelNumber,
      itemName: itemName ?? this.itemName,
      warehouseNumber: warehouseNumber ?? this.warehouseNumber,
      quantity: quantity ?? this.quantity,
    );
  }

  factory InvoiceLineItem.fromMap(Map<String, dynamic> map) {
    final model = (map['modelNumber'] ?? '').toString().trim().toUpperCase();
    final name = (map['itemName'] ?? '').toString().trim();
    final wh = (map['warehouseNumber'] ?? kDefaultWarehouse).toString().trim();
    return InvoiceLineItem(
      modelNumber: model,
      itemName: name.isEmpty ? model : name,
      warehouseNumber: wh.isEmpty ? kDefaultWarehouse : wh,
      quantity: _toInt(map['quantity']),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'modelNumber': modelNumber.trim().toUpperCase(),
      'itemName': itemName.trim().isEmpty
          ? modelNumber.trim().toUpperCase()
          : itemName.trim(),
      'warehouseNumber': warehouseNumber.trim().isEmpty
          ? kDefaultWarehouse
          : warehouseNumber.trim(),
      'quantity': quantity,
    };
  }

  static int _toInt(dynamic v) {
    if (v == null) return 0;
    if (v is int) return v;
    if (v is num) return v.toInt();
    return int.tryParse(v.toString()) ?? 0;
  }
}

class Invoice {
  final String invoiceNumber; // Document ID: "S-1", "P-1", "R-1"
  final String invoiceType; // "Sold" | "Purchase" | "Return"
  final String customerName;
  final String? vehicleType;
  final String? vehicleNumber;
  final String saleDate; // "YYYY-MM-DD"
  final String createdAt; // ISO-8601
  final String? notes;
  final List<InvoiceLineItem> items;
  final int totalQuantity;
  // Modified invoice & template versioning metadata
  final bool isModified;
  final String? lastModifiedAt;
  final String? lastModifiedBy;
  final String? templateId;
  final int? templateVersion;

  const Invoice({
    required this.invoiceNumber,
    required this.invoiceType,
    required this.customerName,
    this.vehicleType,
    this.vehicleNumber,
    required this.saleDate,
    required this.createdAt,
    this.notes,
    required this.items,
    required this.totalQuantity,
    this.isModified = false,
    this.lastModifiedAt,
    this.lastModifiedBy,
    this.templateId,
    this.templateVersion,
  });

  /// Exact Type Inference Fallback for legacy documents.
  String get resolvedType {
    final upperNum = invoiceNumber.trim().toUpperCase();
    if (invoiceType == 'Return' || upperNum.startsWith('R')) {
      return 'Return';
    }
    if (invoiceType == 'Purchase' || upperNum.startsWith('P')) {
      return 'Purchase';
    }
    return 'Sold';
  }

  bool get isSold => resolvedType == 'Sold';
  bool get isPurchase => resolvedType == 'Purchase';
  bool get isReturn => resolvedType == 'Return';

  int get numericSequence {
    final match = RegExp(r'^[A-Za-z]-?(\d+)$').firstMatch(invoiceNumber.trim());
    if (match != null) {
      return int.tryParse(match.group(1) ?? '0') ?? 0;
    }
    return 0;
  }

  Invoice copyWith({
    String? invoiceNumber,
    String? invoiceType,
    String? customerName,
    String? vehicleType,
    String? vehicleNumber,
    String? saleDate,
    String? createdAt,
    String? notes,
    List<InvoiceLineItem>? items,
    int? totalQuantity,
    bool? isModified,
    String? lastModifiedAt,
    String? lastModifiedBy,
    String? templateId,
    int? templateVersion,
  }) {
    final nextItems = items ?? this.items;
    return Invoice(
      invoiceNumber: invoiceNumber ?? this.invoiceNumber,
      invoiceType: invoiceType ?? this.invoiceType,
      customerName: customerName ?? this.customerName,
      vehicleType: vehicleType ?? this.vehicleType,
      vehicleNumber: vehicleNumber ?? this.vehicleNumber,
      saleDate: saleDate ?? this.saleDate,
      createdAt: createdAt ?? this.createdAt,
      notes: notes ?? this.notes,
      items: nextItems,
      totalQuantity: totalQuantity ??
          nextItems.fold<int>(0, (sum, line) => sum + line.quantity),
      isModified: isModified ?? this.isModified,
      lastModifiedAt: lastModifiedAt ?? this.lastModifiedAt,
      lastModifiedBy: lastModifiedBy ?? this.lastModifiedBy,
      templateId: templateId ?? this.templateId,
      templateVersion: templateVersion ?? this.templateVersion,
    );
  }

  factory Invoice.fromMap(Map<String, dynamic> map, {String? docId}) {
    final invNo = (docId ?? map['invoiceNumber'] ?? '').toString().trim();
    final rawType = (map['invoiceType'] ?? '').toString().trim();
    final inferredType = (rawType == 'Return' || invNo.toUpperCase().startsWith('R'))
        ? 'Return'
        : (rawType == 'Purchase' || invNo.toUpperCase().startsWith('P'))
            ? 'Purchase'
            : 'Sold';

    final rawItems = (map['items'] is List) ? (map['items'] as List) : const [];
    final items = rawItems
        .whereType<Map>()
        .map((e) => InvoiceLineItem.fromMap(Map<String, dynamic>.from(e)))
        .toList();

    final computedTotal = items.fold<int>(0, (sum, i) => sum + i.quantity);
    final storedTotal = map['totalQuantity'] is num
        ? (map['totalQuantity'] as num).toInt()
        : int.tryParse('${map['totalQuantity']}') ?? computedTotal;

    return Invoice(
      invoiceNumber: invNo,
      invoiceType: inferredType,
      customerName: (map['customerName'] ?? '').toString(),
      vehicleType: map['vehicleType']?.toString(),
      vehicleNumber: map['vehicleNumber']?.toString(),
      saleDate: (map['saleDate'] ?? AppDateUtils.today()).toString(),
      createdAt: (map['createdAt'] ?? DateTime.now().toIso8601String()).toString(),
      notes: map['notes']?.toString(),
      items: items,
      totalQuantity: items.isNotEmpty ? computedTotal : storedTotal,
      isModified: map['isModified'] as bool? ?? false,
      lastModifiedAt: map['lastModifiedAt']?.toString(),
      lastModifiedBy: map['lastModifiedBy']?.toString(),
      templateId: map['templateId']?.toString(),
      templateVersion: (map['templateVersion'] as num?)?.toInt(),
    );
  }

  Map<String, dynamic> toMap() {
    final total = items.fold<int>(0, (sum, i) => sum + i.quantity);
    return {
      'invoiceNumber': invoiceNumber,
      'invoiceType': resolvedType,
      'customerName': customerName,
      if (vehicleType != null && vehicleType!.isNotEmpty)
        'vehicleType': vehicleType,
      if (vehicleNumber != null && vehicleNumber!.isNotEmpty)
        'vehicleNumber': vehicleNumber!.trim().toUpperCase(),
      'saleDate': saleDate,
      'createdAt': createdAt,
      if (notes != null && notes!.isNotEmpty) 'notes': notes,
      'items': items.map((e) => e.toMap()).toList(),
      'totalQuantity': total,
      'isModified': isModified,
      if (lastModifiedAt != null) 'lastModifiedAt': lastModifiedAt,
      if (lastModifiedBy != null) 'lastModifiedBy': lastModifiedBy,
      if (templateId != null) 'templateId': templateId,
      if (templateVersion != null) 'templateVersion': templateVersion,
    };
  }
}
