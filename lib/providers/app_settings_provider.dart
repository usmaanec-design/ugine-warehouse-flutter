import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/constants/app_constants.dart';

class AppThemePalette {
  final String id;
  final String name;
  final Color deep; // Pure rich shade (NO blackness!)
  final Color dark; // Pure primary shade
  final Color accent; // Pure vibrant shade
  final Color glow; // Pure light highlight
  final Color soft; // Clean pastel tint
  final Color soft200; // Soft border tint
  final Color pageBg; // Crisp clean surface

  const AppThemePalette({
    required this.id,
    required this.name,
    required this.deep,
    required this.dark,
    required this.accent,
    required this.glow,
    required this.soft,
    required this.soft200,
    required this.pageBg,
  });

  /// Pure vibrant gradient with zero blackish/muddy tones.
  LinearGradient get headerGradient => LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [dark, accent],
      );

  /// Generates a pure, vibrant palette from any custom color (no blackness).
  factory AppThemePalette.fromCustomColor(Color base, {String name = 'Custom'}) {
    final hsl = HSLColor.fromColor(base);
    final sat = hsl.saturation.clamp(0.45, 0.95);
    final baseLight = hsl.lightness.clamp(0.42, 0.56);

    final deep = hsl
        .withSaturation(sat)
        .withLightness((baseLight - 0.08).clamp(0.32, 0.48))
        .toColor();
    final dark = hsl
        .withSaturation(sat)
        .withLightness((baseLight - 0.04).clamp(0.36, 0.52))
        .toColor();
    final accent = hsl.withSaturation(sat).withLightness(baseLight).toColor();
    final glow = hsl
        .withSaturation(sat)
        .withLightness((baseLight + 0.16).clamp(0.62, 0.80))
        .toColor();
    final soft = hsl
        .withSaturation((sat * 0.75).clamp(0.25, 0.9))
        .withLightness(0.96)
        .toColor();
    final soft200 = hsl
        .withSaturation((sat * 0.75).clamp(0.25, 0.9))
        .withLightness(0.86)
        .toColor();
    final pageBg = hsl
        .withSaturation((sat * 0.35).clamp(0.08, 0.35))
        .withLightness(0.985)
        .toColor();

    return AppThemePalette(
      id: 'custom',
      name: name,
      deep: deep,
      dark: dark,
      accent: accent,
      glow: glow,
      soft: soft,
      soft200: soft200,
      pageBg: pageBg,
    );
  }
}

/// Pure, vibrant preset themes (zero dark/blackish gradients).
const List<AppThemePalette> kPresetThemes = [
  AppThemePalette(
    id: 'orange',
    name: 'Pure Orange',
    deep: Color(0xFFD94E07),
    dark: Color(0xFFEA580C),
    accent: Color(0xFFF97316),
    glow: Color(0xFFFDBA74),
    soft: Color(0xFFFFF7ED),
    soft200: Color(0xFFFED7AA),
    pageBg: Color(0xFFFFFBF7),
  ),
  AppThemePalette(
    id: 'emerald',
    name: 'Pure Emerald',
    deep: Color(0xFF047857),
    dark: Color(0xFF059669),
    accent: Color(0xFF10B981),
    glow: Color(0xFF6EE7B7),
    soft: Color(0xFFECFDF5),
    soft200: Color(0xFFA7F3D0),
    pageBg: Color(0xFFF4FBF8),
  ),
  AppThemePalette(
    id: 'sapphire',
    name: 'Pure Blue',
    deep: Color(0xFF1D4ED8),
    dark: Color(0xFF2563EB),
    accent: Color(0xFF3B82F6),
    glow: Color(0xFF93C5FD),
    soft: Color(0xFFEFF6FF),
    soft200: Color(0xFFBFDBFE),
    pageBg: Color(0xFFF5F8FF),
  ),
  AppThemePalette(
    id: 'purple',
    name: 'Pure Purple',
    deep: Color(0xFF6D28D9),
    dark: Color(0xFF7C3AED),
    accent: Color(0xFF8B5CF6),
    glow: Color(0xFFC4B5FD),
    soft: Color(0xFFF5F3FF),
    soft200: Color(0xFFDDD6FE),
    pageBg: Color(0xFFFAF8FF),
  ),
  AppThemePalette(
    id: 'ruby',
    name: 'Pure Rose',
    deep: Color(0xFFBE123C),
    dark: Color(0xFFE11D48),
    accent: Color(0xFFF43F5E),
    glow: Color(0xFFFDA4AF),
    soft: Color(0xFFFFF1F2),
    soft200: Color(0xFFFECDD3),
    pageBg: Color(0xFFFFF8F9),
  ),
  AppThemePalette(
    id: 'teal',
    name: 'Pure Teal',
    deep: Color(0xFF0F766E),
    dark: Color(0xFF0D9488),
    accent: Color(0xFF14B8A6),
    glow: Color(0xFF5EEAD4),
    soft: Color(0xFFF0FDFA),
    soft200: Color(0xFF99F6E4),
    pageBg: Color(0xFFF4FCFB),
  ),
];

