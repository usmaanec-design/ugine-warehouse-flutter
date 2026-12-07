import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/constants/app_colors.dart';
import '../core/constants/app_constants.dart';
import '../models/invoice_template_config.dart';
import '../providers/app_settings_provider.dart';
import '../providers/auth_pin_provider.dart';
import '../providers/inventory_provider.dart';
import 'invoice_templates_screen.dart';
import 'recycle_bin_screen.dart';
import '../services/excel_service.dart';
import '../widgets/modals/add_edit_item_modal.dart';
import '../widgets/modals/bulk_pdf_export_modal.dart';
import '../widgets/modals/excel_import_modal.dart';
import '../widgets/modals/global_search_modal.dart';
import '../widgets/modals/print_report_modal.dart';
import '../widgets/modals/purchase_return_modal.dart';
import '../widgets/modals/sell_multiple_modal.dart';

const List<Color> _kCustomSwatches = [
  Color(0xFFFF5722), // Deep Orange
  Color(0xFFFF6F00), // Amber Orange
  Color(0xFFE65100), // Burnt Orange
  Color(0xFFD97706), // Warm Gold
  Color(0xFF0D9488), // Teal
  Color(0xFF0284C7), // Sky Blue
  Color(0xFF4F46E5), // Indigo
  Color(0xFF9333EA), // Vivid Purple
  Color(0xFFDB2777), // Magenta Pink
  Color(0xFFDC2626), // Ruby Red
  Color(0xFF15803D), // Forest Green
  Color(0xFF334155), // Steel Slate
];

class SettingsScreen extends ConsumerStatefulWidget {
  final String? section;

  const SettingsScreen({super.key, this.section});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  final _companyCtrl = TextEditingController();
  final _accountCtrl = TextEditingController();
  final _lowStockCtrl = TextEditingController();
  final _hexCtrl = TextEditingController(text: '#EA580C');

  final _curPinCtrl = TextEditingController();
  final _newPinCtrl = TextEditingController();
  final _confirmPinCtrl = TextEditingController();
  final _addWhCtrl = TextEditingController();
  final _newUserNameCtrl = TextEditingController();
  final _newUserPinCtrl = TextEditingController();
  String _newUserRole = 'viewer';

  bool _showPin = false;
  bool _profileInitialized = false;
  String? _pinError;
  String? _pinSuccess;

  @override
  void dispose() {
    _companyCtrl.dispose();
    _accountCtrl.dispose();
    _lowStockCtrl.dispose();
    _hexCtrl.dispose();
    _curPinCtrl.dispose();
    _newPinCtrl.dispose();
    _confirmPinCtrl.dispose();
    _addWhCtrl.dispose();
    _newUserNameCtrl.dispose();
    _newUserPinCtrl.dispose();
    super.dispose();
  }

