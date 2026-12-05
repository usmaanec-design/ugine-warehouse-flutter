import 'dart:async';
import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/constants/app_constants.dart';

class InvoiceTemplatePreset {
  final String id;
  final String name;
  final String description;
  final Color primaryColor;
  final Color accentColor;

  const InvoiceTemplatePreset({
    required this.id,
    required this.name,
    required this.description,
    required this.primaryColor,
    required this.accentColor,
  });
}

const List<InvoiceTemplatePreset> kInvoiceTemplatePresets = [
  InvoiceTemplatePreset(
    id: 'corporate',
    name: 'Corporate',
    description: 'Charcoal-Navy wholesale header, crisp hairlines & gold total',
    primaryColor: Color(0xFF2C3E50),
    accentColor: Color(0xFFD97706),
  ),
  InvoiceTemplatePreset(
    id: 'modern',
    name: 'Modern',
    description: 'Vibrant rounded header banner, soft pill badges & zebra rows',
    primaryColor: Color(0xFFEA580C),
    accentColor: Color(0xFF2563EB),
  ),
  InvoiceTemplatePreset(
    id: 'minimal',
    name: 'Minimal',
    description: 'Ultra-clean Swiss monochrome typography & fine borders',
    primaryColor: Color(0xFF111827),
    accentColor: Color(0xFF4B5563),
  ),
  InvoiceTemplatePreset(
    id: 'classic',
    name: 'Classic',
    description: 'Traditional double-bordered formal ledger with navy header',
    primaryColor: Color(0xFF1E3A8A),
    accentColor: Color(0xFF0284C7),
  ),
  InvoiceTemplatePreset(
    id: 'elegant',
    name: 'Elegant',
    description: 'Royal plum header with champagne gold accents & refined layout',
    primaryColor: Color(0xFF4C1D95),
    accentColor: Color(0xFFD97706),
  ),
  InvoiceTemplatePreset(
    id: 'premium',
    name: 'Premium',
    description: 'Executive deep emerald banner, gold trim & highlighted totals',
    primaryColor: Color(0xFF064E3B),
    accentColor: Color(0xFFF59E0B),
  ),
];

class InvoiceTemplateConfig {
  final String templateId; // corporate | modern | minimal | classic | elegant | premium
  final int version;
  final int primaryColorValue;
  final int accentColorValue;
  final String paperSize; // 'A4' | 'Thermal 80mm'
  final double fontScale; // 0.9 | 1.0 | 1.12
  final bool showLogo;
  final bool showWarehouseColumn;
  final bool showReferenceBlock;
  final bool showSignatures;
  final bool showNotes;
  final bool showModifiedBadge;
  final bool preserveHistoricalTemplate;
  final String headerSubtitle;
  final String footerText;
  final String colSrLabel;
  final String colModelLabel;
  final String colDescLabel;
  final String colWhLabel;
  final String colQtyLabel;

  const InvoiceTemplateConfig({
    this.templateId = 'corporate',
    this.version = 1,
    this.primaryColorValue = 0xFF2C3E50,
    this.accentColorValue = 0xFFD97706,
    this.paperSize = 'A4',
    this.fontScale = 1.0,
    this.showLogo = true,
    this.showWarehouseColumn = true,
    this.showReferenceBlock = true,
    this.showSignatures = true,
    this.showNotes = true,
    this.showModifiedBadge = true,
    this.preserveHistoricalTemplate = true,
    this.headerSubtitle = 'Warehouse Inventory & Dispatch System',
    this.footerText =
        '1. Goods verified and dispatched from warehouse.  2. Please check quantities upon receipt.',
    this.colSrLabel = 'SR #',
    this.colModelLabel = 'MODEL #',
    this.colDescLabel = 'DESCRIPTION',
    this.colWhLabel = 'WAREHOUSE',
    this.colQtyLabel = 'QTY (PCS)',
  });