const List<String> kDefaultDashboardSections = [
  'metrics',
  'analytics',
  'warehouses',
  'quick_ops',
  'recent_activity',
];

const List<String> kDefaultAnalyticsCards = [
  'warehouse_pie',
  'top_models',
  'top_customer',
  'low_stock_wh',
];

class AppSettingsState {
  final String themeId;
  final int? customColorValue;
  final String companyName;
  final String accountName;
  final int lowStockThreshold;
  final List<String> warehouses;
  final Set<String> hiddenWarehouses;
  final List<String> dashboardOrder;
  final List<String> analyticsOrder;
  final Map<String, int> analyticsSpan; // 1 = 1/2 width, 2 = full width

  const AppSettingsState({
    this.themeId = 'orange',
    this.customColorValue,
    this.companyName = 'UGINE WAREHOUSE',
    this.accountName = 'Warehouse Admin',
    this.lowStockThreshold = 5,
    this.warehouses = kWarehouses,
    this.hiddenWarehouses = const {},
    this.dashboardOrder = kDefaultDashboardSections,
    this.analyticsOrder = kDefaultAnalyticsCards,
    this.analyticsSpan = const {},
  });

  List<String> get visibleWarehouses {
    final visible =
        warehouses.where((w) => !hiddenWarehouses.contains(w)).toList();
    return visible.isEmpty ? warehouses : visible;
  }

  String get defaultWarehouse =>
      visibleWarehouses.isNotEmpty ? visibleWarehouses.first : kDefaultWarehouse;

  AppThemePalette get palette {
    if (themeId == 'custom' && customColorValue != null) {
      return AppThemePalette.fromCustomColor(Color(customColorValue!));
    }
    return kPresetThemes.firstWhere(
      (t) => t.id == themeId,
      orElse: () => kPresetThemes.first,
    );
  }

  AppSettingsState copyWith({
    String? themeId,
    int? customColorValue,
    String? companyName,
    String? accountName,
    int? lowStockThreshold,
    List<String>? warehouses,
    Set<String>? hiddenWarehouses,
    List<String>? dashboardOrder,
    List<String>? analyticsOrder,
    Map<String, int>? analyticsSpan,
  }) {
    return AppSettingsState(
      themeId: themeId ?? this.themeId,
      customColorValue: customColorValue ?? this.customColorValue,
      companyName: companyName ?? this.companyName,
      accountName: accountName ?? this.accountName,
      lowStockThreshold: lowStockThreshold ?? this.lowStockThreshold,
      warehouses: warehouses ?? this.warehouses,
      hiddenWarehouses: hiddenWarehouses ?? this.hiddenWarehouses,
      dashboardOrder: dashboardOrder ?? this.dashboardOrder,
      analyticsOrder: analyticsOrder ?? this.analyticsOrder,
      analyticsSpan: analyticsSpan ?? this.analyticsSpan,
    );
  }
}

class AppSettingsNotifier extends StateNotifier<AppSettingsState> {
  static const _kThemeId = 'ugine_pref_theme_id';
  static const _kCustomColor = 'ugine_pref_custom_color';
  static const _kCompanyName = 'ugine_pref_company_name';
  static const _kAccountName = 'ugine_pref_account_name';
  static const _kLowStock = 'ugine_pref_low_stock';
  static const _kWarehouses = 'ugine_pref_warehouses_v1';
  static const _kHiddenWarehouses = 'ugine_pref_hidden_warehouses_v1';
  static const _kDashOrder = 'ugine_pref_dash_order_v1';
  static const _kAnalyticsOrder = 'ugine_pref_analytics_order_v1';
  static const _kAnalyticsSpan = 'ugine_pref_analytics_span_v1';

  StreamSubscription? _cloudSub;