  Future<void> _createUser() async {
    final err = await ref.read(pinAuthProvider.notifier).addUser(
          name: _newUserNameCtrl.text,
          pin: _newUserPinCtrl.text,
          role: _newUserRole,
        );
    if (!mounted) return;
    if (err != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err)));
      return;
    }
    _newUserNameCtrl.clear();
    _newUserPinCtrl.clear();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('User account created!')),
    );
  }

  Future<void> _showRenameWarehouseDialog(String oldWh) async {
    final ctrl = TextEditingController(text: oldWh);
    String? err;
    var saving = false;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text(
            'Edit Warehouse #$oldWh',
            style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w800),
          ),
          content: SizedBox(
            width: 380,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'All items, stock balances, invoices, and transactions currently in WH #$oldWh will be automatically reassigned to the new warehouse number.',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12.5,
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 12),
                if (err != null) ...[
                  Text(
                    err!,
                    style: GoogleFonts.plusJakartaSans(
                      color: AppColors.dangerRose,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
                TextField(
                  controller: ctrl,
                  textCapitalization: TextCapitalization.characters,
                  style: GoogleFonts.jetBrainsMono(fontWeight: FontWeight.w800),
                  decoration: const InputDecoration(
                    labelText: 'New Warehouse Number',
                    prefixText: 'WH #',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: saving ? null : () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: saving
                  ? null
                  : () async {
                      final newWh = ctrl.text.trim().toUpperCase();
                      if (newWh.isEmpty) {
                        setLocal(() => err = 'Enter a valid warehouse number.');
                        return;
                      }
                      if (newWh == oldWh) {
                        Navigator.of(ctx).pop();
                        return;
                      }
                      setLocal(() {
                        saving = true;
                        err = null;
                      });
                      final cfgErr = await ref
                          .read(appSettingsProvider.notifier)
                          .renameWarehouseInConfig(
                            oldNumber: oldWh,
                            newNumber: newWh,
                          );
                      if (cfgErr != null) {
                        setLocal(() {
                          saving = false;
                          err = cfgErr;
                        });
                        return;
                      }
                      final res = await ref
                          .read(inventoryServiceProvider)
                          .renameWarehouse(
                            oldWarehouse: oldWh,
                            newWarehouse: newWh,
                          );
                      if (!ctx.mounted) return;
                      Navigator.of(ctx).pop();
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              'WH #$oldWh renamed to WH #$newWh (${res.data ?? 0} record(s) reassigned)!',
                            ),
                          ),
                        );
                      }
                    },
              child: Text(saving ? 'Reassigning...' : 'Save & Reassign All'),
            ),
          ],
        ),
      ),
    );
    ctrl.dispose();
  }

  Future<void> _addNewWarehouse() async {
    final err = await ref
        .read(appSettingsProvider.notifier)
        .addWarehouse(_addWhCtrl.text);
    if (!mounted) return;
    if (err != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err)));
      return;
    }
    _addWhCtrl.clear();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('New warehouse added!')),
    );
  }

  void _applyHexColor() {
    final raw = _hexCtrl.text.trim().replaceAll('#', '');
    if (raw.length != 6) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter a valid 6-digit hex color like #EA580C')),
      );
      return;
    }
    final parsed = int.tryParse('FF$raw', radix: 16);
    if (parsed == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Invalid hex color code.')),
      );
      return;
    }
    ref.read(appSettingsProvider.notifier).setCustomColor(Color(parsed));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Custom theme color #$raw applied!')),
    );
  }

  Future<void> _saveProfile() async {
    final threshold = int.tryParse(_lowStockCtrl.text.trim()) ?? 5;
    await ref.read(appSettingsProvider.notifier).updateProfile(
          companyName: _companyCtrl.text,
          accountName: _accountCtrl.text,
          lowStockThreshold: threshold,
        );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Account & warehouse profile saved!')),
    );
  }

  Future<void> _changePin() async {
    setState(() {
      _pinError = null;
      _pinSuccess = null;
    });
    final err = await ref.read(pinAuthProvider.notifier).changePin(
          currentPin: _curPinCtrl.text.trim(),
          newPin: _newPinCtrl.text.trim(),
          confirmPin: _confirmPinCtrl.text.trim(),
        );
    if (!mounted) return;
    if (err != null) {
      setState(() => _pinError = err);
      return;
    }
    setState(() {
      _pinSuccess = 'Security PIN updated successfully!';
      _curPinCtrl.clear();
      _newPinCtrl.clear();
      _confirmPinCtrl.clear();
    });
  }

  Future<void> _resetLocalCache() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          'Clear Local Cache?',
          style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w800),
        ),
        content: Text(
          'This clears locally cached items, invoices, and transactions stored in this browser. Cloud Firestore data (if connected) is NOT affected.',
          style: GoogleFonts.plusJakartaSans(),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: FilledButton.styleFrom(backgroundColor: AppColors.dangerRose),
            child: const Text('Clear Cache'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(kCacheItemsKey);
    await prefs.remove(kCacheInvoicesKey);
    await prefs.remove(kCacheTransactionsKey);
    await prefs.remove(kCacheCountersKey);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Local browser cache cleared. Refresh page to reload.'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(appSettingsProvider);
    final palette = settings.palette;
    final invoices = ref.watch(invoicesListProvider);
    final summaries = ref.watch(modelSummariesProvider);

    if (!_profileInitialized) {
      _profileInitialized = true;
      _companyCtrl.text = settings.companyName;
      _accountCtrl.text = settings.accountName;
      _lowStockCtrl.text = '${settings.lowStockThreshold}';
    }

    final screenW = MediaQuery.sizeOf(context).width;
    final isDesktop = screenW >= 900;
    final sec = widget.section;

    // Main Settings Menu: Clean clickable rows that open each section on the next page
    if (sec == null) {
      final tpl = ref.watch(invoiceTemplateProvider);
      final binCount = ref.watch(recycleBinListProvider).length;
      final extraUsersCount = ref.watch(pinAuthProvider).extraUsers.length;
      void openSection(String key) {
        Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => SettingsScreen(section: key)),
        );
      }

      return SingleChildScrollView(
        padding: EdgeInsets.symmetric(
          horizontal: isDesktop ? 28 : 16,
          vertical: 20,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Header Banner
            Container(
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(
                gradient: palette.headerGradient,
                borderRadius: BorderRadius.circular(22),
                boxShadow: AppColors.softCardShadow,
              ),
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 16,
                runSpacing: 12,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: const Icon(
                          LucideIcons.settings,
                          color: Colors.white,
                          size: 24,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'System Settings',
                            style: GoogleFonts.plusJakartaSans(
                              color: Colors.white,
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Text(
                            '${settings.companyName} • Tap any row to open its settings',
                            style: GoogleFonts.plusJakartaSans(
                              color: palette.soft200,
                              fontSize: 12.5,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  FilledButton.icon(
                    onPressed: () => ref.read(pinAuthProvider.notifier).lock(),
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: palette.deep,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 13,
                      ),
                    ),
                    icon: const Icon(LucideIcons.lock, size: 17),
                    label: Text(
                      'Lock App Now',
                      style: GoogleFonts.plusJakartaSans(
                          fontWeight: FontWeight.w800),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),

            // Clean Clickable Settings Menu Rows
            _adminModuleTile(
              icon: LucideIcons.layoutTemplate,
              color: const Color(0xFF4F46E5),
              title: 'Invoice Templates & Visual Editor',
              subtitle:
                  'Active: ${tpl.templateId.toUpperCase()} (${tpl.paperSize}) • 6 Designs, Arabic RTL & Global Sync',
              badge: 'v${tpl.version}',
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => const InvoiceTemplatesScreen(),
                ),
              ),
            ),
            const SizedBox(height: 10),
            _adminModuleTile(
              icon: LucideIcons.trash2,
              color: const Color(0xFFDC2626),
              title: 'Recycle Bin & Audit Logs',
              subtitle:
                  'Restore deleted invoices/items, purge records & manage audit logs',
              badge: '$binCount in bin',
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => const RecycleBinScreen(),
                ),
              ),
            ),
            const SizedBox(height: 10),
            _adminModuleTile(
              icon: LucideIcons.palette,
              color: palette.accent,
              title: 'Theme Color Studio',
              subtitle: 'Change live app theme color presets, swatches & custom hex',
              badge: 'Theme',
              onTap: () => openSection('theme'),
            ),
            const SizedBox(height: 10),
            _adminModuleTile(
              icon: LucideIcons.warehouse,
              color: const Color(0xFF0284C7),
              title: 'Warehouse Numbers & Visibility',
              subtitle:
                  'Add, rename/reassign all items & hide or show warehouses',
              badge: '${settings.warehouses.length} WH',
              onTap: () => openSection('warehouses'),
            ),
            const SizedBox(height: 10),
            _adminModuleTile(
              icon: LucideIcons.userCog,
              color: const Color(0xFF0D9488),
              title: 'Account Profile & Security PIN',
              subtitle:
                  '${settings.companyName} • Low stock alert (${settings.lowStockThreshold}) & Change Admin PIN',
              badge: 'PIN',
              onTap: () => openSection('profile_pin'),
            ),
            const SizedBox(height: 10),
            _adminModuleTile(
              icon: LucideIcons.users,
              color: const Color(0xFF9333EA),
              title: 'Users & View-Only Guest Access',
              subtitle: 'Create or remove Admin & View-Only staff PIN accounts',
              badge: '$extraUsersCount user${extraUsersCount == 1 ? '' : 's'}',
              onTap: () => openSection('users'),
            ),
            const SizedBox(height: 10),
            _adminModuleTile(
              icon: LucideIcons.databaseBackup,
              color: const Color(0xFFD97706),
              title: 'Quick Actions & Data Export Center',
              subtitle:
                  'Export Excel/PDF reports, download 6-col template & clear cache',
              badge: '${invoices.length} inv',
              onTap: () => openSection('shortcuts_backup'),
            ),
            const SizedBox(height: 84),
          ],
        ),
      );
    }

    String sectionTitle(String s) {
      switch (s) {
        case 'theme':
          return 'Theme Color Studio';
        case 'warehouses':
          return 'Warehouse Numbers & Visibility';
        case 'profile_pin':
          return 'Account Profile & Security PIN';
        case 'users':
          return 'Users & View-Only Guest Access';
        case 'shortcuts_backup':
          return 'Quick Actions & Data Export Center';
        default:
          return 'Settings';
      }
    }

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        elevation: 0,
        title: Text(
          sectionTitle(sec),
          style: GoogleFonts.plusJakartaSans(
            fontSize: 17,
            fontWeight: FontWeight.w800,
            color: AppColors.textPrimary,
          ),
        ),
      ),
      body: SingleChildScrollView(
        padding: EdgeInsets.symmetric(
          horizontal: isDesktop ? 28 : 16,
          vertical: 20,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // 1. LIVE THEME COLOR STUDIO (Presets + Custom Swatches + Hex Input)
            if (sec == 'theme')
            _SettingsSectionCard(
            title: 'Theme Color Studio (Live App & Invoice Theme)',
            icon: LucideIcons.palette,
            accentColor: palette.accent,
            softBg: palette.soft,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Choose an Executive Preset',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: kPresetThemes.map((preset) {
                    final active = settings.themeId == preset.id;
                    return InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () => ref
                          .read(appSettingsProvider.notifier)
                          .setPresetTheme(preset.id),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          gradient: active ? preset.headerGradient : null,
                          color: active ? null : AppColors.pageBackground,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: active ? preset.accent : AppColors.border,
                            width: active ? 2 : 1,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 18,
                              height: 18,
                              decoration: BoxDecoration(
                                color: preset.accent,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: Colors.white,
                                  width: 2,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              preset.name,
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: active
                                    ? Colors.white
                                    : AppColors.textPrimary,
                              ),
                            ),
                            if (active) ...[
                              const SizedBox(width: 6),
                              const Icon(
                                LucideIcons.check,
                                color: Colors.white,
                                size: 15,
                              ),
                            ],
                          ],
                        ),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 18),
                Text(
                  'Or Pick Any Custom Color / Hex Code',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    for (final c in _kCustomSwatches)
                      InkWell(
                        borderRadius: BorderRadius.circular(20),
                        onTap: () {
                          final hex = c
                              .toARGB32()
                              .toRadixString(16)
                              .substring(2)
                              .toUpperCase();
                          _hexCtrl.text = '#$hex';
                          ref
                              .read(appSettingsProvider.notifier)
                              .setCustomColor(c);
                        },
                        child: Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            color: c,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: (settings.themeId == 'custom' &&
                                      settings.customColorValue ==
                                          c.toARGB32())
                                  ? AppColors.textPrimary
                                  : Colors.white,
                              width: 2.5,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: c.withValues(alpha: 0.35),
                                blurRadius: 8,
                              ),
                            ],
                          ),
                        ),
                      ),
                    const SizedBox(width: 6),
                    SizedBox(
                      width: 130,
                      child: TextField(
                        controller: _hexCtrl,
                        style: GoogleFonts.jetBrainsMono(
                            fontWeight: FontWeight.w700, fontSize: 13),
                        decoration: const InputDecoration(
                          labelText: 'Hex Color',
                          hintText: '#EA580C',
                        ),
                      ),
                    ),
                    FilledButton(
                      onPressed: _applyHexColor,
                      style: FilledButton.styleFrom(
                        backgroundColor: palette.accent,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 14,
                        ),
                      ),
                      child: const Text('Apply'),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // 1B. WAREHOUSE NUMBERS MANAGER (Edit, Hide/Show, Add)
          if (sec == 'warehouses')
          _SettingsSectionCard(
            title: 'Warehouse Numbers (Edit, Reassign All Items & Hide/Show)',
            icon: LucideIcons.warehouse,
            accentColor: palette.accent,
            softBg: palette.soft,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Edit any warehouse number to automatically reassign all existing items, invoices, and transactions. Use the Hide/Show switch to control visibility across Dashboard, Charts, and Forms.',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: settings.warehouses.map((wh) {
                    final isHidden = settings.hiddenWarehouses.contains(wh);
                    final units =
                        ref.watch(dashboardMetricsProvider).warehouseTotals[wh] ??
                            0;
                    return Container(
                      width: 240,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: isHidden ? AppColors.slate100 : palette.soft,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: isHidden ? AppColors.border : palette.soft200,
                        ),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'WH #$wh',
                                  style: GoogleFonts.jetBrainsMono(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 14,
                                    color: isHidden
                                        ? AppColors.textSecondary
                                        : palette.dark,
                                    decoration: isHidden
                                        ? TextDecoration.lineThrough
                                        : null,
                                  ),
                                ),
                                Text(
                                  isHidden
                                      ? 'Hidden • $units units'
                                      : 'Visible • $units units',
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 11,
                                    color: AppColors.textSecondary,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: 'Edit WH #$wh & Reassign All Items',
                            visualDensity: VisualDensity.compact,
                            onPressed: () => _showRenameWarehouseDialog(wh),
                            icon: Icon(
                              LucideIcons.pencil,
                              size: 16,
                              color: palette.accent,
                            ),
                          ),
                          IconButton(
                            tooltip: isHidden ? 'Show WH #$wh' : 'Hide WH #$wh',
                            visualDensity: VisualDensity.compact,
                            onPressed: () => ref
                                .read(appSettingsProvider.notifier)
                                .toggleWarehouseVisibility(wh),
                            icon: Icon(
                              isHidden ? LucideIcons.eyeOff : LucideIcons.eye,
                              size: 16,
                              color: isHidden
                                  ? AppColors.slate400
                                  : palette.dark,
                            ),
                          ),
                        ],
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    SizedBox(
                      width: 190,
                      child: TextField(
                        controller: _addWhCtrl,
                        textCapitalization: TextCapitalization.characters,
                        style: GoogleFonts.jetBrainsMono(
                            fontWeight: FontWeight.w700, fontSize: 13),
                        decoration: const InputDecoration(
                          labelText: 'Add New WH #',
                          hintText: 'e.g. 30',
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    FilledButton.icon(
                      onPressed: _addNewWarehouse,
                      style: FilledButton.styleFrom(
                        backgroundColor: palette.accent,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 14,
                        ),
                      ),
                      icon: const Icon(LucideIcons.plus, size: 16),
                      label: const Text('Add Warehouse'),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // 2. ACCOUNT PROFILE & CHANGE PIN PASSWORD (2-Column Desktop)
          if (sec == 'profile_pin')
          LayoutBuilder(
            builder: (context, constraints) {
              final profileCard = _SettingsSectionCard(
                title: 'Account & Company Profile',
                icon: LucideIcons.userCog,
                accentColor: palette.accent,
                softBg: palette.soft,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextField(
                      controller: _companyCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Company / Warehouse Name (Shown on Invoices)',
                        prefixIcon: Icon(LucideIcons.building2, size: 17),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _accountCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Account / Manager Name',
                        prefixIcon: Icon(LucideIcons.user, size: 17),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _lowStockCtrl,
                      keyboardType: TextInputType.number,
                      style: GoogleFonts.jetBrainsMono(
                          fontWeight: FontWeight.w700),
                      decoration: const InputDecoration(
                        labelText: 'Low-Stock Alert Threshold (Units)',
                        helperText:
                            'Models at or below this quantity show an alert on Dashboard',
                        prefixIcon: Icon(LucideIcons.triangleAlert, size: 17),
                      ),
                    ),
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      onPressed: _saveProfile,
                      style: FilledButton.styleFrom(
                        backgroundColor: palette.accent,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                      icon: const Icon(LucideIcons.save, size: 17),
                      label: Text(
                        'Save Account Profile',
                        style: GoogleFonts.plusJakartaSans(
                            fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ),
              );

              final pinCard = _SettingsSectionCard(
                title: 'Change Security PIN (Account Password)',
                icon: LucideIcons.keyRound,
                accentColor: palette.accent,
                softBg: palette.soft,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Active 4-Digit PIN:',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textSecondary,
                          ),
                        ),
                        Row(
                          children: [
                            Text(
                              _showPin ? 'SHA-256 Protected' : '●●●●',
                              style: GoogleFonts.jetBrainsMono(
                                fontWeight: FontWeight.w800,
                                fontSize: 13,
                              ),
                            ),
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              onPressed: () =>
                                  setState(() => _showPin = !_showPin),
                              icon: Icon(
                                _showPin
                                    ? LucideIcons.eyeOff
                                    : LucideIcons.eye,
                                size: 16,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                    if (_pinError != null) ...[
                      Container(
                        padding: const EdgeInsets.all(10),
                        margin: const EdgeInsets.only(bottom: 10),
                        decoration: BoxDecoration(
                          color: AppColors.roseSoft,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: AppColors.roseBorder),
                        ),
                        child: Text(
                          _pinError!,
                          style: GoogleFonts.plusJakartaSans(
                            color: AppColors.dangerRose,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                    if (_pinSuccess != null) ...[
                      Container(
                        padding: const EdgeInsets.all(10),
                        margin: const EdgeInsets.only(bottom: 10),
                        decoration: BoxDecoration(
                          color: const Color(0xFFECFDF5),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: const Color(0xFFA7F3D0)),
                        ),
                        child: Text(
                          _pinSuccess!,
                          style: GoogleFonts.plusJakartaSans(
                            color: const Color(0xFF047857),
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                    TextField(
                      controller: _curPinCtrl,
                      obscureText: true,
                      maxLength: 4,
                      keyboardType: TextInputType.number,
                      style: GoogleFonts.jetBrainsMono(
                          fontWeight: FontWeight.w700),
                      decoration: const InputDecoration(
                        labelText: 'Current 4-Digit PIN',
                        counterText: '',
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _newPinCtrl,
                            obscureText: true,
                            maxLength: 4,
                            keyboardType: TextInputType.number,
                            style: GoogleFonts.jetBrainsMono(
                                fontWeight: FontWeight.w700),
                            decoration: const InputDecoration(
                              labelText: 'New 4-Digit PIN',
                              counterText: '',
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextField(
                            controller: _confirmPinCtrl,
                            obscureText: true,
                            maxLength: 4,
                            keyboardType: TextInputType.number,
                            style: GoogleFonts.jetBrainsMono(
                                fontWeight: FontWeight.w700),
                            decoration: const InputDecoration(
                              labelText: 'Confirm New PIN',
                              counterText: '',
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    FilledButton.icon(
                      onPressed: _changePin,
                      style: FilledButton.styleFrom(
                        backgroundColor: palette.dark,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                      icon: const Icon(LucideIcons.shieldCheck, size: 17),
                      label: Text(
                        'Update Security PIN',
                        style: GoogleFonts.plusJakartaSans(
                            fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ),
              );

              if (constraints.maxWidth >= 860) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: profileCard),
                    const SizedBox(width: 16),
                    Expanded(child: pinCard),
                  ],
                );
              }
              return Column(
                children: [
                  profileCard,
                  const SizedBox(height: 16),
                  pinCard,
                ],
              );
            },
          ),

          // 2B. USERS & VIEW-ONLY GUEST ACCESS MANAGER
          if (sec == 'users')
          _SettingsSectionCard(
            title: 'Users & View-Only Guest Access (Create / Delete Users)',
            icon: LucideIcons.users,
            accentColor: palette.accent,
            softBg: palette.soft,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Create View-Only / Guest users who can view Dashboard, Inventory, and all Reports/Invoices without making any changes (no Add, Edit, Delete, Sell, Purchase, or Settings access).',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    SizedBox(
                      width: 210,
                      child: TextField(
                        controller: _newUserNameCtrl,
                        decoration: const InputDecoration(
                          labelText: 'User / Guest Name',
                          hintText: 'e.g. Guest Auditor',
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 130,
                      child: TextField(
                        controller: _newUserPinCtrl,
                        maxLength: 4,
                        keyboardType: TextInputType.number,
                        style: GoogleFonts.jetBrainsMono(
                            fontWeight: FontWeight.w700),
                        decoration: const InputDecoration(
                          labelText: '4-Digit PIN',
                          hintText: '1111',
                          counterText: '',
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 180,
                      child: DropdownButtonFormField<String>(
                        value: _newUserRole,
                        decoration: const InputDecoration(labelText: 'Role'),
                        items: const [
                          DropdownMenuItem(
                            value: 'viewer',
                            child: Text('View-Only / Guest'),
                          ),
                          DropdownMenuItem(
                            value: 'admin',
                            child: Text('Full Admin'),
                          ),
                        ],
                        onChanged: (v) {
                          if (v != null) setState(() => _newUserRole = v);
                        },
                      ),
                    ),
                    FilledButton.icon(
                      onPressed: _createUser,
                      style: FilledButton.styleFrom(
                        backgroundColor: palette.accent,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 14,
                        ),
                      ),
                      icon: const Icon(LucideIcons.userPlus, size: 16),
                      label: const Text('Create User'),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Builder(
                  builder: (context) {
                    final users = ref.watch(pinAuthProvider).extraUsers;
                    if (users.isEmpty) {
                      return Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppColors.pageBackground,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: Text(
                          'No guest / extra users created yet. Only the main Admin PIN is active.',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 12.5,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      );
                    }
                    return Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: users.map((u) {
                        return Container(
                          width: 270,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.pageBackground,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: AppColors.border),
                          ),
                          child: Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  color: u.isViewer
                                      ? AppColors.blueSoft
                                      : palette.soft,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Icon(
                                  u.isViewer
                                      ? LucideIcons.eye
                                      : LucideIcons.shieldCheck,
                                  size: 16,
                                  color: u.isViewer
                                      ? AppColors.infoBlue
                                      : palette.accent,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      u.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: GoogleFonts.plusJakartaSans(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 13.5,
                                        color: AppColors.textPrimary,
                                      ),
                                    ),
                                    Text(
                                      '${u.isViewer ? 'View-Only Guest' : 'Full Admin'} • PIN: ${u.pin}',
                                      style: GoogleFonts.jetBrainsMono(
                                        fontSize: 11,
                                        color: AppColors.textSecondary,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                tooltip: 'Delete User',
                                visualDensity: VisualDensity.compact,
                                onPressed: () => ref
                                    .read(pinAuthProvider.notifier)
                                    .deleteUser(u.id),
                                icon: const Icon(
                                  LucideIcons.trash2,
                                  size: 16,
                                  color: AppColors.dangerRose,
                                ),
                              ),
                            ],
                          ),
                        );
                      }).toList(),
                    );
                  },
                ),
              ],
            ),
          ),

          // 3. QUICK ACTION SHORTCUTS & 4. DATA EXPORT CENTER
          if (sec == 'shortcuts_backup') ...[
          _SettingsSectionCard(
            title: 'Quick Action Shortcuts',
            icon: LucideIcons.zap,
            accentColor: palette.accent,
            softBg: palette.soft,
            child: Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                _ActionPillButton(
                  icon: LucideIcons.packagePlus,
                  label: 'Add Item',
                  color: palette.accent,
                  onTap: () => AddEditItemModal.show(context),
                ),
                _ActionPillButton(
                  icon: LucideIcons.truck,
                  label: 'Sell / Dispatch',
                  color: AppColors.dangerRose,
                  onTap: () => SellMultipleModal.show(context),
                ),
                _ActionPillButton(
                  icon: LucideIcons.shoppingCart,
                  label: 'Purchase Stock',
                  color: AppColors.warningAmber,
                  onTap: () => PurchaseReturnModal.show(context),
                ),
                _ActionPillButton(
                  icon: LucideIcons.upload,
                  label: 'Excel Import',
                  color: AppColors.blue600,
                  onTap: () => ExcelImportModal.show(context),
                ),
                _ActionPillButton(
                  icon: LucideIcons.search,
                  label: 'Global Search (⌘K)',
                  color: palette.dark,
                  onTap: () => GlobalSearchModal.show(context),
                ),
                _ActionPillButton(
                  icon: LucideIcons.printer,
                  label: 'Print Report',
                  color: AppColors.textPrimary,
                  onTap: () => PrintReportModal.show(context),
                ),
              ],
            ),
          ),

          const SizedBox(height: 18),

          // 4. DATA EXPORT & BACKUP CENTER
          _SettingsSectionCard(
            title: 'Data Export & Backup Center',
            icon: LucideIcons.databaseBackup,
            accentColor: palette.accent,
            softBg: palette.soft,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _SettingsTile(
                  icon: LucideIcons.fileSpreadsheet,
                  accentColor: palette.accent,
                  softBg: palette.soft,
                  title: 'Export Full Inventory (.xlsx)',
                  subtitle:
                      'Download all ${summaries.length} models with warehouse columns',
                  actionLabel: 'Export',
                  onTap: () => ExcelService.exportInventoryExcel(
                    summaries: summaries,
                  ),
                ),
                const Divider(height: 20, color: AppColors.border),
                _SettingsTile(
                  icon: LucideIcons.fileDown,
                  accentColor: palette.accent,
                  softBg: palette.soft,
                  title: 'Bulk Export Invoices to PDF',
                  subtitle:
                      'Merge ${invoices.length} invoices into a single A4 PDF file',
                  actionLabel: 'Open',
                  onTap: () => BulkPdfExportModal.show(context),
                ),
                const Divider(height: 20, color: AppColors.border),
                _SettingsTile(
                  icon: LucideIcons.download,
                  accentColor: palette.accent,
                  softBg: palette.soft,
                  title: 'Download Excel Stock Template',
                  subtitle: 'Sample .xlsx template for fast bulk stock upload',
                  actionLabel: 'Template',
                  onTap: ExcelService.downloadTemplate,
                ),
                const Divider(height: 20, color: AppColors.border),
                _SettingsTile(
                  icon: LucideIcons.trash2,
                  accentColor: palette.accent,
                  softBg: palette.soft,
                  title: 'Clear Local Browser Cache',
                  subtitle: 'Reset local browser storage cache safely',
                  actionLabel: 'Clear',
                  isDanger: true,
                  onTap: _resetLocalCache,
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          ],
          ],
        ),
      ),
    );
  }
}

class _SettingsSectionCard extends StatelessWidget {
  final String title;
  final IconData icon;
  final Color accentColor;
  final Color softBg;
  final Widget child;

  const _SettingsSectionCard({
    required this.title,
    required this.icon,
    required this.accentColor,
    required this.softBg,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.border),
        boxShadow: AppColors.softCardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: softBg,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, color: accentColor, size: 18),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          child,
        ],
      ),
    );
  }
}

class _ActionPillButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  const _ActionPillButton({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return FilledButton.icon(
      onPressed: onTap,
      style: FilledButton.styleFrom(
        backgroundColor: color,
        foregroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
      ),
      icon: Icon(icon, size: 16),
      label: Text(
        label,
        style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w700),
      ),
    );
  }
}

Widget _adminModuleTile({
    required IconData icon,
    required Color color,
    required String title,
    required String subtitle,
    required String badge,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: color.withValues(alpha: 0.28), width: 1.4),
            boxShadow: AppColors.softCardShadow,
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(icon, color: color, size: 22),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            title,
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w800,
                              color: AppColors.textPrimary,
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: color.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            badge,
                            style: GoogleFonts.jetBrainsMono(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                              color: color,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      style: GoogleFonts.inter(
                        fontSize: 11.5,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(LucideIcons.chevronRight, size: 18, color: color),
            ],
          ),
        ),
      ),
    );
  }

class _SettingsTile extends StatelessWidget {
  final IconData icon;
  final Color accentColor;
  final Color softBg;
  final String title;
  final String subtitle;
  final String actionLabel;
  final bool isDanger;
  final VoidCallback onTap;

  const _SettingsTile({
    required this.icon,
    required this.accentColor,
    required this.softBg,
    required this.title,
    required this.subtitle,
    required this.actionLabel,
    this.isDanger = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(9),
          decoration: BoxDecoration(
            color: isDanger ? AppColors.roseSoft : softBg,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(
            icon,
            size: 17,
            color: isDanger ? AppColors.dangerRose : accentColor,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: GoogleFonts.plusJakartaSans(
                  fontWeight: FontWeight.w700,
                  fontSize: 13.5,
                  color: AppColors.textPrimary,
                ),
              ),
              Text(
                subtitle,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 11.5,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 10),
        OutlinedButton(
          onPressed: onTap,
          style: OutlinedButton.styleFrom(
            foregroundColor: isDanger ? AppColors.dangerRose : accentColor,
          ),
          child: Text(
            actionLabel,
            style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w700),
          ),
        ),
      ],
    );
  }
}