  Color get primaryColor => Color(primaryColorValue);
  Color get accentColor => Color(accentColorValue);
  bool get isThermal => paperSize == 'Thermal 80mm';

  InvoiceTemplateConfig copyWith({
    String? templateId,
    int? version,
    int? primaryColorValue,
    int? accentColorValue,
    String? paperSize,
    double? fontScale,
    bool? showLogo,
    bool? showWarehouseColumn,
    bool? showReferenceBlock,
    bool? showSignatures,
    bool? showNotes,
    bool? showModifiedBadge,
    bool? preserveHistoricalTemplate,
    String? headerSubtitle,
    String? footerText,
    String? colSrLabel,
    String? colModelLabel,
    String? colDescLabel,
    String? colWhLabel,
    String? colQtyLabel,
  }) {
    return InvoiceTemplateConfig(
      templateId: templateId ?? this.templateId,
      version: version ?? this.version,
      primaryColorValue: primaryColorValue ?? this.primaryColorValue,
      accentColorValue: accentColorValue ?? this.accentColorValue,
      paperSize: paperSize ?? this.paperSize,
      fontScale: fontScale ?? this.fontScale,
      showLogo: showLogo ?? this.showLogo,
      showWarehouseColumn: showWarehouseColumn ?? this.showWarehouseColumn,
      showReferenceBlock: showReferenceBlock ?? this.showReferenceBlock,
      showSignatures: showSignatures ?? this.showSignatures,
      showNotes: showNotes ?? this.showNotes,
      showModifiedBadge: showModifiedBadge ?? this.showModifiedBadge,
      preserveHistoricalTemplate:
          preserveHistoricalTemplate ?? this.preserveHistoricalTemplate,
      headerSubtitle: headerSubtitle ?? this.headerSubtitle,
      footerText: footerText ?? this.footerText,
      colSrLabel: colSrLabel ?? this.colSrLabel,
      colModelLabel: colModelLabel ?? this.colModelLabel,
      colDescLabel: colDescLabel ?? this.colDescLabel,
      colWhLabel: colWhLabel ?? this.colWhLabel,
      colQtyLabel: colQtyLabel ?? this.colQtyLabel,
    );
  }

  Map<String, dynamic> toMap() => {
        'templateId': templateId,
        'version': version,
        'primaryColorValue': primaryColorValue,
        'accentColorValue': accentColorValue,
        'paperSize': paperSize,
        'fontScale': fontScale,
        'showLogo': showLogo,
        'showWarehouseColumn': showWarehouseColumn,
        'showReferenceBlock': showReferenceBlock,
        'showSignatures': showSignatures,
        'showNotes': showNotes,
        'showModifiedBadge': showModifiedBadge,
        'preserveHistoricalTemplate': preserveHistoricalTemplate,
        'headerSubtitle': headerSubtitle,
        'footerText': footerText,
        'colSrLabel': colSrLabel,
        'colModelLabel': colModelLabel,
        'colDescLabel': colDescLabel,
        'colWhLabel': colWhLabel,
        'colQtyLabel': colQtyLabel,
      };

