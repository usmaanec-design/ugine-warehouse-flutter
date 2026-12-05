import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/constants/app_colors.dart';
import '../../models/invoice.dart';
import '../../models/invoice_template_config.dart';
import '../../providers/app_settings_provider.dart';
import '../../services/invoice_pdf_service.dart';
import '../invoice_sheet_widget.dart';

class InvoicePreviewModal extends ConsumerStatefulWidget {
  final Invoice invoice;

  const InvoicePreviewModal({super.key, required this.invoice});

  static Future<void> show(BuildContext context, Invoice invoice) {
    return showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (_) => InvoicePreviewModal(invoice: invoice),
    );
  }

  @override
  ConsumerState<InvoicePreviewModal> createState() =>
      _InvoicePreviewModalState();
}

class _InvoicePreviewModalState extends ConsumerState<InvoicePreviewModal> {
  double _zoom = 1.0;
  bool _busy = false;
  bool _forceLatestTemplate = false;

  ({String label, Color bg, Color fg}) get _badgeMeta {
    switch (widget.invoice.resolvedType) {
      case 'Purchase':
        return (
          label: 'Purchase Invoice',
          bg: AppColors.blueSoft,
          fg: AppColors.infoBlue,
        );
      default:
        return (
          label: 'Sales Invoice',
          bg: AppColors.emerald50,
          fg: AppColors.accentEmerald,
        );
    }
  }

  Future<void> _handlePrint(
      InvoiceTemplateConfig cfg, String company, String account) async {
    setState(() => _busy = true);
    try {
      await InvoicePdfService.printInvoice(
        widget.invoice,
        config: cfg,
        forceLatest: _forceLatestTemplate,
        companyName: company,
        accountName: account,
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: AppColors.dangerRose,
            content: Text('Print failed: $e'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _handleDownload(
      InvoiceTemplateConfig cfg, String company, String account) async {
    setState(() => _busy = true);
    try {
      await InvoicePdfService.downloadInvoicePdf(
        widget.invoice,
        config: cfg,
        forceLatest: _forceLatestTemplate,
        companyName: company,
        accountName: account,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: AppColors.accentEmerald,
            content: Text('Invoice #${widget.invoice.invoiceNumber} PDF downloaded!'),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: AppColors.dangerRose,
            content: Text('Download failed: $e'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _handleShare(
      InvoiceTemplateConfig cfg, String company, String account) async {
    setState(() => _busy = true);
    try {
      await InvoicePdfService.shareInvoicePdf(
        widget.invoice,
        config: cfg,
        forceLatest: _forceLatestTemplate,
        companyName: company,
        accountName: account,
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: AppColors.dangerRose,
            content: Text('Share failed: $e'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final badge = _badgeMeta;
    final tplCfg = ref.watch(invoiceTemplateProvider);
    final settings = ref.watch(appSettingsProvider);
    final screenW = MediaQuery.sizeOf(context).width;
    final sheetW = tplCfg.isThermal ? 360.0 : 794.0;
    final fitScale =
        screenW < (sheetW + 66) ? ((screenW - 56) / sheetW).clamp(0.4, 1.0) : 1.0;
    final effectiveScale = fitScale * _zoom;

    final hasHistoricalTemplate = tplCfg.preserveHistoricalTemplate &&
        widget.invoice.templateId != null &&
        widget.invoice.templateId!.isNotEmpty &&
        widget.invoice.templateId != tplCfg.templateId;

    return Dialog(
      insetPadding: const EdgeInsets.all(10),
      backgroundColor: AppColors.slate100,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      clipBehavior: Clip.antiAlias,
      child: SizedBox(
        width: double.infinity,
        height: double.infinity,
        child: Column(
          children: [
            // Top bar
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
              color: Colors.white,
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 8,
                children: [
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: badge.bg,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          badge.label,
                          style: GoogleFonts.inter(
                            color: badge.fg,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      if (widget.invoice.isModified)
                        Tooltip(
                          message: widget.invoice.lastModifiedBy != null
                              ? 'Modified by ${widget.invoice.lastModifiedBy} (${widget.invoice.lastModifiedAt?.split("T").first ?? ""})'
                              : 'This invoice was edited',
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFFF7ED),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                  color: const Color(0xFFEA580C)
                                      .withValues(alpha: 0.45)),
                            ),
                            child: Text(
                              'MODIFIED',
                              style: GoogleFonts.inter(
                                color: const Color(0xFFEA580C),
                                fontSize: 10.5,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.6,
                              ),
                            ),
                          ),
                        ),
                      Text(
                        '${tplCfg.paperSize} Preview',
                        style: GoogleFonts.inter(
                          color: AppColors.textSecondary,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (hasHistoricalTemplate)
                        ActionChip(
                          avatar: Icon(
                            _forceLatestTemplate
                                ? LucideIcons.rotateCcw
                                : LucideIcons.sparkles,
                            size: 14,
                            color: AppColors.infoBlue,
                          ),
                          label: Text(
                            _forceLatestTemplate
                                ? 'Showing Latest (${tplCfg.templateId})'
                                : 'Regenerate with Latest Template',
                            style: GoogleFonts.inter(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: AppColors.infoBlue,
                            ),
                          ),
                          backgroundColor: AppColors.blueSoft,
                          side: BorderSide(
                              color: AppColors.infoBlue.withValues(alpha: 0.3)),
                          onPressed: () => setState(
                              () => _forceLatestTemplate = !_forceLatestTemplate),
                        ),
                    ],
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: 'Zoom Out',
                        onPressed: _zoom <= 0.71
                            ? null
                            : () => setState(
                                () => _zoom = (_zoom - 0.1).clamp(0.7, 1.3)),
                        icon: const Icon(LucideIcons.zoomOut, size: 18),
                      ),
                      Text(
                        '${(_zoom * 100).round()}%',
                        style: GoogleFonts.jetBrainsMono(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      IconButton(
                        tooltip: 'Zoom In',
                        onPressed: _zoom >= 1.29
                            ? null
                            : () => setState(
                                () => _zoom = (_zoom + 0.1).clamp(0.7, 1.3)),
                        icon: const Icon(LucideIcons.zoomIn, size: 18),
                      ),
                      const SizedBox(width: 6),
                      IconButton(
                        tooltip: 'Close',
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(LucideIcons.x, size: 20),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const Divider(height: 1, color: AppColors.border),

            // Scrollable Preview
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Center(
                    child: Transform.scale(
                      scale: effectiveScale,
                      alignment: Alignment.topCenter,
                      child: InvoiceSheetWidget(
                        invoice: widget.invoice,
                        forceLatestTemplate: _forceLatestTemplate,
                      ),
                    ),
                  ),
                ),
              ),
            ),

            // Bottom 3-column action bar (Print, Download PDF, Share PDF)
            Container(
              padding: const EdgeInsets.all(14),
              decoration: const BoxDecoration(
                color: Colors.white,
                border: Border(top: BorderSide(color: AppColors.border)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: _busy
                          ? null
                          : () => _handlePrint(
                              tplCfg, settings.companyName, settings.accountName),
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
                        'Print',
                        style: GoogleFonts.inter(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: _busy
                          ? null
                          : () => _handleDownload(
                              tplCfg, settings.companyName, settings.accountName),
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
                        'Download PDF',
                        style: GoogleFonts.inter(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: _busy
                          ? null
                          : () => _handleShare(
                              tplCfg, settings.companyName, settings.accountName),
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.accentEmerald,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      icon: const Icon(LucideIcons.share2, size: 18),
                      label: Text(
                        'Share PDF',
                        style: GoogleFonts.inter(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
