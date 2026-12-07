import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/constants/app_colors.dart';
import '../core/constants/app_constants.dart';
import '../core/utils/date_utils.dart';
import '../core/utils/text_direction_utils.dart';
import '../models/inventory_item.dart';
import '../models/model_summary.dart';
import '../models/stock_transaction.dart';
import '../providers/app_settings_provider.dart';
import '../providers/auth_pin_provider.dart';
import '../providers/inventory_provider.dart';
import '../services/excel_service.dart';
import '../widgets/modals/add_edit_item_modal.dart';
import '../widgets/modals/item_history_modal.dart';

class InventoryScreen extends ConsumerStatefulWidget {
  const InventoryScreen({super.key});

  @override
  ConsumerState<InventoryScreen> createState() => _InventoryScreenState();
}

class _InventoryScreenState extends ConsumerState<InventoryScreen> {
  final _searchCtrl = TextEditingController();
  final Set<String> _selectedIds = {};

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _confirmBulkDelete({
    required int subTab,
    required List<String> targets,
  }) async {
    if (targets.isEmpty) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          'Confirm Bulk Delete',
          style: GoogleFonts.inter(fontWeight: FontWeight.w800),
        ),
        content: Text(
          subTab == 2
              ? 'Delete ${targets.length} sold row(s) and restore their quantities back into warehouse stock?'
              : 'Delete ${targets.length} selected record(s)? This action cannot be undone.',
          style: GoogleFonts.inter(),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: FilledButton.styleFrom(backgroundColor: AppColors.dangerRose),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final service = ref.read(inventoryServiceProvider);
    if (subTab == 0) {
      await service.deleteModelsFromWarehouse(targets);
    } else if (subTab == 1) {
      await service.deleteTransactions(targets);
    } else {
      await service.deleteMultipleItems(targets);
    }
    setState(() => _selectedIds.clear());
  }