  AppSettingsNotifier() : super(const AppSettingsState()) {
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
      return db.collection('settings').doc('app_config');
    } catch (_) {
      return null;
    }
  }

  void _syncToCloud() {
    final doc = _cloudDoc;
    if (doc == null) return;
    doc
        .set({
          'themeId': state.themeId,
          'customColorValue': state.customColorValue,
          'companyName': state.companyName,
          'accountName': state.accountName,
          'lowStockThreshold': state.lowStockThreshold,
          'warehouses': state.warehouses,
          'hiddenWarehouses': state.hiddenWarehouses.toList(),
          'dashboardOrder': state.dashboardOrder,
          'analyticsOrder': state.analyticsOrder,
          'analyticsSpan': state.analyticsSpan,
          'updatedAt': DateTime.now().toIso8601String(),
        }, SetOptions(merge: true))
        .catchError((_) {});
  }

  void _listenCloud() {
    final doc = _cloudDoc;
    if (doc == null) return;
    _cloudSub?.cancel();
    _cloudSub = doc.snapshots().listen((snap) {
      final data = snap.data();
      if (data == null) {
        // First time: push current local settings to Cloud Firestore
        _syncToCloud();
        return;
      }
      final whList = (data['warehouses'] is List)
          ? (data['warehouses'] as List).map((e) => e.toString()).toList()
          : state.warehouses;
      final hiddenSet = (data['hiddenWarehouses'] is List)
          ? (data['hiddenWarehouses'] as List).map((e) => e.toString()).toSet()
          : state.hiddenWarehouses;
      final dashOrder = (data['dashboardOrder'] is List &&
              (data['dashboardOrder'] as List).length ==
                  kDefaultDashboardSections.length)
          ? (data['dashboardOrder'] as List).map((e) => e.toString()).toList()
          : state.dashboardOrder;
      final analyticsOrder = (data['analyticsOrder'] is List &&
              (data['analyticsOrder'] as List).length ==
                  kDefaultAnalyticsCards.length)
          ? (data['analyticsOrder'] as List).map((e) => e.toString()).toList()
          : state.analyticsOrder;
      final spanMap = <String, int>{};
      if (data['analyticsSpan'] is Map) {
        (data['analyticsSpan'] as Map).forEach((k, v) {
          if (v is num) spanMap[k.toString()] = v.toInt();
        });
      }

      state = state.copyWith(
        themeId: (data['themeId'] ?? state.themeId).toString(),
        customColorValue: (data['customColorValue'] as num?)?.toInt() ??
            state.customColorValue,
        companyName: (data['companyName'] ?? state.companyName).toString(),
        accountName: (data['accountName'] ?? state.accountName).toString(),
        lowStockThreshold: (data['lowStockThreshold'] as num?)?.toInt() ??
            state.lowStockThreshold,
        warehouses: whList.isNotEmpty ? whList : state.warehouses,
        hiddenWarehouses: hiddenSet,
        dashboardOrder: dashOrder,
        analyticsOrder: analyticsOrder,
        analyticsSpan: spanMap.isNotEmpty ? spanMap : state.analyticsSpan,
      );
    }, onError: (_) {});
  }

  @override
  void dispose() {
    _cloudSub?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedWh = prefs.getStringList(_kWarehouses);
      final savedHidden = prefs.getStringList(_kHiddenWarehouses);
      final savedDash = prefs.getStringList(_kDashOrder);
      final savedAnalytics = prefs.getStringList(_kAnalyticsOrder);
      final savedSpans = prefs.getStringList(_kAnalyticsSpan);
      final spanMap = <String, int>{};
      if (savedSpans != null) {
        for (final entry in savedSpans) {
          final parts = entry.split(':');
          if (parts.length == 2) {
            spanMap[parts[0]] = int.tryParse(parts[1]) ?? 1;
          }
        }
      }
      state = AppSettingsState(
        themeId: prefs.getString(_kThemeId) ?? 'orange',
        customColorValue: prefs.getInt(_kCustomColor),
        companyName: prefs.getString(_kCompanyName) ?? 'UGINE WAREHOUSE',
        accountName: prefs.getString(_kAccountName) ?? 'Warehouse Admin',
        lowStockThreshold: prefs.getInt(_kLowStock) ?? 5,
        warehouses: (savedWh != null && savedWh.isNotEmpty)
            ? savedWh
            : List<String>.from(kWarehouses),
        hiddenWarehouses: savedHidden?.toSet() ?? const {},
        dashboardOrder: (savedDash != null &&
                savedDash.length == kDefaultDashboardSections.length)
            ? savedDash
            : List<String>.from(kDefaultDashboardSections),
        analyticsOrder: (savedAnalytics != null &&
                savedAnalytics.length == kDefaultAnalyticsCards.length)
            ? savedAnalytics
            : List<String>.from(kDefaultAnalyticsCards),
        analyticsSpan: spanMap,
      );
    } catch (_) {}
    _listenCloud();
  }

  Future<void> reorderDashboardSection(String draggedId, String targetId) async {
    if (draggedId == targetId) return;
    final list = List<String>.from(state.dashboardOrder);
    final oldIdx = list.indexOf(draggedId);
    final newIdx = list.indexOf(targetId);
    if (oldIdx == -1 || newIdx == -1) return;
    list.removeAt(oldIdx);
    list.insert(newIdx, draggedId);
    state = state.copyWith(dashboardOrder: list);
    _syncToCloud();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_kDashOrder, list);
  }

  Future<void> reorderAnalyticsCard(String draggedId, String targetId) async {
    if (draggedId == targetId) return;
    final list = List<String>.from(state.analyticsOrder);
    final oldIdx = list.indexOf(draggedId);
    final newIdx = list.indexOf(targetId);
    if (oldIdx == -1 || newIdx == -1) return;
    list.removeAt(oldIdx);
    list.insert(newIdx, draggedId);
    state = state.copyWith(analyticsOrder: list);
    _syncToCloud();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_kAnalyticsOrder, list);
  }

  Future<void> toggleAnalyticsCardSpan(String cardId) async {
    final next = Map<String, int>.from(state.analyticsSpan);
    final cur = next[cardId] ?? 1;
    next[cardId] = cur == 2 ? 1 : 2;
    state = state.copyWith(analyticsSpan: next);
    _syncToCloud();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(
      _kAnalyticsSpan,
      next.entries.map((e) => '${e.key}:${e.value}').toList(),
    );
  }

  Future<void> resetDashboardLayout() async {
    state = state.copyWith(
      dashboardOrder: List<String>.from(kDefaultDashboardSections),
      analyticsOrder: List<String>.from(kDefaultAnalyticsCards),
      analyticsSpan: const {},
    );
    _syncToCloud();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_kDashOrder);
    await prefs.remove(_kAnalyticsOrder);
    await prefs.remove(_kAnalyticsSpan);
  }

  Future<void> setPresetTheme(String id) async {
    state = state.copyWith(themeId: id);
    _syncToCloud();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kThemeId, id);
  }

  Future<void> setCustomColor(Color color) async {
    final val = color.toARGB32();
    state = state.copyWith(themeId: 'custom', customColorValue: val);
    _syncToCloud();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kThemeId, 'custom');
    await prefs.setInt(_kCustomColor, val);
  }

  Future<void> updateProfile({
    required String companyName,
    required String accountName,
    required int lowStockThreshold,
  }) async {
    final cleanCompany =
        companyName.trim().isEmpty ? 'UGINE WAREHOUSE' : companyName.trim();
    final cleanAccount =
        accountName.trim().isEmpty ? 'Warehouse Admin' : accountName.trim();
    final cleanThresh = lowStockThreshold.clamp(1, 500);

    state = state.copyWith(
      companyName: cleanCompany,
      accountName: cleanAccount,
      lowStockThreshold: cleanThresh,
    );
    _syncToCloud();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kCompanyName, cleanCompany);
    await prefs.setString(_kAccountName, cleanAccount);
    await prefs.setInt(_kLowStock, cleanThresh);
  }

  Future<void> toggleWarehouseVisibility(String wh) async {
    final nextHidden = Set<String>.from(state.hiddenWarehouses);
    if (nextHidden.contains(wh)) {
      nextHidden.remove(wh);
    } else {
      final remainingVisible =
          state.warehouses.where((w) => w != wh && !nextHidden.contains(w));
      if (remainingVisible.isEmpty) return;
      nextHidden.add(wh);
    }
    state = state.copyWith(hiddenWarehouses: nextHidden);
    _syncToCloud();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_kHiddenWarehouses, nextHidden.toList());
  }

  Future<String?> renameWarehouseInConfig({
    required String oldNumber,
    required String newNumber,
  }) async {
    final cleanNew = newNumber.trim().toUpperCase();
    if (cleanNew.isEmpty) return 'Warehouse number cannot be empty.';
    if (cleanNew == oldNumber) return null;
    if (state.warehouses.contains(cleanNew)) {
      return 'Warehouse #$cleanNew already exists.';
    }

    final nextList = state.warehouses
        .map((w) => w == oldNumber ? cleanNew : w)
        .toList();
    final nextHidden = state.hiddenWarehouses
        .map((w) => w == oldNumber ? cleanNew : w)
        .toSet();

    state = state.copyWith(
      warehouses: nextList,
      hiddenWarehouses: nextHidden,
    );
    _syncToCloud();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_kWarehouses, nextList);
    await prefs.setStringList(_kHiddenWarehouses, nextHidden.toList());
    return null;
  }

  Future<String?> addWarehouse(String number) async {
    final clean = number.trim().toUpperCase();
    if (clean.isEmpty) return 'Enter a warehouse number.';
    if (state.warehouses.contains(clean)) {
      return 'Warehouse #$clean already exists.';
    }
    final nextList = [...state.warehouses, clean];
    state = state.copyWith(warehouses: nextList);
    _syncToCloud();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_kWarehouses, nextList);
    return null;
  }
}

final appSettingsProvider =
    StateNotifierProvider<AppSettingsNotifier, AppSettingsState>(
  (ref) => AppSettingsNotifier(),
);
