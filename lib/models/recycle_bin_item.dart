/// Centralized Recycle Bin entry for soft-deleted Invoices, Items, and Transactions.
class RecycleBinEntry {
  final String id;
  final String recordType; // 'invoice' | 'item' | 'transaction'
  final String recordId;
  final String recordName;
  final String subtitle;
  final String sourceModule;
  final String deletedBy;
  final String deletedAt; // ISO-8601 timestamp
  final Map<String, dynamic> payload;

  const RecycleBinEntry({
    required this.id,
    required this.recordType,
    required this.recordId,
    required this.recordName,
    this.subtitle = '',
    required this.sourceModule,
    required this.deletedBy,
    required this.deletedAt,
    required this.payload,
  });

  factory RecycleBinEntry.fromMap(Map<String, dynamic> map, {String? docId}) {
    final rawPayload = map['payload'];
    return RecycleBinEntry(
      id: (docId ?? map['id'] ?? '').toString(),
      recordType: (map['recordType'] ?? 'item').toString(),
      recordId: (map['recordId'] ?? '').toString(),
      recordName: (map['recordName'] ?? '').toString(),
      subtitle: (map['subtitle'] ?? '').toString(),
      sourceModule: (map['sourceModule'] ?? 'Warehouse').toString(),
      deletedBy: (map['deletedBy'] ?? 'Admin').toString(),
      deletedAt: (map['deletedAt'] ?? DateTime.now().toIso8601String()).toString(),
      payload: rawPayload is Map
          ? Map<String, dynamic>.from(rawPayload)
          : const <String, dynamic>{},
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'recordType': recordType,
        'recordId': recordId,
        'recordName': recordName,
        'subtitle': subtitle,
        'sourceModule': sourceModule,
        'deletedBy': deletedBy,
        'deletedAt': deletedAt,
        'payload': payload,
      };
}

/// Immutable Audit Log entry recording permanent deletions & sensitive admin actions.
class AuditLogEntry {
  final String id;
  final String action; // 'PERMANENT_DELETE' | 'RESTORE' | 'TEMPLATE_PUBLISH'
  final String recordType;
  final String recordId;
  final String recordName;
  final String sourceModule;
  final String performedBy;
  final String timestamp; // ISO-8601
  final String details;

  const AuditLogEntry({
    required this.id,
    required this.action,
    required this.recordType,
    required this.recordId,
    required this.recordName,
    required this.sourceModule,
    required this.performedBy,
    required this.timestamp,
    this.details = '',
  });

  factory AuditLogEntry.fromMap(Map<String, dynamic> map, {String? docId}) {
    return AuditLogEntry(
      id: (docId ?? map['id'] ?? '').toString(),
      action: (map['action'] ?? 'PERMANENT_DELETE').toString(),
      recordType: (map['recordType'] ?? '').toString(),
      recordId: (map['recordId'] ?? '').toString(),
      recordName: (map['recordName'] ?? '').toString(),
      sourceModule: (map['sourceModule'] ?? '').toString(),
      performedBy: (map['performedBy'] ?? 'Admin').toString(),
      timestamp: (map['timestamp'] ?? DateTime.now().toIso8601String()).toString(),
      details: (map['details'] ?? '').toString(),
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'action': action,
        'recordType': recordType,
        'recordId': recordId,
        'recordName': recordName,
        'sourceModule': sourceModule,
        'performedBy': performedBy,
        'timestamp': timestamp,
        'details': details,
      };
}
