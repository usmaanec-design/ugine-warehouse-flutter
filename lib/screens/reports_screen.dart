import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/constants/app_colors.dart';
import '../core/utils/date_utils.dart';
import '../core/utils/text_direction_utils.dart';
import '../models/inventory_item.dart';
import '../models/invoice.dart';
import '../models/invoice_template_config.dart';
import '../providers/app_settings_provider.dart';
import '../providers/auth_pin_provider.dart';
import '../providers/inventory_provider.dart';
import '../services/excel_service.dart';
import '../services/invoice_pdf_service.dart';
import '../widgets/modals/bulk_pdf_export_modal.dart';
import '../widgets/modals/edit_invoice_modal.dart';
import '../widgets/modals/invoice_preview_modal.dart';
import '../widgets/modals/print_report_modal.dart';

class ReportsScreen extends ConsumerStatefulWidget {
  const ReportsScreen({super.key});

  @override
  ConsumerState<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends ConsumerState<ReportsScreen> {
  int _categoryTab = 0; // 0: Sold, 1: Purchase, 2: Customer History
  String _dateMode = 'All'; // All | Today | Yesterday | Custom Date | Date Range
  String _customDate = AppDateUtils.today();
  String _fromDate = AppDateUtils.startOfThisMonth();
  String _toDate = AppDateUtils.today();
  String? _selectedCustomerFilter;

  final _searchCtrl = TextEditingController();
  final Set<String> _selectedInvoiceNums = {};
  bool _copied = false;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  bool _matchesDate(String date) {
    switch (_dateMode) {
      case 'Today':
        return date == AppDateUtils.today();
      case 'Yesterday':
        return date == AppDateUtils.yesterday();
      case 'Custom Date':
        return date == _customDate;
      case 'Date Range':
        return date.compareTo(_fromDate) >= 0 && date.compareTo(_toDate) <= 0;
      case 'All':
      default:
        return true;
    }
  }

  List<Invoice> _filteredInvoices(List<Invoice> allSorted) {
    final q = _searchCtrl.text.trim().toLowerCase();
    return allSorted.where((inv) {
      if (_categoryTab == 0 && !inv.isSold) return false;
      if (_categoryTab == 1 && !inv.isPurchase) return false;
      if (!_matchesDate(inv.saleDate)) return false;
      if (q.isEmpty) return true;
      if (inv.invoiceNumber.toLowerCase().contains(q)) return true;
      if (inv.customerName.toLowerCase().contains(q)) return true;
      if ((inv.vehicleNumber ?? '').toLowerCase().contains(q)) return true;
      if ((inv.notes ?? '').toLowerCase().contains(q)) return true;
      for (final line in inv.items) {
        if (line.modelNumber.toLowerCase().contains(q) ||
            line.itemName.toLowerCase().contains(q)) {
          return true;
        }
      }
      return false;
    }).toList();
  }

  Future<void> _pickDate(String which) async {
    final cur = which == 'custom'
        ? _customDate
        : (which == 'from' ? _fromDate : _toDate);
    final picked = await showDatePicker(
      context: context,
      initialDate: AppDateUtils.tryParse(cur) ?? DateTime.now(),
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (picked != null) {
      final formatted = AppDateUtils.format(picked);
      setState(() {
        if (which == 'custom') {
          _customDate = formatted;
        } else if (which == 'from') {
          _fromDate = formatted;
        } else {
          _toDate = formatted;
        }
      });
    }
  }

  Future<void> _copyReport(List<Invoice> invoices) async {
    final buf = StringBuffer()
      ..writeln('UGINE WAREHOUSE — INVOICE REPORT')
      ..writeln('Total Invoices: ${invoices.length}')
      ..writeln(
          'Total PCS: ${invoices.fold<int>(0, (s, i) => s + i.totalQuantity)}')
      ..writeln('----------------------------------------');
    for (final inv in invoices) {
      buf.writeln(
          '${inv.invoiceNumber} | ${inv.saleDate} | ${inv.customerName} | ${inv.totalQuantity} PCS');
      for (final item in inv.items) {
        buf.writeln(
            '   - ${item.modelNumber} (${item.itemName}) [WH #${item.warehouseNumber}]: ${item.quantity} PCS');
      }
    }
    await Clipboard.setData(ClipboardData(text: buf.toString()));
    if (!mounted) return;
    setState(() => _copied = true);
    await Future<void>.delayed(const Duration(seconds: 2));
    if (mounted) setState(() => _copied = false);
  }

  Future<void> _confirmDeleteInvoice(Invoice inv) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          'Delete Invoice ${inv.invoiceNumber}?',
          style: GoogleFonts.inter(fontWeight: FontWeight.w800),
        ),
        content: Text(
          'This invoice will be moved to the Recycle Bin and inventory stock will be adjusted accordingly.',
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
            child: const Text('Move to Recycle Bin'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final userName = ref.read(pinAuthProvider).userName;
    await ref.read(inventoryServiceProvider).deleteInvoice(
          inv.invoiceNumber,
          deletedBy: userName,
          sourceModule: 'Invoice Management',
        );
    setState(() => _selectedInvoiceNums.remove(inv.invoiceNumber));
  }

  @override
  Widget build(BuildContext context) {
    final palette = ref.watch(appSettingsProvider).palette;
    final allInvoices = ref.watch(sortedInvoicesProvider);
    final allItems = ref.watch(itemsListProvider);

    final soldCount = allInvoices.where((i) => i.isSold).length;
    final purchaseCount = allInvoices.where((i) => i.isPurchase).length;
    final isViewOnly = ref.watch(pinAuthProvider).isViewOnly;

    // Customer history grouping
    final soldItems = allItems.where((i) => i.isSold).toList();
    final customerMap = <String, List<InventoryItem>>{};
    for (final s in soldItems) {
      final name = (s.customerName ?? '').trim().isEmpty
          ? 'Unknown Customer'
          : s.customerName!.trim();
      customerMap.putIfAbsent(name, () => []).add(s);
    }
    final customerNames = customerMap.keys.toList()..sort();

    final filtered = _categoryTab == 2
        ? const <Invoice>[]
        : _filteredInvoices(allInvoices);

    final selectedInvoices = allInvoices
        .where((i) => _selectedInvoiceNums.contains(i.invoiceNumber))
        .toList();

    final screenW = MediaQuery.sizeOf(context).width;
    final isDesktop = screenW >= 900;
    final isTablet = screenW >= 600;

    return SingleChildScrollView(
      padding: EdgeInsets.symmetric(
        horizontal: isDesktop ? 28 : (isTablet ? 20 : 16),
        vertical: 20,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
              // 1. Header & Action Toolbar
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 12,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Invoice History & Reports',
                        style: GoogleFonts.inter(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      Text(
                        'Permanent invoice records, date filtering & exports',
                        style: GoogleFonts.inter(
                          fontSize: 12.5,
                          color: AppColors.textSecondary,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      OutlinedButton.icon(
                        onPressed: selectedInvoices.isEmpty
                            ? null
                            : () {
                                final tpl = ref.read(invoiceTemplateProvider);
                                final st = ref.read(appSettingsProvider);
                                InvoicePdfService.printMultipleInvoices(
                                  selectedInvoices,
                                  config: tpl,
                                  companyName: st.companyName,
                                  accountName: st.accountName,
                                );
                              },
                        icon: const Icon(LucideIcons.printer, size: 15),
                        label: Text('Print Selected (${selectedInvoices.length})'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => PrintReportModal.show(context),
                        icon: const Icon(LucideIcons.fileText, size: 15),
                        label: const Text('Print Report'),
                      ),
                      FilledButton.icon(
                        onPressed: () => BulkPdfExportModal.show(context),
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.infoBlue,
                          foregroundColor: Colors.white,
                        ),
                        icon: const Icon(LucideIcons.fileDown, size: 15),
                        label: const Text('PDF Export'),
                      ),
                      FilledButton.icon(
                        onPressed: filtered.isEmpty
                            ? null
                            : () {
                                final cat =
                                    _categoryTab == 1 ? 'Purchase' : 'Sales';
                                ExcelService.exportInvoicesExcel(
                                  invoices: filtered,
                                  categoryLabel: cat,
                                );
                              },
                        style: FilledButton.styleFrom(
                          backgroundColor: palette.accent,
                          foregroundColor: Colors.white,
                        ),
                        icon: const Icon(LucideIcons.fileSpreadsheet, size: 15),
                        label: const Text('Excel'),
                      ),
                      OutlinedButton.icon(
                        onPressed:
                            filtered.isEmpty ? null : () => _copyReport(filtered),
                        icon: Icon(
                          _copied ? LucideIcons.check : LucideIcons.copy,
                          size: 15,
                          color: _copied ? AppColors.accentEmerald : null,
                        ),
                        label: Text(_copied ? 'Copied' : 'Copy'),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // 2. 4 Category Tabs with Live Count Badges
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _CategoryTabButton(
                      label: 'Sold Item',
                      count: soldCount,
                      active: _categoryTab == 0,
                      activeColor: palette.accent,
                      onTap: () => setState(() => _categoryTab = 0),
                    ),
                    _CategoryTabButton(
                      label: 'Purchase Item',
                      count: purchaseCount,
                      active: _categoryTab == 1,
                      activeColor: AppColors.blue600,
                      onTap: () => setState(() => _categoryTab = 1),
                    ),
                    _CategoryTabButton(
                      label: 'Customer History',
                      count: customerNames.length,
                      active: _categoryTab == 2,
                      activeColor: AppColors.textPrimary,
                      onTap: () => setState(() => _categoryTab = 2),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // 3. Date Filter & Search (for Sold/Purchase tabs)
              if (_categoryTab != 2) ...[
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    for (final m in const [
                      'All',
                      'Today',
                      'Yesterday',
                      'Custom Date',
                      'Date Range',
                    ])
                      ChoiceChip(
                        label: Text(m),
                        selected: _dateMode == m,
                        visualDensity: VisualDensity.compact,
                        selectedColor: palette.accent,
                        labelStyle: GoogleFonts.inter(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: _dateMode == m
                              ? Colors.white
                              : AppColors.textPrimary,
                        ),
                        onSelected: (_) => setState(() => _dateMode = m),
                      ),
                    if (_dateMode == 'Custom Date')
                      OutlinedButton.icon(
                        onPressed: () => _pickDate('custom'),
                        icon: const Icon(LucideIcons.calendar, size: 14),
                        label: Text(_customDate),
                      ),
                    if (_dateMode == 'Date Range') ...[
                      OutlinedButton.icon(
                        onPressed: () => _pickDate('from'),
                        icon: const Icon(LucideIcons.calendar, size: 14),
                        label: Text('From: $_fromDate'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => _pickDate('to'),
                        icon: const Icon(LucideIcons.calendar, size: 14),
                        label: Text('To: $_toDate'),
                      ),
                      TextButton(
                        onPressed: () => setState(() => _dateMode = 'All'),
                        child: const Text('Clear'),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _searchCtrl,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    hintText:
                        'Search sales/purchase/return invoices by #, party, model, or ref...',
                    prefixIcon: const Icon(LucideIcons.search, size: 18),
                    suffixIcon: _searchCtrl.text.isNotEmpty
                        ? IconButton(
                            onPressed: () => setState(() => _searchCtrl.clear()),
                            icon: const Icon(LucideIcons.x, size: 16),
                          )
                        : null,
                  ),
                ),
                const SizedBox(height: 14),

                // 4. Invoice List
                if (filtered.isEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(vertical: 56),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Column(
                      children: [
                        const Icon(
                          LucideIcons.receiptText,
                          size: 42,
                          color: AppColors.slate400,
                        ),
                        const SizedBox(height: 10),
                        Text(
                          'No invoices match the selected filters.',
                          style: GoogleFonts.inter(
                            color: AppColors.textSecondary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: filtered.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (_, i) =>
                        _buildInvoiceCard(filtered[i], isViewOnly: isViewOnly),
                  ),
              ] else ...[
                // Customer History Tab
                DropdownButtonFormField<String?>(
                  value: customerNames.contains(_selectedCustomerFilter)
                      ? _selectedCustomerFilter
                      : null,
                  decoration: const InputDecoration(
                    labelText: 'Filter by Customer',
                  ),
                  items: [
                    const DropdownMenuItem<String?>(
                      value: null,
                      child: Text('All Customers'),
                    ),
                    for (final c in customerNames)
                      DropdownMenuItem<String?>(
                        value: c,
                        child: Text(c),
                      ),
                  ],
                  onChanged: (v) => setState(() => _selectedCustomerFilter = v),
                ),
                const SizedBox(height: 14),
                if (customerNames.isEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(vertical: 54),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Center(
                      child: Text(
                        'No customer sales history yet.',
                        style: GoogleFonts.inter(
                          color: AppColors.textSecondary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  )
                else
                  for (final name in customerNames.where((c) =>
                      _selectedCustomerFilter == null ||
                      c == _selectedCustomerFilter)) ...[
                    _CustomerHistoryCard(
                      customerName: name,
                      items: customerMap[name]!,
                    ),
                    const SizedBox(height: 12),
                  ],
              ],
              const SizedBox(height: 84),
            ],
      ),
    );
  }

  Widget _buildInvoiceCard(Invoice inv, {required bool isViewOnly}) {
    final checked = _selectedInvoiceNums.contains(inv.invoiceNumber);
    final badgeColor = inv.isReturn
        ? AppColors.warningAmber
        : (inv.isPurchase ? AppColors.blue600 : AppColors.accentEmerald);

    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: AppColors.softCardShadow,
        border: Border.all(
          color: checked ? AppColors.primaryDarkEmerald : AppColors.border,
          width: checked ? 1.6 : 1,
        ),
      ),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 10,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Checkbox(
                value: checked,
                activeColor: AppColors.primaryDarkEmerald,
                onChanged: (v) {
                  setState(() {
                    if (v == true) {
                      _selectedInvoiceNums.add(inv.invoiceNumber);
                    } else {
                      _selectedInvoiceNums.remove(inv.invoiceNumber);
                    }
                  });
                },
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: badgeColor,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  inv.invoiceNumber,
                  style: GoogleFonts.jetBrainsMono(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: 13,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 360),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: AutoDirText(
                            inv.customerName.isEmpty ? 'N/A' : inv.customerName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.inter(
                              fontWeight: FontWeight.w800,
                              fontSize: 14.5,
                              color: AppColors.textPrimary,
                            ),
                          ),
                        ),
                        if (inv.isModified) ...[
                          const SizedBox(width: 7),
                          Tooltip(
                            message: inv.lastModifiedBy != null
                                ? 'Modified by ${inv.lastModifiedBy}'
                                : 'Edited invoice',
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFFF7ED),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: const Color(0xFFEA580C)
                                      .withValues(alpha: 0.45),
                                ),
                              ),
                              child: Text(
                                'MODIFIED',
                                style: GoogleFonts.inter(
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w800,
                                  color: const Color(0xFFEA580C),
                                  letterSpacing: 0.5,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 3),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        Text(
                          inv.saleDate,
                          style: GoogleFonts.jetBrainsMono(
                            fontSize: 11.5,
                            color: AppColors.textSecondary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (inv.vehicleNumber != null &&
                            inv.vehicleNumber!.isNotEmpty)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 1,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.blueSoft,
                              borderRadius: BorderRadius.circular(5),
                            ),
                            child: Text(
                              '${inv.vehicleType ?? 'Ref'}: ${inv.vehicleNumber}',
                              style: GoogleFonts.jetBrainsMono(
                                fontSize: 11,
                                color: AppColors.infoBlue,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        Text(
                          '${inv.items.length} item(s) • ${inv.totalQuantity} PCS',
                          style: GoogleFonts.jetBrainsMono(
                            fontSize: 11.5,
                            color: AppColors.primaryDarkEmerald,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              FilledButton.icon(
                onPressed: () => InvoicePreviewModal.show(context, inv),
                style: FilledButton.styleFrom(
                  backgroundColor: ref.watch(appSettingsProvider).palette.accent,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  visualDensity: VisualDensity.compact,
                ),
                icon: const Icon(LucideIcons.eye, size: 15),
                label: const Text('View Invoice'),
              ),
              if (!isViewOnly) ...[
                const SizedBox(width: 6),
                OutlinedButton.icon(
                  onPressed: () => EditInvoiceModal.show(context, inv),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    visualDensity: VisualDensity.compact,
                  ),
                  icon: const Icon(LucideIcons.pencil, size: 14),
                  label: const Text('Edit'),
                ),
                const SizedBox(width: 4),
                IconButton(
                  tooltip: 'Delete Invoice',
                  onPressed: () => _confirmDeleteInvoice(inv),
                  icon: const Icon(
                    LucideIcons.trash2,
                    size: 17,
                    color: AppColors.dangerRose,
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _CategoryTabButton extends StatelessWidget {
  final String label;
  final int count;
  final bool active;
  final Color activeColor;
  final VoidCallback onTap;

  const _CategoryTabButton({
    required this.label,
    required this.count,
    required this.active,
    required this.activeColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Material(
        color: active ? activeColor : Colors.white,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: active ? activeColor : AppColors.border,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  style: GoogleFonts.inter(
                    color: active ? Colors.white : AppColors.textPrimary,
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(width: 7),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(
                    color: active
                        ? Colors.white.withValues(alpha: 0.22)
                        : AppColors.slate100,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '$count',
                    style: GoogleFonts.jetBrainsMono(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: active ? Colors.white : AppColors.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CustomerHistoryCard extends StatelessWidget {
  final String customerName;
  final List<InventoryItem> items;

  const _CustomerHistoryCard({
    required this.customerName,
    required this.items,
  });

  @override
  Widget build(BuildContext context) {
    final totalPcs = items.fold<int>(0, (s, i) => s + i.quantity);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(LucideIcons.user,
                  size: 18, color: AppColors.primaryDarkEmerald),
              const SizedBox(width: 8),
              Expanded(
                child: AutoDirText(
                  customerName,
                  style: GoogleFonts.inter(
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.emerald50,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  '$totalPcs PCS (${items.length} lines)',
                  style: GoogleFonts.jetBrainsMono(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.primaryDarkEmerald,
                  ),
                ),
              ),
            ],
          ),
          const Divider(height: 18, color: AppColors.border),
          for (final item in items)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  Text(
                    item.modelNumber,
                    style: GoogleFonts.jetBrainsMono(
                      fontWeight: FontWeight.w700,
                      color: AppColors.infoBlue,
                      fontSize: 12,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: AutoDirText(
                      item.itemName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.inter(fontSize: 12.5),
                    ),
                  ),
                  Text(
                    '${item.saleDate ?? ''} • WH #${item.warehouseNumber} • ',
                    style: GoogleFonts.jetBrainsMono(
                      fontSize: 11,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  Text(
                    '${item.quantity} PCS',
                    style: GoogleFonts.jetBrainsMono(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
