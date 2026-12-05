import '../core/constants/app_constants.dart';
import '../core/utils/date_utils.dart';

class StockTransaction {
  final String id;
  final String transactionType; // "Purchase" | "Return"
  final String modelNumber;
  final String itemName;
  final String oracleCode;
  final String warehouseNumber;
  final int quantity;
  final String date;
  final String note;
  final String? invoiceNumber;
  final String? customerName;
  final String? vehicleType;
  final String? vehicleNumber;

  const StockTransaction({
    required this.id,
    required this.transactionType,
    required this.modelNumber,
    required this.itemName,
    this.oracleCode = '',
    required this.warehouseNumber,
    required this.quantity,
    required this.date,
    this.note = '',
    this.invoiceNumber,
    this.customerName,
    this.vehicleType,
    this.vehicleNumber,
  });

  bool get isPurchase => transactionType == 'Purchase';
  bool get isReturn => transactionType == 'Return';

  StockTransaction copyWith({
    String? id,
    String? transactionType,
    String? modelNumber,
    String? itemName,
    String? oracleCode,
    String? warehouseNumber,
    int? quantity,
    String? date,
    String? note,
    String? invoiceNumber,
    String? customerName,
    String? vehicleType,
    String? vehicleNumber,
  }) {
    return StockTransaction(
      id: id ?? this.id,
      transactionType: transactionType ?? this.transactionType,
      modelNumber: modelNumber ?? this.modelNumber,
      itemName: itemName ?? this.itemName,
      oracleCode: oracleCode ?? this.oracleCode,
      warehouseNumber: warehouseNumber ?? this.warehouseNumber,
      quantity: quantity ?? this.quantity,
      date: date ?? this.date,
      note: note ?? this.note,
      invoiceNumber: invoiceNumber ?? this.invoiceNumber,
      customerName: customerName ?? this.customerName,
      vehicleType: vehicleType ?? this.vehicleType,
      vehicleNumber: vehicleNumber ?? this.vehicleNumber,
    );
  }

  factory StockTransaction.fromMap(Map<String, dynamic> map, {String? docId}) {
    final model = (map['modelNumber'] ?? '').toString().trim().toUpperCase();
    final name = (map['itemName'] ?? '').toString().trim();
    final wh = (map['warehouseNumber'] ?? kDefaultWarehouse).toString().trim();
    return StockTransaction(
      id: (docId ?? map['id'] ?? '').toString(),
      transactionType: (map['transactionType'] ?? 'Purchase').toString(),
      modelNumber: model,
      itemName: name.isEmpty ? 'Item $model' : name,
      oracleCode: (map['oracleCode'] ?? '').toString(),
      warehouseNumber: wh.isEmpty ? kDefaultWarehouse : wh,
      quantity: map['quantity'] is num
          ? (map['quantity'] as num).toInt()
          : int.tryParse('${map['quantity']}') ?? 0,
      date: (map['date'] ?? AppDateUtils.today()).toString(),
      note: (map['note'] ?? '').toString(),
      invoiceNumber: map['invoiceNumber']?.toString(),
      customerName: map['customerName']?.toString(),
      vehicleType: map['vehicleType']?.toString(),
      vehicleNumber: map['vehicleNumber']?.toString(),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'transactionType': transactionType,
      'modelNumber': modelNumber.trim().toUpperCase(),
      'itemName': itemName.trim().isEmpty
          ? 'Item ${modelNumber.trim().toUpperCase()}'
          : itemName.trim(),
      'oracleCode': oracleCode,
      'warehouseNumber': warehouseNumber.trim().isEmpty
          ? kDefaultWarehouse
          : warehouseNumber.trim(),
      'quantity': quantity,
      'date': date,
      'note': note,
      if (invoiceNumber != null && invoiceNumber!.isNotEmpty)
        'invoiceNumber': invoiceNumber,
      if (customerName != null && customerName!.isNotEmpty)
        'customerName': customerName,
      if (vehicleType != null && vehicleType!.isNotEmpty)
        'vehicleType': vehicleType,
      if (vehicleNumber != null && vehicleNumber!.isNotEmpty)
        'vehicleNumber': vehicleNumber!.trim().toUpperCase(),
    };
  }
}