  Future<void> _showEditTransactionDialog(StockTransaction tx) async {
    final qtyCtrl = TextEditingController(text: '${tx.quantity}');
    final dateCtrl = TextEditingController(text: tx.date);
    final noteCtrl = TextEditingController(text: tx.note);
    var wh = kWarehouses.contains(tx.warehouseNumber)
        ? tx.warehouseNumber
        : kDefaultWarehouse;
    String? err;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text(
            'Edit ${tx.transactionType} — ${tx.modelNumber}',
            style: GoogleFonts.inter(fontWeight: FontWeight.w800, fontSize: 16),
          ),
          content: SizedBox(
            width: 380,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (err != null) ...[
                  Text(err!,
                      style: GoogleFonts.inter(
                          color: AppColors.dangerRose, fontSize: 12.5)),
                  const SizedBox(height: 8),
                ],
                TextField(
                  controller: qtyCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Quantity'),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  value: wh,
                  decoration: const InputDecoration(labelText: 'Warehouse'),
                  items: kWarehouses
                      .map((w) =>
                          DropdownMenuItem(value: w, child: Text('WH #$w')))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setLocal(() => wh = v);
                  },
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: dateCtrl,
                  readOnly: true,
                  onTap: () async {
                    final d = await showDatePicker(
                      context: ctx,
                      initialDate:
                          AppDateUtils.tryParse(dateCtrl.text) ?? DateTime.now(),
                      firstDate: DateTime(2020),
                      lastDate: DateTime(2100),
                    );
                    if (d != null) {
                      setLocal(() => dateCtrl.text = AppDateUtils.format(d));
                    }
                  },
                  decoration: const InputDecoration(
                    labelText: 'Date',
                    suffixIcon: Icon(LucideIcons.calendar, size: 16),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: noteCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(labelText: 'Note'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () async {
                final q = int.tryParse(
                        TextDirectionUtils.normalizeDigits(qtyCtrl.text)) ??
                    0;
                if (q <= 0) {
                  setLocal(() => err = 'Quantity must be >= 1');
                  return;
                }
                final res = await ref
                    .read(inventoryServiceProvider)
                    .updateTransaction(
                      tx.id,
                      quantity: q,
                      warehouseNumber: wh,
                      date: dateCtrl.text.trim(),
                      note: noteCtrl.text.trim(),
                    );
                if (!ctx.mounted) return;
                if (!res.success) {
                  setLocal(() => err = res.error);
                  return;
                }
                Navigator.of(ctx).pop();
              },
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.accentEmerald,
              ),
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    qtyCtrl.dispose();
    dateCtrl.dispose();
    noteCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(appSettingsProvider);
    final palette = settings.palette;
    final visibleWhs = settings.visibleWarehouses;
    final isViewOnly = ref.watch(pinAuthProvider).isViewOnly;
    final rawSubTab = ref.watch(inventorySubTabProvider);
    final subTab = rawSubTab > 2 ? 0 : rawSubTab;
    final whFilter = ref.watch(inventoryWarehouseFilterProvider);
    final allItems = ref.watch(itemsListProvider);
    final allSummaries = ref.watch(modelSummariesProvider);
    final allTx = ref.watch(transactionsListProvider);

    final query = _searchCtrl.text.trim().toLowerCase();
    final screenW = MediaQuery.sizeOf(context).width;
    final isDesktop = screenW >= 900;
    final isTablet = screenW >= 600;

    // Filter lists per sub-tab
    final filteredModels = allSummaries.where((s) {
      if (whFilter != null &&
          (s.warehouseBreakdown[whFilter]?.inStockQuantity ?? 0) <= 0) {
        return false;
      }
      if (query.isEmpty) return true;
      return s.modelNumber.toLowerCase().contains(query) ||
          s.itemName.toLowerCase().contains(query) ||
          s.oracleCode.toLowerCase().contains(query) ||
          (s.notes ?? '').toLowerCase().contains(query);
    }).toList();

    final filteredPurchaseTx = allTx.where((t) {
      if (!t.isPurchase) return false;
      if (query.isEmpty) return true;
      return t.modelNumber.toLowerCase().contains(query) ||
          t.itemName.toLowerCase().contains(query) ||
          t.oracleCode.toLowerCase().contains(query) ||
          t.note.toLowerCase().contains(query) ||
          (t.customerName ?? '').toLowerCase().contains(query);
    }).toList()
      ..sort((a, b) => b.date.compareTo(a.date));

    final filteredSold = allItems.where((i) {
      if (!i.isSold) return false;
      if (query.isEmpty) return true;
      return i.modelNumber.toLowerCase().contains(query) ||
          i.itemName.toLowerCase().contains(query) ||
          i.oracleCode.toLowerCase().contains(query) ||
          (i.customerName ?? '').toLowerCase().contains(query) ||
          (i.vehicleNumber ?? '').toLowerCase().contains(query) ||
          (i.invoiceNumber ?? '').toLowerCase().contains(query) ||
          (i.notes ?? '').toLowerCase().contains(query);
    }).toList()
      ..sort((a, b) => (b.saleDate ?? '').compareTo(a.saleDate ?? ''));

    final currentKeys = subTab == 0
        ? filteredModels.map((m) => m.modelNumber).toList()
        : subTab == 1
            ? filteredPurchaseTx.map((t) => t.id).toList()
            : filteredSold.map((s) => s.id).toList();

    final selectedInView =
        currentKeys.where((k) => _selectedIds.contains(k)).toList();
    final allSelected =
        currentKeys.isNotEmpty && selectedInView.length == currentKeys.length;

    final subtitle = subTab == 0
        ? '${filteredModels.length} models total'
        : subTab == 1
            ? '${filteredPurchaseTx.length} transactions'
            : '${filteredSold.length} sold rows';

    final gridCols = screenW >= 1250
        ? 5
        : (screenW >= 980
            ? 4
            : (screenW >= 700 ? 3 : (screenW >= 480 ? 2 : 1)));

    return SingleChildScrollView(
      padding: EdgeInsets.symmetric(
        horizontal: isDesktop ? 28 : (isTablet ? 20 : 16),
        vertical: 20,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
              // 1. Header Row + Excel Export Dropdown
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Inventory Catalog',
                          style: GoogleFonts.inter(
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        Text(
                          subtitle,
                          style: GoogleFonts.inter(
                            fontSize: 12.5,
                            color: AppColors.textSecondary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (subTab == 0)
                    PopupMenuButton<String>(
                      tooltip: 'Export Inventory Excel',
                      onSelected: (val) {
                        ExcelService.exportInventoryExcel(
                          summaries: allSummaries,
                          warehouseFilter: val == 'ALL' ? null : val,
                        );
                      },
                      itemBuilder: (_) => [
                        const PopupMenuItem(
                          value: 'ALL',
                          child: Text('Full Inventory'),
                        ),
                        const PopupMenuDivider(),
                        for (final wh in visibleWhs)
                          PopupMenuItem(
                            value: wh,
                            child: Text('Warehouse #$wh'),
                          ),
                      ],
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: palette.accent,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              LucideIcons.fileSpreadsheet,
                              color: Colors.white,
                              size: 16,
                            ),
                            const SizedBox(width: 7),
                            Text(
                              'Excel Export',
                              style: GoogleFonts.inter(
                                color: Colors.white,
                                fontWeight: FontWeight.w700,
                                fontSize: 13,
                              ),
                            ),
                            const SizedBox(width: 4),
                            const Icon(
                              LucideIcons.chevronDown,
                              color: Colors.white,
                              size: 15,
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 14),

              // 2. 3 Sub-Tab Pills (All Inventory, Purchase, Sold)
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final entry in const [
                      (0, 'All Inventory'),
                      (1, 'Purchase'),
                      (2, 'Sold'),
                    ])
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          showCheckmark: false,
                          label: Text(entry.$2),
                          selected: subTab == entry.$1,
                          selectedColor: palette.accent,
                          backgroundColor: Colors.white,
                          side: BorderSide(
                            color: subTab == entry.$1
                                ? palette.accent
                                : AppColors.border,
                          ),
                          labelStyle: GoogleFonts.plusJakartaSans(
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                            color: subTab == entry.$1
                                ? Colors.white
                                : AppColors.textPrimary,
                          ),
                          onSelected: (_) {
                            ref.read(inventorySubTabProvider.notifier).state =
                                entry.$1;
                            setState(() => _selectedIds.clear());
                          },
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // 3. Search Bar
              TextField(
                controller: _searchCtrl,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  hintText:
                      'Filter by Model #, Item Name, Oracle Code, Customer, Vehicle, Note...',
                  prefixIcon: const Icon(LucideIcons.search, size: 18),
                  suffixIcon: _searchCtrl.text.isNotEmpty
                      ? TextButton(
                          onPressed: () => setState(() => _searchCtrl.clear()),
                          child: const Text('Clear'),
                        )
                      : null,
                ),
              ),

              // 4. Warehouse Filter Bar (All Inventory only)
              if (subTab == 0) ...[
                const SizedBox(height: 10),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _WhFilterChip(
                        label: 'All',
                        active: whFilter == null,
                        activeColor: palette.accent,
                        onTap: () => ref
                            .read(inventoryWarehouseFilterProvider.notifier)
                            .state = null,
                      ),
                      for (final wh in visibleWhs)
                        _WhFilterChip(
                          label: 'WH #$wh',
                          active: whFilter == wh,
                          activeColor: palette.accent,
                          onTap: () => ref
                              .read(inventoryWarehouseFilterProvider.notifier)
                              .state = wh,
                        ),
                    ],
                  ),
                ),
              ],

              // 5. Bulk Selection Bar (Admin only)
              if (!isViewOnly) ...[
                const SizedBox(height: 10),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Row(
                    children: [
                      Checkbox(
                        value: allSelected,
                        activeColor: palette.accent,
                        onChanged: currentKeys.isEmpty
                            ? null
                            : (checked) {
                                setState(() {
                                  if (checked == true) {
                                    _selectedIds.addAll(currentKeys);
                                  } else {
                                    _selectedIds.removeAll(currentKeys);
                                  }
                                });
                              },
                      ),
                      Text(
                        'Select All (${selectedInView.length} selected)',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const Spacer(),
                      if (selectedInView.isNotEmpty)
                        FilledButton.icon(
                          onPressed: () => _confirmBulkDelete(
                            subTab: subTab,
                            targets: selectedInView,
                          ),
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.dangerRose,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            visualDensity: VisualDensity.compact,
                          ),
                          icon: const Icon(LucideIcons.trash2, size: 15),
                          label: const Text('Bulk Delete'),
                        ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 12),

              // 6. Responsive Compact 5-Column Card Grid (Zero Blank Space)
              if (currentKeys.isEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(vertical: 54),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Column(
                    children: [
                      const Icon(
                        LucideIcons.packageOpen,
                        size: 42,
                        color: AppColors.slate400,
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'No records found in this view.',
                        style: GoogleFonts.plusJakartaSans(
                          color: AppColors.textSecondary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                )
              else
                GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: currentKeys.length,
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: gridCols,
                    crossAxisSpacing: 10,
                    mainAxisSpacing: 10,
                    mainAxisExtent: subTab == 0 ? 196 : 162,
                  ),
                  itemBuilder: (_, i) {
                    if (subTab == 0) {
                      return _buildAllInventoryCard(
                        filteredModels[i],
                        visibleWhs: visibleWhs,
                        palette: palette,
                        isViewOnly: isViewOnly,
                      );
                    } else if (subTab == 1) {
                      return _buildTransactionCard(
                        filteredPurchaseTx[i],
                        isViewOnly: isViewOnly,
                      );
                    } else {
                      return _buildSoldCard(
                        filteredSold[i],
                        isViewOnly: isViewOnly,
                      );
                    }
                  },
                ),

              const SizedBox(height: 84),
            ],
      ),
    );
  }

  Widget _buildAllInventoryCard(
    ModelSummary s, {
    required List<String> visibleWhs,
    required AppThemePalette palette,
    required bool isViewOnly,
  }) {
    final selected = _selectedIds.contains(s.modelNumber);
    final primaryInWh = s.itemRecords
        .cast<InventoryItem?>()
        .firstWhere((e) => e!.isInWarehouse, orElse: () => null);
    final whPills = visibleWhs
        .where((wh) => (s.warehouseBreakdown[wh]?.inStockQuantity ?? 0) > 0)
        .toList();

    return Container(
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(15),
        boxShadow: AppColors.softCardShadow,
        border: Border.all(
          color: selected ? palette.accent : AppColors.border,
          width: selected ? 1.8 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              if (!isViewOnly) ...[
                SizedBox(
                  width: 20,
                  height: 20,
                  child: Checkbox(
                    value: selected,
                    activeColor: palette.accent,
                    onChanged: (v) {
                      setState(() {
                        if (v == true) {
                          _selectedIds.add(s.modelNumber);
                        } else {
                          _selectedIds.remove(s.modelNumber);
                        }
                      });
                    },
                  ),
                ),
                const SizedBox(width: 5),
              ],
              Expanded(
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEEF2FF),
                    borderRadius: BorderRadius.circular(7),
                    border: Border.all(color: const Color(0xFFC7D2FE)),
                  ),
                  child: Text(
                    s.modelNumber,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.jetBrainsMono(
                      color: const Color(0xFF3730A3),
                      fontWeight: FontWeight.w900,
                      fontSize: 13.5,
                      letterSpacing: 0.2,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              IconButton(
                tooltip: 'History',
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 24, minHeight: 24),
                onPressed: () => ItemHistoryModal.show(context, s.modelNumber),
                icon: const Icon(LucideIcons.history,
                    size: 15, color: AppColors.textSecondary),
              ),
              if (!isViewOnly && primaryInWh != null)
                IconButton(
                  tooltip: 'Edit',
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints:
                      const BoxConstraints(minWidth: 24, minHeight: 24),
                  onPressed: () =>
                      AddEditItemModal.show(context, editItem: primaryInWh),
                  icon: const Icon(LucideIcons.pencil,
                      size: 15, color: AppColors.infoBlue),
                ),
              if (!isViewOnly)
                IconButton(
                  tooltip: 'Delete',
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints:
                      const BoxConstraints(minWidth: 24, minHeight: 24),
                  onPressed: () =>
                      _confirmBulkDelete(subTab: 0, targets: [s.modelNumber]),
                  icon: const Icon(LucideIcons.trash2,
                      size: 15, color: AppColors.dangerRose),
                ),
            ],
          ),
          // Item name + tiny Oracle Code
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              AutoDirText(
                s.itemName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.plusJakartaSans(
                  fontWeight: FontWeight.w700,
                  fontSize: 11.5,
                  height: 1.2,
                  color: AppColors.textPrimary,
                ),
              ),
              if (s.oracleCode.trim().isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Row(
                    children: [
                      Flexible(
                        child: SelectableText(
                          s.oracleCode.trim(),
                          maxLines: 1,
                          style: GoogleFonts.jetBrainsMono(
                            fontSize: 9.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      InkWell(
                        borderRadius: BorderRadius.circular(4),
                        onTap: () {
                          Clipboard.setData(
                              ClipboardData(text: s.oracleCode.trim()));
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              duration: const Duration(milliseconds: 1200),
                              content: Text(
                                'Copied Oracle Code: ${s.oracleCode.trim()}',
                                style: GoogleFonts.jetBrainsMono(fontSize: 12),
                              ),
                            ),
                          );
                        },
                        child: const Padding(
                          padding: EdgeInsets.all(2),
                          child: Icon(
                            LucideIcons.copy,
                            size: 11,
                            color: AppColors.textMuted,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),

          // Big Bold Green Available Quantity centered in the box
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 10),
            decoration: BoxDecoration(
              color: const Color(0xFFECFDF5),
              borderRadius: BorderRadius.circular(11),
              border: Border.all(color: const Color(0xFFA7F3D0)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(
                  '${s.totalInWarehouse}',
                  style: GoogleFonts.jetBrainsMono(
                    fontSize: 28,
                    fontWeight: FontWeight.w900,
                    color: const Color(0xFF059669),
                    height: 1.0,
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  'AVAIL',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    color: const Color(0xFF047857),
                    letterSpacing: 0.6,
                  ),
                ),
              ],
            ),
          ),

          Wrap(
            spacing: 5,
            runSpacing: 4,
            children: [
              if (s.totalPurchased > 0)
                _MiniBadge(
                  label: 'Pur: ${s.totalPurchased}',
                  bg: AppColors.blueSoft,
                  fg: AppColors.infoBlue,
                ),
              _MiniBadge(
                label: 'Sold: ${s.totalSold}',
                bg: AppColors.slate100,
                fg: AppColors.textMuted,
              ),
              for (final wh in whPills.take(3))
                _MiniBadge(
                  label: 'WH#$wh:${s.warehouseBreakdown[wh]?.inStockQuantity ?? 0}',
                  bg: AppColors.pageBackground,
                  fg: AppColors.textPrimary,
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTransactionCard(
    StockTransaction tx, {
    required bool isViewOnly,
  }) {
    final selected = _selectedIds.contains(tx.id);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(15),
        boxShadow: AppColors.softCardShadow,
        border: Border.all(
          color: selected ? AppColors.accentEmerald : AppColors.border,
          width: selected ? 1.8 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              if (!isViewOnly) ...[
                SizedBox(
                  width: 20,
                  height: 20,
                  child: Checkbox(
                    value: selected,
                    activeColor: AppColors.primaryDarkEmerald,
                    onChanged: (v) {
                      setState(() {
                        if (v == true) {
                          _selectedIds.add(tx.id);
                        } else {
                          _selectedIds.remove(tx.id);
                        }
                      });
                    },
                  ),
                ),
                const SizedBox(width: 5),
              ],
              Expanded(
                child: Text(
                  tx.modelNumber,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.jetBrainsMono(
                    color: AppColors.infoBlue,
                    fontWeight: FontWeight.w900,
                    fontSize: 14,
                  ),
                ),
              ),
              _MiniBadge(
                label: '+${tx.quantity}',
                bg: AppColors.emerald50,
                fg: AppColors.accentEmerald,
              ),
              if (!isViewOnly) ...[
                IconButton(
                  tooltip: 'Edit',
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints:
                      const BoxConstraints(minWidth: 24, minHeight: 24),
                  onPressed: () => _showEditTransactionDialog(tx),
                  icon: const Icon(LucideIcons.pencil,
                      size: 15, color: AppColors.infoBlue),
                ),
                IconButton(
                  tooltip: 'Delete',
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints:
                      const BoxConstraints(minWidth: 24, minHeight: 24),
                  onPressed: () =>
                      _confirmBulkDelete(subTab: 1, targets: [tx.id]),
                  icon: const Icon(LucideIcons.trash2,
                      size: 15, color: AppColors.dangerRose),
                ),
              ],
            ],
          ),
          AutoDirText(
            tx.itemName,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.plusJakartaSans(
              fontWeight: FontWeight.w700,
              fontSize: 12,
              color: AppColors.textPrimary,
            ),
          ),
          Wrap(
            spacing: 5,
            runSpacing: 4,
            children: [
              _MiniBadge(
                label: 'WH #${tx.warehouseNumber}',
                bg: AppColors.slate100,
                fg: AppColors.textPrimary,
              ),
              _MiniBadge(
                label: tx.date,
                bg: AppColors.pageBackground,
                fg: AppColors.textSecondary,
              ),
              if (tx.invoiceNumber != null && tx.invoiceNumber!.isNotEmpty)
                _MiniBadge(
                  label: tx.invoiceNumber!,
                  bg: AppColors.blueSoft,
                  fg: AppColors.infoBlue,
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSoldCard(
    InventoryItem item, {
    required bool isViewOnly,
  }) {
    final selected = _selectedIds.contains(item.id);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(15),
        boxShadow: AppColors.softCardShadow,
        border: Border.all(
          color: selected ? AppColors.accentEmerald : AppColors.border,
          width: selected ? 1.8 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              if (!isViewOnly) ...[
                SizedBox(
                  width: 20,
                  height: 20,
                  child: Checkbox(
                    value: selected,
                    activeColor: AppColors.primaryDarkEmerald,
                    onChanged: (v) {
                      setState(() {
                        if (v == true) {
                          _selectedIds.add(item.id);
                        } else {
                          _selectedIds.remove(item.id);
                        }
                      });
                    },
                  ),
                ),
                const SizedBox(width: 5),
              ],
              Expanded(
                child: Text(
                  item.modelNumber,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.jetBrainsMono(
                    color: AppColors.infoBlue,
                    fontWeight: FontWeight.w900,
                    fontSize: 14,
                  ),
                ),
              ),
              _MiniBadge(
                label: '${item.quantity} PCS',
                bg: AppColors.roseSoft,
                fg: AppColors.dangerRose,
              ),
              if (!isViewOnly) ...[
                IconButton(
                  tooltip: 'Edit',
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints:
                      const BoxConstraints(minWidth: 24, minHeight: 24),
                  onPressed: () =>
                      AddEditItemModal.show(context, editItem: item),
                  icon: const Icon(LucideIcons.pencil,
                      size: 15, color: AppColors.infoBlue),
                ),
                IconButton(
                  tooltip: 'Delete & Restore',
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints:
                      const BoxConstraints(minWidth: 24, minHeight: 24),
                  onPressed: () =>
                      _confirmBulkDelete(subTab: 2, targets: [item.id]),
                  icon: const Icon(LucideIcons.trash2,
                      size: 15, color: AppColors.dangerRose),
                ),
              ],
            ],
          ),
          AutoDirText(
            '${item.customerName ?? 'N/A'} • ${item.itemName}',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.plusJakartaSans(
              fontWeight: FontWeight.w700,
              fontSize: 12,
              color: AppColors.textPrimary,
            ),
          ),
          Wrap(
            spacing: 5,
            runSpacing: 4,
            children: [
              _MiniBadge(
                label: 'WH #${item.warehouseNumber}',
                bg: AppColors.slate100,
                fg: AppColors.textPrimary,
              ),
              if (item.saleDate != null)
                _MiniBadge(
                  label: item.saleDate!,
                  bg: AppColors.pageBackground,
                  fg: AppColors.textSecondary,
                ),
              if (item.invoiceNumber != null)
                _MiniBadge(
                  label: item.invoiceNumber!,
                  bg: AppColors.emerald50,
                  fg: AppColors.primaryDarkEmerald,
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _WhFilterChip extends StatelessWidget {
  final String label;
  final bool active;
  final Color activeColor;
  final VoidCallback onTap;

  const _WhFilterChip({
    required this.label,
    required this.active,
    required this.activeColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: ChoiceChip(
        showCheckmark: false,
        label: Text(label),
        selected: active,
        visualDensity: VisualDensity.compact,
        selectedColor: activeColor,
        backgroundColor: Colors.white,
        side: BorderSide(
          color: active ? activeColor : AppColors.border,
        ),
        labelStyle: GoogleFonts.jetBrainsMono(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: active ? Colors.white : AppColors.textPrimary,
        ),
        onSelected: (_) => onTap(),
      ),
    );
  }
}

class _MiniBadge extends StatelessWidget {
  final String label;
  final Color bg;
  final Color fg;

  const _MiniBadge({
    required this.label,
    required this.bg,
    required this.fg,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: GoogleFonts.jetBrainsMono(
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          color: fg,
        ),
      ),
    );
  }
}
