import 'dart:typed_data';
import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../core/utils/text_direction_utils.dart';
import '../core/utils/web_download_utils.dart';
import '../models/invoice.dart';
import '../models/invoice_template_config.dart';

class InvoicePdfService {
  InvoicePdfService._();

  static pw.Font? _arabicRegular;
  static pw.Font? _arabicBold;

  static const PdfColor _slate50 = PdfColor.fromInt(0xFFF8FAFC);
  static const PdfColor _slate100 = PdfColor.fromInt(0xFFF1F5F9);
  static const PdfColor _slate200 = PdfColor.fromInt(0xFFE2E8F0);
  static const PdfColor _slate300 = PdfColor.fromInt(0xFFCBD5E1);
  static const PdfColor _slate400 = PdfColor.fromInt(0xFF94A3B8);
  static const PdfColor _slate500 = PdfColor.fromInt(0xFF64748B);
  static const PdfColor _slate800 = PdfColor.fromInt(0xFF1E293B);
  static const PdfColor _slate900 = PdfColor.fromInt(0xFF0F172A);
  static const PdfColor _orangeBg = PdfColor.fromInt(0xFFFFF7ED);
  static const PdfColor _orangeBorder = PdfColor.fromInt(0xFFEA580C);

  static Future<({pw.Font regular, pw.Font bold})> _loadFonts() async {
    if (_arabicRegular != null && _arabicBold != null) {
      return (regular: _arabicRegular!, bold: _arabicBold!);
    }
    try {
      final regData =
          await rootBundle.load('assets/fonts/NotoSansArabic-Regular.ttf');
      final boldData =
          await rootBundle.load('assets/fonts/NotoSansArabic-Bold.ttf');
      _arabicRegular = pw.Font.ttf(regData);
      _arabicBold = pw.Font.ttf(boldData);
    } catch (_) {
      _arabicRegular = pw.Font.helvetica();
      _arabicBold = pw.Font.helveticaBold();
    }
    return (regular: _arabicRegular!, bold: _arabicBold!);
  }

  static pw.TextDirection _pdfDir(String? text) {
    return TextDirectionUtils.containsArabic(text)
        ? pw.TextDirection.rtl
        : pw.TextDirection.ltr;
  }

  static String _bannerTitleForType(String type) {
    switch (type) {
      case 'Purchase':
        return 'PURCHASE INVOICE';
      default:
        return 'WHOLESALE INVOICE';
    }
  }

  static String _partyLabelForType(String type) {
    switch (type) {
      case 'Purchase':
        return 'SUPPLIER';
      default:
        return 'CUSTOMER';
    }
  }

  static String _recordLabelForType(String type) {
    switch (type) {
      case 'Purchase':
        return 'Stock Purchase';
      default:
        return 'Sales Dispatch';
    }
  }

  static String _filePrefixForType(String type) {
    switch (type) {
      case 'Purchase':
        return 'Purchase_Invoice';
      default:
        return 'Sales_Invoice';
    }
  }

  static InvoiceTemplateConfig _resolveConfig(
    InvoiceTemplateConfig? provided,
    Invoice invoice, {
    bool forceLatest = false,
  }) {
    final base = provided ?? const InvoiceTemplateConfig();
    if (!forceLatest &&
        base.preserveHistoricalTemplate &&
        invoice.templateId != null &&
        invoice.templateId!.isNotEmpty &&
        invoice.templateId != base.templateId) {
      return InvoiceTemplateConfig.presetById(invoice.templateId!).copyWith(
        showModifiedBadge: base.showModifiedBadge,
        showLogo: base.showLogo,
      );
    }
    return base;
  }