  factory InvoiceTemplateConfig.fromMap(Map<String, dynamic> map) {
    return InvoiceTemplateConfig(
      templateId: (map['templateId'] ?? 'corporate').toString(),
      version: (map['version'] as num?)?.toInt() ?? 1,
      primaryColorValue:
          (map['primaryColorValue'] as num?)?.toInt() ?? 0xFF2C3E50,
      accentColorValue:
          (map['accentColorValue'] as num?)?.toInt() ?? 0xFFD97706,
      paperSize: (map['paperSize'] ?? 'A4').toString(),
      fontScale: (map['fontScale'] as num?)?.toDouble() ?? 1.0,
      showLogo: map['showLogo'] as bool? ?? true,
      showWarehouseColumn: map['showWarehouseColumn'] as bool? ?? true,
      showReferenceBlock: map['showReferenceBlock'] as bool? ?? true,
      showSignatures: map['showSignatures'] as bool? ?? true,
      showNotes: map['showNotes'] as bool? ?? true,
      showModifiedBadge: map['showModifiedBadge'] as bool? ?? true,
      preserveHistoricalTemplate:
          map['preserveHistoricalTemplate'] as bool? ?? true,
      headerSubtitle: (map['headerSubtitle'] ??
              'Warehouse Inventory & Dispatch System')
          .toString(),
      footerText: (map['footerText'] ??
              '1. Goods verified and dispatched from warehouse.  2. Please check quantities upon receipt.')
          .toString(),
      colSrLabel: (map['colSrLabel'] ?? 'SR #').toString(),
      colModelLabel: (map['colModelLabel'] ?? 'MODEL #').toString(),
      colDescLabel: (map['colDescLabel'] ?? 'DESCRIPTION').toString(),
      colWhLabel: (map['colWhLabel'] ?? 'WAREHOUSE').toString(),
      colQtyLabel: (map['colQtyLabel'] ?? 'QTY (PCS)').toString(),
    );
  }

  /// Resolves a preset template config by ID (used when viewing historical invoices).
  static InvoiceTemplateConfig presetById(String id) {
    final preset = kInvoiceTemplatePresets.firstWhere(
      (p) => p.id == id,
      orElse: () => kInvoiceTemplatePresets.first,
    );
    return InvoiceTemplateConfig(
      templateId: preset.id,
      primaryColorValue: preset.primaryColor.toARGB32(),
      accentColorValue: preset.accentColor.toARGB32(),
    );
  }
}

class InvoiceTemplateNotifier extends StateNotifier<InvoiceTemplateConfig> {
  static const _kPrefsKey = 'ugine_invoice_template_v1';
  StreamSubscription? _cloudSub;

  InvoiceTemplateNotifier() : super(const InvoiceTemplateConfig()) {
    _load();
  }

  DocumentReference<Map<String, dynamic>>? get _cloudDoc {
    try {
      if (Firebase.apps.isEmpty) return null;
      final db =
          kFirestoreDatabaseId.isEmpty || kFirestoreDatabaseId == '(default)'
              ? FirebaseFirestore.instance
              : FirebaseFirestore.instanceFor(
                  app: Firebase.app(),
                  databaseId: kFirestoreDatabaseId,
                );
      return db.collection('settings').doc('invoice_template');
    } catch (_) {
      return null;
    }
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_kPrefsKey);
      if (raw != null) {
        final decoded = jsonDecode(raw) as Map;
        state = InvoiceTemplateConfig.fromMap(
          Map<String, dynamic>.from(decoded),
        );
      }
    } catch (_) {}
    _listenCloud();
  }

  void _listenCloud() {
    final doc = _cloudDoc;
    if (doc == null) return;
    _cloudSub?.cancel();
    _cloudSub = doc.snapshots().listen((snap) {
      final data = snap.data();
      if (data == null) {
        _saveCloud(state);
        return;
      }
      state = InvoiceTemplateConfig.fromMap(data);
    }, onError: (_) {});
  }

  void _saveCloud(InvoiceTemplateConfig cfg) {
    final doc = _cloudDoc;
    if (doc == null) return;
    doc
        .set({
          ...cfg.toMap(),
          'publishedAt': DateTime.now().toIso8601String(),
        }, SetOptions(merge: true))
        .catchError((_) {});
  }

  Future<void> publishTemplate(InvoiceTemplateConfig next) async {
    final versioned = next.copyWith(version: state.version + 1);
    state = versioned;
    _saveCloud(versioned);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kPrefsKey, jsonEncode(versioned.toMap()));
  }

  @override
  void dispose() {
    _cloudSub?.cancel();
    super.dispose();
  }
}

final invoiceTemplateProvider =
    StateNotifierProvider<InvoiceTemplateNotifier, InvoiceTemplateConfig>(
  (ref) => InvoiceTemplateNotifier(),
);
