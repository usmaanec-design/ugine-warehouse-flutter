import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/constants/app_colors.dart';
import '../../core/utils/date_utils.dart';
import '../../models/invoice.dart';
import '../../models/invoice_template_config.dart';
import '../../providers/inventory_provider.dart';
import '../../services/invoice_pdf_service.dart';

class PrintReportModal extends ConsumerStatefulWidget {
  const PrintReportModal({super.key});

  static Future<void> show(BuildContext context) {
    return showDialog<void>(
      context: context,
      builder: (_) => const PrintReportModal(),
    );
  }

  @override
  ConsumerState<PrintReportModal> createState() => _PrintReportModalState();
}

class _PrintReportModalState extends ConsumerState<PrintReportModal> {
  String _category = 'All Types';
  String _preset = 'All';
  String _fromDate = AppDateUtils.startOfThisMonth();
  String _toDate = AppDateUtils.today();
  bool _printing = false;

  static const _categories = ['Sold Items', 'Purchase', 'All Types'];
  static const _presets = [
    'All',
    'Today',
    'Yesterday',
    'Last 7 Days',
    'This Month',
    'This Year',
    'Custom Range',
  ];

  bool _matchesDate(String date) {
    switch (_preset) {
      case 'Today':
        return date == AppDateUtils.today();
      case 'Yesterday':
        return date == AppDateUtils.yesterday();
      case 'Last 7 Days':
        return date.compareTo(AppDateUtils.daysAgo(6)) >= 0 &&
            date.compareTo(AppDateUtils.today()) <= 0;
      case 'This Month':
        return date.compareTo(AppDateUtils.startOfThisMonth()) >= 0;
      case 'This Year':
        return date.compareTo(AppDateUtils.startOfThisYear()) >= 0;
      case 'Custom Range':
        return date.compareTo(_fromDate) >= 0 && date.compareTo(_toDate) <= 0;
      default:
        return true;
    }
  }

  List<Invoice> _filtered(List<Invoice> all) {
    return all.where((inv) {
      if (_category == 'Sold Items' && !inv.isSold) return false;
      if (_category == 'Purchase' && !inv.isPurchase) return false;
      if (_category == 'Return' && !inv.isReturn) return false;
      return _matchesDate(inv.saleDate);
    }).toList();
  }

  Future<void> _pickDate(bool isFrom) async {
    final initial =
        AppDateUtils.tryParse(isFrom ? _fromDate : _toDate) ?? DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (picked != null) {
      setState(() {
        if (isFrom) {
          _fromDate = AppDateUtils.format(picked);
        } else {
          _toDate = AppDateUtils.format(picked);
        }
      });
    }
  }

  Future<void> _print(List<Invoice> matched) async {
    setState(() => _printing = true);
    try {
      final period =
          _preset == 'Custom Range' ? '$_fromDate to $_toDate' : _preset;
      final tpl = ref.read(invoiceTemplateProvider);
      await InvoicePdfService.printWarehouseReport(
        title: '$_category Report',
        periodLabel: period,
        invoices: matched,
        config: tpl,
      );
      if (mounted) Navigator.of(context).pop();
    } finally {
      if (mounted) setState(() => _printing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final all = ref.watch(sortedInvoicesProvider);
    final matched = _filtered(all);
    final totalPcs = matched.fold<int>(0, (s, i) => s + i.totalQuantity);

    return Dialog(
      insetPadding: const EdgeInsets.all(16),
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 500),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.emerald50,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      LucideIcons.printer,
                      color: AppColors.primaryDarkEmerald,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Print Warehouse Report',
                      style: GoogleFonts.inter(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(LucideIcons.x, size: 20),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              Text(
                'Report Category',
                style: GoogleFonts.inter(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _categories.map((c) {
                  final active = _category == c;
                  return ChoiceChip(
                    label: Text(c),
                    selected: active,
                    selectedColor: AppColors.primaryDarkEmerald,
                    labelStyle: GoogleFonts.inter(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: active ? Colors.white : AppColors.textPrimary,
                    ),
                    onSelected: (_) => setState(() => _category = c),
                  );
                }).toList(),
              ),
              const SizedBox(height: 16),

              Text(
                'Date Filter',
                style: GoogleFonts.inter(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _presets.map((p) {
                  final active = _preset == p;
                  return ChoiceChip(
                    label: Text(p),
                    selected: active,
                    selectedColor: AppColors.deepEmerald,
                    labelStyle: GoogleFonts.inter(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: active ? Colors.white : AppColors.textPrimary,
                    ),
                    onSelected: (_) => setState(() => _preset = p),
                  );
                }).toList(),
              ),

              if (_preset == 'Custom Range') ...[
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => _pickDate(true),
                        icon: const Icon(LucideIcons.calendar, size: 15),
                        label: Text('From: $_fromDate'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => _pickDate(false),
                        icon: const Icon(LucideIcons.calendar, size: 15),
                        label: Text('To: $_toDate'),
                      ),
                    ),
                  ],
                ),
              ],

              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.pageBackground,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.border),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '${matched.length} Invoices',
                      style: GoogleFonts.inter(fontWeight: FontWeight.w700),
                    ),
                    Text(
                      '$totalPcs PCS',
                      style: GoogleFonts.jetBrainsMono(
                        fontWeight: FontWeight.w800,
                        color: AppColors.primaryDarkEmerald,
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 18),
              FilledButton.icon(
                onPressed:
                    (_printing || matched.isEmpty) ? null : () => _print(matched),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.textPrimary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                icon: const Icon(LucideIcons.printer, size: 18),
                label: Text(
                  _printing ? 'Preparing Print...' : 'Print Formatted Report',
                  style: GoogleFonts.inter(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