  static void _addInvoicePages(
    pw.Document pdf,
    Invoice invoice,
    pw.Font regularFont,
    pw.Font boldFont, {
    InvoiceTemplateConfig? config,
    bool forceLatest = false,
    String companyName = 'UGINE WAREHOUSE',
    String accountName = 'Admin',
  }) {
    final cfg = _resolveConfig(config, invoice, forceLatest: forceLatest);
    final primary = PdfColor.fromInt(cfg.primaryColorValue);
    final accent = PdfColor.fromInt(cfg.accentColorValue);
    final fs = cfg.fontScale;
    final isThermal = cfg.isThermal;
    final isMinimal = cfg.templateId == 'minimal';
    final isModern = cfg.templateId == 'modern';
    final isClassic = cfg.templateId == 'classic';
    final isElegant = cfg.templateId == 'elegant';
    final isPremium = cfg.templateId == 'premium';
    final darkHeader = isModern || isPremium || isElegant;

    final type = invoice.resolvedType;
    final refLabel = invoice.vehicleType ?? 'Vehicle#';
    final refVal = (invoice.vehicleNumber != null &&
            invoice.vehicleNumber!.trim().isNotEmpty)
        ? invoice.vehicleNumber!.trim()
        : 'N/A';
    final primaryWh = invoice.items.isNotEmpty
        ? 'WH #${invoice.items.first.warehouseNumber}'
        : 'N/A';

    final pageFormat = isThermal
        ? const PdfPageFormat(80 * PdfPageFormat.mm, 297 * PdfPageFormat.mm)
        : PdfPageFormat.a4;
    final pageMargin = isThermal
        ? const pw.EdgeInsets.all(10)
        : const pw.EdgeInsets.all(24);

    final showWh = cfg.showWarehouseColumn && !isThermal;

    pdf.addPage(
      pw.MultiPage(
        pageFormat: pageFormat,
        margin: pageMargin,
        theme: pw.ThemeData.withFont(
          base: regularFont,
          bold: boldFont,
          fontFallback: [regularFont, boldFont],
        ),
        header: (context) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          children: [
            if (isMinimal)
              pw.Container(
                padding: const pw.EdgeInsets.only(bottom: 10),
                decoration: pw.BoxDecoration(
                  border: pw.Border(
                    bottom: pw.BorderSide(color: primary, width: 2),
                  ),
                ),
                child: pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text(
                          _bannerTitleForType(type),
                          style: pw.TextStyle(
                            fontSize: (isThermal ? 11 : 17) * fs,
                            fontWeight: pw.FontWeight.bold,
                            color: primary,
                          ),
                        ),
                        pw.Text(
                          companyName,
                          style: pw.TextStyle(
                            fontSize: (isThermal ? 7.5 : 9) * fs,
                            color: _slate500,
                          ),
                        ),
                      ],
                    ),
                    pw.Text(
                      '# ${invoice.invoiceNumber}',
                      style: pw.TextStyle(
                        fontSize: (isThermal ? 10 : 15) * fs,
                        fontWeight: pw.FontWeight.bold,
                        color: primary,
                      ),
                    ),
                  ],
                ),
              )
            else ...[
              pw.Container(
                padding: pw.EdgeInsets.symmetric(
                  horizontal: isThermal ? 8 : 18,
                  vertical: isThermal ? 8 : 14,
                ),
                decoration: pw.BoxDecoration(
                  color: primary,
                  borderRadius: isModern
                      ? pw.BorderRadius.circular(10)
                      : (isPremium || isElegant)
                          ? const pw.BorderRadius.only(
                              topLeft: pw.Radius.circular(8),
                              topRight: pw.Radius.circular(8),
                            )
                          : pw.BorderRadius.zero,
                ),
                child: pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: pw.CrossAxisAlignment.center,
                  children: [
                    pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text(
                          _bannerTitleForType(type),
                          style: pw.TextStyle(
                            fontSize: (isThermal ? 10 : 17) * fs,
                            fontWeight: pw.FontWeight.bold,
                            color: PdfColors.white,
                          ),
                        ),
                        if (!isThermal)
                          pw.Text(
                            companyName,
                            style: pw.TextStyle(
                              fontSize: 9 * fs,
                              color: PdfColors.white,
                            ),
                          ),
                      ],
                    ),
                    pw.Text(
                      '# ${invoice.invoiceNumber}',
                      style: pw.TextStyle(
                        fontSize: (isThermal ? 9.5 : 14.5) * fs,
                        fontWeight: pw.FontWeight.bold,
                        color: isModern ? PdfColors.white : accent,
                      ),
                    ),
                  ],
                ),
              ),
              if (isPremium || isElegant)
                pw.Container(height: 3.5, color: accent),
            ],
            pw.SizedBox(height: isThermal ? 8 : 12),
          ],
        ),
        footer: (context) => pw.Column(
          children: [
            pw.Container(height: 0.8, color: _slate200),
            pw.SizedBox(height: 6),
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text(
                  companyName,
                  style: pw.TextStyle(
                    fontSize: (isThermal ? 6.5 : 8.5) * fs,
                    color: _slate500,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
                pw.Text(
                  'Inv #${invoice.invoiceNumber} • Pg ${context.pageNumber}/${context.pagesCount}',
                  style: pw.TextStyle(
                    fontSize: (isThermal ? 6.5 : 8.5) * fs,
                    color: primary,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
              ],
            ),
          ],
        ),
        build: (context) {
          final widgets = <pw.Widget>[];

          // Meta Strip + MODIFIED Badge
          widgets.add(
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text(
                  'Date: ${invoice.saleDate}',
                  style: pw.TextStyle(
                    fontSize: (isThermal ? 7.5 : 9.5) * fs,
                    fontWeight: pw.FontWeight.bold,
                    color: _slate800,
                  ),
                ),
                pw.Text(
                  'Type: ${_recordLabelForType(type)}',
                  style: pw.TextStyle(
                    fontSize: (isThermal ? 7.5 : 9.5) * fs,
                    color: _slate500,
                  ),
                ),
                if (invoice.isModified && cfg.showModifiedBadge)
                  pw.Container(
                    padding: const pw.EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: pw.BoxDecoration(
                      color: _orangeBg,
                      borderRadius: pw.BorderRadius.circular(10),
                      border: pw.Border.all(color: _orangeBorder, width: 0.8),
                    ),
                    child: pw.Text(
                      'MODIFIED',
                      style: pw.TextStyle(
                        fontSize: (isThermal ? 6.5 : 8) * fs,
                        fontWeight: pw.FontWeight.bold,
                        color: _orangeBorder,
                      ),
                    ),
                  )
                else
                  pw.Text(
                    'Lines: ${invoice.items.length}',
                    style: pw.TextStyle(
                      fontSize: (isThermal ? 7.5 : 9.5) * fs,
                      color: _slate500,
                    ),
                  ),
              ],
            ),
          );

          widgets.add(pw.SizedBox(height: isThermal ? 8 : 14));

          // Vendor & Customer Block
          if (isThermal) {
            widgets.add(
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    _partyLabelForType(type),
                    style: pw.TextStyle(
                      fontSize: 7.5 * fs,
                      fontWeight: pw.FontWeight.bold,
                      color: primary,
                    ),
                  ),
                  pw.Directionality(
                    textDirection: _pdfDir(invoice.customerName),
                    child: pw.Text(
                      invoice.customerName.isEmpty
                          ? 'N/A'
                          : invoice.customerName,
                      style: pw.TextStyle(
                        fontSize: 9.5 * fs,
                        fontWeight: pw.FontWeight.bold,
                        color: _slate900,
                      ),
                    ),
                  ),
                  pw.Text(
                    '$refLabel: $refVal',
                    style: pw.TextStyle(
                      fontSize: 7.5 * fs,
                      fontWeight: pw.FontWeight.bold,
                      color: accent,
                    ),
                  ),
                ],
              ),
            );
          } else {
            widgets.add(
              pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Expanded(
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text(
                          'VENDOR / WAREHOUSE',
                          style: pw.TextStyle(
                            fontSize: 8.5 * fs,
                            fontWeight: pw.FontWeight.bold,
                            color: primary,
                          ),
                        ),
                        pw.SizedBox(height: 3),
                        pw.Text(
                          companyName,
                          style: pw.TextStyle(
                            fontSize: 12.5 * fs,
                            fontWeight: pw.FontWeight.bold,
                            color: _slate900,
                          ),
                        ),
                        pw.Text(
                          cfg.headerSubtitle,
                          style: pw.TextStyle(
                            fontSize: 8.5 * fs,
                            color: _slate500,
                          ),
                        ),
                        pw.Text(
                          'Managed by: $accountName',
                          style: pw.TextStyle(
                            fontSize: 8.5 * fs,
                            color: _slate500,
                          ),
                        ),
                      ],
                    ),
                  ),
                  pw.SizedBox(width: 18),
                  pw.Expanded(
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text(
                          _partyLabelForType(type),
                          style: pw.TextStyle(
                            fontSize: 8.5 * fs,
                            fontWeight: pw.FontWeight.bold,
                            color: primary,
                          ),
                        ),
                        pw.SizedBox(height: 3),
                        pw.Directionality(
                          textDirection: _pdfDir(invoice.customerName),
                          child: pw.Text(
                            invoice.customerName.isEmpty
                                ? 'N/A'
                                : invoice.customerName,
                            style: pw.TextStyle(
                              fontSize: 12.5 * fs,
                              fontWeight: pw.FontWeight.bold,
                              color: _slate900,
                            ),
                          ),
                        ),
                        pw.SizedBox(height: 3),
                        pw.Text(
                          '$refLabel: $refVal',
                          style: pw.TextStyle(
                            fontSize: 9.5 * fs,
                            fontWeight: pw.FontWeight.bold,
                            color: accent,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          }

          if (cfg.showReferenceBlock) {
            widgets.add(pw.SizedBox(height: isThermal ? 6 : 12));
            widgets.add(
              pw.Container(
                padding: pw.EdgeInsets.symmetric(
                  horizontal: isThermal ? 6 : 10,
                  vertical: isThermal ? 4 : 6,
                ),
                decoration: pw.BoxDecoration(
                  color: _slate50,
                  borderRadius: pw.BorderRadius.circular(4),
                  border: pw.Border.all(color: _slate200, width: 0.7),
                ),
                child: pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Text(
                      'Ref: $refLabel $refVal',
                      style: pw.TextStyle(
                        fontSize: (isThermal ? 7 : 8.5) * fs,
                        fontWeight: pw.FontWeight.bold,
                        color: _slate800,
                      ),
                    ),
                    pw.Text(
                      'Primary WH: $primaryWh',
                      style: pw.TextStyle(
                        fontSize: (isThermal ? 7 : 8.5) * fs,
                        fontWeight: pw.FontWeight.bold,
                        color: _slate800,
                      ),
                    ),
                  ],
                ),
              ),
            );
          }

          widgets.add(pw.SizedBox(height: isThermal ? 8 : 14));

          // Items Table
          final headerBg = darkHeader
              ? primary
              : isMinimal
                  ? PdfColors.white
                  : _slate100;
          final headerFg = darkHeader ? PdfColors.white : primary;

          final tableRows = <pw.TableRow>[
            pw.TableRow(
              decoration: pw.BoxDecoration(
                color: headerBg,
                border: pw.Border(
                  top: pw.BorderSide(color: primary, width: 1.4),
                  bottom: pw.BorderSide(color: primary, width: 1.2),
                ),
              ),
              repeat: true,
              children: [
                _headerCell(cfg.colSrLabel,
                    align: pw.Alignment.center,
                    color: headerFg,
                    fs: (isThermal ? 7 : 8.5) * fs),
                _headerCell(cfg.colModelLabel,
                    align: pw.Alignment.centerLeft,
                    color: headerFg,
                    fs: (isThermal ? 7 : 8.5) * fs),
                _headerCell(cfg.colDescLabel,
                    align: pw.Alignment.centerLeft,
                    color: headerFg,
                    fs: (isThermal ? 7 : 8.5) * fs),
                if (showWh)
                  _headerCell(cfg.colWhLabel,
                      align: pw.Alignment.center,
                      color: headerFg,
                      fs: 8.5 * fs),
                _headerCell(cfg.colQtyLabel,
                    align: pw.Alignment.centerRight,
                    color: headerFg,
                    fs: (isThermal ? 7 : 8.5) * fs),
              ],
            ),
          ];

          for (var i = 0; i < invoice.items.length; i++) {
            final item = invoice.items[i];
            final desc = item.itemName.trim().isNotEmpty
                ? item.itemName.trim()
                : item.modelNumber;
            final rowBg =
                (isModern && i.isOdd) ? _slate50 : PdfColors.white;

            tableRows.add(
              pw.TableRow(
                decoration: pw.BoxDecoration(
                  color: rowBg,
                  border: const pw.Border(
                    bottom: pw.BorderSide(color: _slate200, width: 0.7),
                  ),
                ),
                children: [
                  pw.Container(
                    padding: pw.EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: isThermal ? 4 : 7.5,
                    ),
                    alignment: pw.Alignment.center,
                    child: pw.Text(
                      '${i + 1}',
                      style: pw.TextStyle(
                        fontSize: (isThermal ? 7 : 9) * fs,
                        color: _slate400,
                      ),
                    ),
                  ),
                  pw.Container(
                    padding: pw.EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: isThermal ? 4 : 7.5,
                    ),
                    alignment: pw.Alignment.centerLeft,
                    child: pw.Text(
                      item.modelNumber,
                      style: pw.TextStyle(
                        fontSize: (isThermal ? 7 : 9) * fs,
                        fontWeight: pw.FontWeight.bold,
                        color: _slate900,
                      ),
                    ),
                  ),
                  pw.Container(
                    padding: pw.EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: isThermal ? 4 : 7.5,
                    ),
                    alignment: TextDirectionUtils.containsArabic(desc)
                        ? pw.Alignment.centerRight
                        : pw.Alignment.centerLeft,
                    child: pw.Directionality(
                      textDirection: _pdfDir(desc),
                      child: pw.Text(
                        desc,
                        style: pw.TextStyle(
                          fontSize: (isThermal ? 7 : 9) * fs,
                          fontWeight: pw.FontWeight.bold,
                          color: _slate800,
                        ),
                      ),
                    ),
                  ),
                  if (showWh)
                    pw.Container(
                      padding: const pw.EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 7.5,
                      ),
                      alignment: pw.Alignment.center,
                      child: pw.Text(
                        'WH #${item.warehouseNumber}',
                        style: pw.TextStyle(
                          fontSize: 8.5 * fs,
                          color: _slate500,
                        ),
                      ),
                    ),
                  pw.Container(
                    padding: pw.EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: isThermal ? 4 : 7.5,
                    ),
                    alignment: pw.Alignment.centerRight,
                    child: pw.Text(
                      '${item.quantity}',
                      style: pw.TextStyle(
                        fontSize: (isThermal ? 7.5 : 9.5) * fs,
                        fontWeight: pw.FontWeight.bold,
                        color: _slate900,
                      ),
                    ),
                  ),
                ],
              ),
            );
          }

          final colWidths = <int, pw.TableColumnWidth>{
            0: pw.FlexColumnWidth(isThermal ? 10 : 8),
            1: pw.FlexColumnWidth(isThermal ? 32 : 22),
            2: pw.FlexColumnWidth(showWh ? 42 : 56),
            if (showWh) 3: const pw.FlexColumnWidth(14),
            if (showWh) 4: const pw.FlexColumnWidth(14) else 3: const pw.FlexColumnWidth(16),
          };

          widgets.add(
            pw.Container(
              decoration: isClassic
                  ? pw.BoxDecoration(
                      border: pw.Border.all(color: primary, width: 1.0),
                    )
                  : null,
              child: pw.Table(
                columnWidths: colWidths,
                children: tableRows,
              ),
            ),
          );

          widgets.add(pw.SizedBox(height: isThermal ? 10 : 16));

          // Summary Total Block
          widgets.add(
            pw.Align(
              alignment:
                  isThermal ? pw.Alignment.center : pw.Alignment.centerRight,
              child: pw.Container(
                width: isThermal ? double.infinity : 210,
                padding: const pw.EdgeInsets.symmetric(vertical: 7),
                decoration: pw.BoxDecoration(
                  border: pw.Border(
                    top: pw.BorderSide(color: primary, width: 1.4),
                    bottom: pw.BorderSide(color: primary, width: 2.0),
                  ),
                ),
                child: pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Text(
                      'TOTAL QUANTITY',
                      style: pw.TextStyle(
                        fontSize: (isThermal ? 8.5 : 10.5) * fs,
                        fontWeight: pw.FontWeight.bold,
                        color: primary,
                      ),
                    ),
                    pw.Text(
                      '${invoice.totalQuantity} PCS',
                      style: pw.TextStyle(
                        fontSize: (isThermal ? 9.5 : 12.5) * fs,
                        fontWeight: pw.FontWeight.bold,
                        color: accent,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );

          // Signatures
          if (cfg.showSignatures && !isThermal) {
            widgets.add(pw.SizedBox(height: 32));
            widgets.add(
              pw.Row(
                children: [
                  _pdfSigSlot('Prepared By', fs),
                  pw.SizedBox(width: 24),
                  _pdfSigSlot('Warehouse Supervisor', fs),
                  pw.SizedBox(width: 24),
                  _pdfSigSlot('Receiver Signature', fs),
                ],
              ),
            );
          }

          // Notes & Footer Terms
          if (cfg.showNotes) {
            widgets.add(pw.SizedBox(height: isThermal ? 10 : 20));
            widgets.add(
              pw.Text(
                'NOTES & TERMS',
                style: pw.TextStyle(
                  fontSize: (isThermal ? 7 : 8.5) * fs,
                  fontWeight: pw.FontWeight.bold,
                  color: primary,
                ),
              ),
            );
            widgets.add(pw.SizedBox(height: 3));
            final noteBody =
                (invoice.notes != null && invoice.notes!.trim().isNotEmpty)
                    ? '${invoice.notes!.trim()}\n${cfg.footerText}'
                    : cfg.footerText;
            widgets.add(
              pw.Directionality(
                textDirection: _pdfDir(noteBody),
                child: pw.Text(
                  noteBody,
                  style: pw.TextStyle(
                    fontSize: (isThermal ? 7 : 8.5) * fs,
                    color: _slate500,
                  ),
                ),
              ),
            );
          }

          return widgets;
        },
      ),
    );
  }

  static pw.Widget _pdfSigSlot(String label, double fs) {
    return pw.Expanded(
      child: pw.Column(
        children: [
          pw.Container(height: 0.8, color: _slate300),
          pw.SizedBox(height: 5),
          pw.Text(
            label,
            style: pw.TextStyle(
              fontSize: 8.5 * fs,
              fontWeight: pw.FontWeight.bold,
              color: _slate500,
            ),
          ),
        ],
      ),
    );
  }

  static pw.Widget _headerCell(
    String label, {
    required pw.Alignment align,
    required PdfColor color,
    required double fs,
  }) {
    return pw.Container(
      padding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 7.5),
      alignment: align,
      child: pw.Text(
        label,
        style: pw.TextStyle(
          color: color,
          fontSize: fs,
          fontWeight: pw.FontWeight.bold,
          letterSpacing: 0.3,
        ),
      ),
    );
  }

  static Future<Uint8List> buildInvoicePdf(
    Invoice invoice, {
    InvoiceTemplateConfig? config,
    bool forceLatest = false,
    String companyName = 'UGINE WAREHOUSE',
    String accountName = 'Admin',
  }) async {
    final fonts = await _loadFonts();
    final pdf = pw.Document();
    _addInvoicePages(
      pdf,
      invoice,
      fonts.regular,
      fonts.bold,
      config: config,
      forceLatest: forceLatest,
      companyName: companyName,
      accountName: accountName,
    );
    return pdf.save();
  }

  /// Builds the exact Landscape A4 "COMPLETE WAREHOUSE INVOICES REPORT" table PDF
  /// matching the user's 9-column Bulk Invoice template (#, INVOICE #, DATE, TYPE,
  /// PARTY / CUSTOMER, VEHICLE / REF, ITEMS SUMMARY, QTY, NOTES).
  static Future<Uint8List> _buildCompleteReportPdf({
    required List<Invoice> invoices,
    required String title,
    required String filterLabel,
    String companyName = 'UGINE WAREHOUSE',
    void Function(int current, int total)? onProgress,
  }) async {
    final fonts = await _loadFonts();
    final pdf = pw.Document();
    final totalPcs = invoices.fold<int>(0, (s, i) => s + i.totalQuantity);
    final now = DateTime.now();
    final generatedDate =
        '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';

    const salesPillBg = PdfColor.fromInt(0xFFDCFCE7);
    const salesPillFg = PdfColor.fromInt(0xFF15803D);
    const purPillBg = PdfColor.fromInt(0xFFDBEAFE);
    const purPillFg = PdfColor.fromInt(0xFF1D4ED8);
    const chipBg = PdfColor.fromInt(0xFFF1F5F9);

    final tableRows = <pw.TableRow>[
      pw.TableRow(
        decoration: const pw.BoxDecoration(
          color: _slate50,
          border: pw.Border(
            top: pw.BorderSide(color: _slate300, width: 0.8),
            bottom: pw.BorderSide(color: _slate300, width: 1.0),
          ),
        ),
        repeat: true,
        children: [
          _reportTh('#', align: pw.Alignment.centerLeft),
          _reportTh('INVOICE #', align: pw.Alignment.centerLeft),
          _reportTh('DATE', align: pw.Alignment.centerLeft),
          _reportTh('TYPE', align: pw.Alignment.centerLeft),
          _reportTh('PARTY / CUSTOMER', align: pw.Alignment.centerLeft),
          _reportTh('VEHICLE / REF', align: pw.Alignment.centerLeft),
          _reportTh('ITEMS SUMMARY', align: pw.Alignment.centerLeft),
          _reportTh('QTY', align: pw.Alignment.centerRight),
          _reportTh('NOTES', align: pw.Alignment.centerLeft),
        ],
      ),
    ];

    for (var i = 0; i < invoices.length; i++) {
      final inv = invoices[i];
      final isPurchase = inv.resolvedType == 'Purchase';
      final typeLabel = isPurchase ? 'Purchase' : 'Sales';
      final refParts = <String>[
        if (inv.vehicleNumber != null && inv.vehicleNumber!.trim().isNotEmpty)
          inv.vehicleNumber!.trim(),
        if (inv.vehicleNumber != null &&
            inv.vehicleNumber!.trim().isNotEmpty &&
            inv.vehicleType != null &&
            inv.vehicleType!.trim().isNotEmpty)
          inv.vehicleType!.trim().toUpperCase(),
      ];
      final refText = refParts.isEmpty ? '—' : refParts.join(' ');
      final noteText = (inv.notes != null && inv.notes!.trim().isNotEmpty)
          ? inv.notes!.trim()
          : '—';

      tableRows.add(
        pw.TableRow(
          decoration: const pw.BoxDecoration(
            border: pw.Border(
              bottom: pw.BorderSide(color: _slate200, width: 0.7),
            ),
          ),
          children: [
            pw.Padding(
              padding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 7),
              child: pw.Text(
                '${i + 1}',
                style: const pw.TextStyle(fontSize: 8.5, color: _slate500),
              ),
            ),
            pw.Padding(
              padding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 7),
              child: pw.Text(
                inv.isModified
                    ? '${inv.invoiceNumber}\n[MODIFIED]'
                    : inv.invoiceNumber,
                style: pw.TextStyle(
                  fontSize: 8.5,
                  fontWeight: pw.FontWeight.bold,
                  color: _slate900,
                ),
              ),
            ),
            pw.Padding(
              padding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 7),
              child: pw.Text(
                inv.saleDate,
                style: const pw.TextStyle(fontSize: 8.5, color: _slate800),
              ),
            ),
            pw.Padding(
              padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 7),
              child: pw.Container(
                padding:
                    const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
                decoration: pw.BoxDecoration(
                  color: isPurchase ? purPillBg : salesPillBg,
                  borderRadius: pw.BorderRadius.circular(4),
                ),
                child: pw.Text(
                  typeLabel,
                  style: pw.TextStyle(
                    fontSize: 7.5,
                    fontWeight: pw.FontWeight.bold,
                    color: isPurchase ? purPillFg : salesPillFg,
                  ),
                ),
              ),
            ),
            pw.Padding(
              padding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 7),
              child: pw.Directionality(
                textDirection: _pdfDir(inv.customerName),
                child: pw.Text(
                  inv.customerName.isEmpty ? 'N/A' : inv.customerName,
                  style: pw.TextStyle(
                    fontSize: 8.5,
                    fontWeight: pw.FontWeight.bold,
                    color: _slate900,
                  ),
                ),
              ),
            ),
            pw.Padding(
              padding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 7),
              child: pw.Text(
                refText,
                style: const pw.TextStyle(fontSize: 8, color: _slate800),
              ),
            ),
            pw.Padding(
              padding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 6),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  for (final line in inv.items)
                    pw.Container(
                      margin: const pw.EdgeInsets.only(bottom: 2.5),
                      padding: const pw.EdgeInsets.symmetric(
                          horizontal: 5, vertical: 2),
                      decoration: pw.BoxDecoration(
                        color: chipBg,
                        borderRadius: pw.BorderRadius.circular(4),
                      ),
                      child: pw.Text(
                        '${line.modelNumber}x${line.quantity}',
                        style: pw.TextStyle(
                          fontSize: 7.5,
                          fontWeight: pw.FontWeight.bold,
                          color: _slate800,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            pw.Padding(
              padding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 7),
              child: pw.Align(
                alignment: pw.Alignment.centerRight,
                child: pw.Text(
                  '${inv.totalQuantity}',
                  style: pw.TextStyle(
                    fontSize: 9,
                    fontWeight: pw.FontWeight.bold,
                    color: _slate900,
                  ),
                ),
              ),
            ),
            pw.Padding(
              padding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 7),
              child: pw.Directionality(
                textDirection: _pdfDir(noteText),
                child: pw.Text(
                  noteText.length > 48
                      ? '${noteText.substring(0, 48)}...'
                      : noteText,
                  style: const pw.TextStyle(fontSize: 8, color: _slate500),
                ),
              ),
            ),
          ],
        ),
      );

      onProgress?.call(i + 1, invoices.length);
      if (i % 15 == 0) {
        await Future<void>.delayed(Duration.zero);
      }
    }

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4.landscape,
        margin: const pw.EdgeInsets.symmetric(horizontal: 24, vertical: 22),
        theme: pw.ThemeData.withFont(
          base: fonts.regular,
          bold: fonts.bold,
          fontFallback: [fonts.regular, fonts.bold],
        ),
        header: (context) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          children: [
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      companyName.toUpperCase(),
                      style: pw.TextStyle(
                        fontSize: 19,
                        fontWeight: pw.FontWeight.bold,
                        color: _slate900,
                        letterSpacing: 0.4,
                      ),
                    ),
                    pw.SizedBox(height: 2),
                    pw.Text(
                      'Inventory & Logistics Management System',
                      style: const pw.TextStyle(
                        fontSize: 9,
                        color: _slate500,
                      ),
                    ),
                  ],
                ),
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.end,
                  children: [
                    pw.Text(
                      title.toUpperCase(),
                      style: pw.TextStyle(
                        fontSize: 11,
                        fontWeight: pw.FontWeight.bold,
                        color: _slate900,
                        letterSpacing: 0.4,
                      ),
                    ),
                    pw.SizedBox(height: 2),
                    pw.Text(
                      'Generated: $generatedDate',
                      style: const pw.TextStyle(
                        fontSize: 8.5,
                        color: _slate500,
                      ),
                    ),
                  ],
                ),
              ],
            ),
            pw.SizedBox(height: 10),
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text(
                  'Filter: $filterLabel',
                  style: pw.TextStyle(
                    fontSize: 9,
                    fontWeight: pw.FontWeight.bold,
                    color: _slate800,
                  ),
                ),
                pw.Text(
                  'Total Records: ${invoices.length} Invoices   |   Total Quantity: $totalPcs PCS',
                  style: pw.TextStyle(
                    fontSize: 9,
                    fontWeight: pw.FontWeight.bold,
                    color: _slate900,
                  ),
                ),
              ],
            ),
            pw.SizedBox(height: 6),
            pw.Container(height: 1.8, color: _slate900),
            pw.SizedBox(height: 10),
          ],
        ),
        footer: (context) => pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text(
              'Ugine Warehouse Tracker',
              style: const pw.TextStyle(fontSize: 8, color: _slate500),
            ),
            pw.Text(
              'Page ${context.pageNumber} of ${context.pagesCount}',
              style: pw.TextStyle(
                fontSize: 8,
                fontWeight: pw.FontWeight.bold,
                color: _slate800,
              ),
            ),
          ],
        ),
        build: (context) => [
          pw.Table(
            columnWidths: const {
              0: pw.FlexColumnWidth(4), // #
              1: pw.FlexColumnWidth(9), // INVOICE #
              2: pw.FlexColumnWidth(9.5), // DATE
              3: pw.FlexColumnWidth(7), // TYPE
              4: pw.FlexColumnWidth(17), // PARTY / CUSTOMER
              5: pw.FlexColumnWidth(12), // VEHICLE / REF
              6: pw.FlexColumnWidth(19), // ITEMS SUMMARY
              7: pw.FlexColumnWidth(6.5), // QTY
              8: pw.FlexColumnWidth(16), // NOTES
            },
            children: tableRows,
          ),
        ],
      ),
    );

    return pdf.save();
  }

  static pw.Widget _reportTh(String label, {required pw.Alignment align}) {
    return pw.Container(
      padding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 7),
      alignment: align,
      child: pw.Text(
        label,
        style: pw.TextStyle(
          fontSize: 8,
          fontWeight: pw.FontWeight.bold,
          color: _slate800,
          letterSpacing: 0.3,
        ),
      ),
    );
  }

  static Future<Uint8List> buildBulkInvoicesPdf(
    List<Invoice> invoices, {
    InvoiceTemplateConfig? config,
    String companyName = 'UGINE WAREHOUSE',
    String accountName = 'Admin',
    String periodLabel = 'All Records',
    void Function(int current, int total)? onProgress,
  }) async {
    return _buildCompleteReportPdf(
      invoices: invoices,
      title: 'COMPLETE WAREHOUSE INVOICES REPORT',
      filterLabel: periodLabel,
      companyName: companyName,
      onProgress: onProgress,
    );
  }

  static Future<void> printInvoice(
    Invoice invoice, {
    InvoiceTemplateConfig? config,
    bool forceLatest = false,
    String companyName = 'UGINE WAREHOUSE',
    String accountName = 'Admin',
  }) async {
    final bytes = await buildInvoicePdf(
      invoice,
      config: config,
      forceLatest: forceLatest,
      companyName: companyName,
      accountName: accountName,
    );
    await Printing.layoutPdf(
      name:
          '${_filePrefixForType(invoice.resolvedType)}_${invoice.invoiceNumber}',
      onLayout: (_) async => bytes,
    );
  }

  static Future<void> printMultipleInvoices(
    List<Invoice> invoices, {
    InvoiceTemplateConfig? config,
    String companyName = 'UGINE WAREHOUSE',
    String accountName = 'Admin',
  }) async {
    if (invoices.isEmpty) return;
    final bytes = await buildBulkInvoicesPdf(
      invoices,
      config: config,
      companyName: companyName,
      accountName: accountName,
      periodLabel: 'Selected (${invoices.length})',
    );
    await Printing.layoutPdf(
      name: 'Ugine_Invoices_${invoices.length}',
      onLayout: (_) async => bytes,
    );
  }

  static Future<void> downloadInvoicePdf(
    Invoice invoice, {
    InvoiceTemplateConfig? config,
    bool forceLatest = false,
    String companyName = 'UGINE WAREHOUSE',
    String accountName = 'Admin',
  }) async {
    final bytes = await buildInvoicePdf(
      invoice,
      config: config,
      forceLatest: forceLatest,
      companyName: companyName,
      accountName: accountName,
    );
    final filename =
        '${_filePrefixForType(invoice.resolvedType)}_${invoice.invoiceNumber}.pdf';
    await downloadBytesFile(
      bytes: bytes,
      filename: filename,
      mimeType: 'application/pdf',
    );
  }

  static Future<void> shareInvoicePdf(
    Invoice invoice, {
    InvoiceTemplateConfig? config,
    bool forceLatest = false,
    String companyName = 'UGINE WAREHOUSE',
    String accountName = 'Admin',
  }) async {
    final bytes = await buildInvoicePdf(
      invoice,
      config: config,
      forceLatest: forceLatest,
      companyName: companyName,
      accountName: accountName,
    );
    final filename =
        '${_filePrefixForType(invoice.resolvedType)}_${invoice.invoiceNumber}.pdf';
    await Printing.sharePdf(bytes: bytes, filename: filename);
  }

  static Future<void> downloadBulkInvoicesPdf({
    required List<Invoice> invoices,
    required String periodLabel,
    InvoiceTemplateConfig? config,
    String companyName = 'UGINE WAREHOUSE',
    String accountName = 'Admin',
    void Function(int current, int total)? onProgress,
  }) async {
    final bytes = await buildBulkInvoicesPdf(
      invoices,
      config: config,
      companyName: companyName,
      accountName: accountName,
      periodLabel: periodLabel,
      onProgress: onProgress,
    );
    final safePeriod = periodLabel.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
    await downloadBytesFile(
      bytes: bytes,
      filename: 'Invoices_Export_$safePeriod.pdf',
      mimeType: 'application/pdf',
    );
  }

  static Future<void> printWarehouseReport({
    required String title,
    required String periodLabel,
    required List<Invoice> invoices,
    InvoiceTemplateConfig? config,
  }) async {
    final bytes = await _buildCompleteReportPdf(
      invoices: invoices,
      title: 'COMPLETE WAREHOUSE INVOICES REPORT',
      filterLabel: '$title • $periodLabel',
    );
    await Printing.layoutPdf(
      name: 'Ugine_Warehouse_Report',
      onLayout: (_) async => bytes,
    );
  }
}
