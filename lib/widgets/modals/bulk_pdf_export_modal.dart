import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/constants/app_colors.dart';
import '../../core/utils/date_utils.dart';
import '../../models/invoice.dart';
import '../../models/invoice_template_config.dart';
import '../../providers/app_settings_provider.dart';
import '../../providers/inventory_provider.dart';
import '../../services/invoice_pdf_service.dart';

class BulkPdfExportModal extends ConsumerStatefulWidget {
  const BulkPdfExportModal({super.key});

  static Future<void> show(BuildContext context) {
    return showDialog<void>(
      context: context,
      builder: (_) => const BulkPdfExportModal(),
    );
  }

  @override
  ConsumerState<BulkPdfExportModal> createState() => _BulkPdfExportModalState();
}

class _BulkPdfExportModalState extends ConsumerState<BulkPdfExportModal> {
  String _preset = 'All';
  String _fromDate = AppDateUtils.startOfThisMonth();
  String _toDate = AppDateUtils.today();

  bool _includeSold = true;
  bool _includePurchase = true;
  final bool _includeReturn = false;

  bool _exporting = false;
  int _progressCurrent = 0;
  int _progressTotal = 0;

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
      case 'All':
      default:
        return true;
    }
  }

  List<Invoice> _filtered(List<Invoice> all) {
    return all.where((inv) {
      final type = inv.resolvedType;
      if (type == 'Sold' && !_includeSold) return false;
      if (type == 'Purchase' && !_includePurchase) return false;
      if (type == 'Return' && !_includeReturn) return false;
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

  Future<void> _export(List<Invoice> target) async {
    if (target.isEmpty) return;
    setState(() {
      _exporting = true;
      _progressCurrent = 0;
      _progressTotal = target.length;
    });
    try {
      final periodLabel =
          _preset == 'Custom Range' ? '${_fromDate}_to_$_toDate' : _preset;
      final tpl = ref.read(invoiceTemplateProvider);
      final st = ref.read(appSettingsProvider);
      await InvoicePdfService.downloadBulkInvoicesPdf(
        invoices: target,
        periodLabel: periodLabel,
        config: tpl,
        companyName: st.companyName,
        accountName: st.accountName,
        onProgress: (cur, tot) {
          if (mounted) {
            setState(() {
              _progressCurrent = cur;
              _progressTotal = tot;
            });
          }
        },
      );
      if (mounted) Navigator.of(context).pop();
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final allInvoices = ref.watch(sortedInvoicesProvider);
    final matched = _filtered(allInvoices);
    final totalPcs = matched.fold<int>(0, (s, i) => s + i.totalQuantity);

    return Dialog(
      insetPadding: const EdgeInsets.all(16),
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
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
                      color: AppColors.blueSoft,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      LucideIcons.fileDown,
                      color: AppColors.infoBlue,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Bulk Export Invoices to PDF',
                      style: GoogleFonts.inter(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed:
                        _exporting ? null : () => Navigator.of(context).pop(),
                    icon: const Icon(LucideIcons.x, size: 20),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              Text(
                'Date Range',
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
                    onSelected: _exporting
                        ? null
                        : (_) => setState(() => _preset = p),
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
              Text(
                'Include Invoice Types',
                style: GoogleFonts.inter(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textSecondary,
                ),
              ),
              CheckboxListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: const Text('Sold Invoices'),
                value: _includeSold,
                activeColor: AppColors.accentEmerald,
                onChanged: _exporting
                    ? null
                    : (v) => setState(() => _includeSold = v ?? false),
              ),
              CheckboxListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: const Text('Purchase Invoices'),
                value: _includePurchase,
                activeColor: AppColors.blue600,
                onChanged: _exporting
                    ? null
                    : (v) => setState(() => _includePurchase = v ?? false),
              ),

              const SizedBox(height: 10),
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
                      'Matching Invoices: ${matched.length}',
                      style: GoogleFonts.inter(
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    Text(
                      'Total: $totalPcs PCS',
                      style: GoogleFonts.jetBrainsMono(
                        fontWeight: FontWeight.w800,
                        color: AppColors.primaryDarkEmerald,
                      ),
                    ),
                  ],
                ),
              ),

              if (_exporting) ...[
                const SizedBox(height: 14),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: LinearProgressIndicator(
                    value: _progressTotal > 0
                        ? _progressCurrent / _progressTotal
                        : null,
                    minHeight: 8,
                    color: AppColors.infoBlue,
                    backgroundColor: AppColors.slate100,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '$_progressCurrent / $_progressTotal Invoices',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.jetBrainsMono(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppColors.infoBlue,
                  ),
                ),
              ],

              const SizedBox(height: 18),
              FilledButton.icon(
                onPressed:
                    (_exporting || matched.isEmpty) ? null : () => _export(matched),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.infoBlue,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                icon: const Icon(LucideIcons.download, size: 18),
                label: Text(
                  _exporting
                      ? 'Generating Merged PDF...'
                      : 'Download Merged A4 PDF (${matched.length})',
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
