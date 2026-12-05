import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import '../core/utils/text_direction_utils.dart';
import '../models/invoice.dart';
import '../models/invoice_template_config.dart';
import '../providers/app_settings_provider.dart';

/// Centralized Invoice Renderer supporting all 6 templates (Corporate, Modern,
/// Minimal, Classic, Elegant, Premium), A4 & Thermal 80mm paper sizes, Arabic RTL,
/// custom columns/sections, and the MODIFIED badge.
class InvoiceSheetWidget extends ConsumerWidget {
  final Invoice invoice;
  final InvoiceTemplateConfig? overrideConfig;
  final bool forceLatestTemplate;

  const InvoiceSheetWidget({
    super.key,
    required this.invoice,
    this.overrideConfig,
    this.forceLatestTemplate = false,
  });

  static const Color _textDark = Color(0xFF1E293B);
  static const Color _textMuted = Color(0xFF64748B);
  static const Color _hairline = Color(0xFFE2E8F0);

  String get _bannerTitle {
    switch (invoice.resolvedType) {
      case 'Purchase':
        return 'PURCHASE INVOICE';
      default:
        return 'WHOLESALE INVOICE';
    }
  }

  String get _partyHeader {
    switch (invoice.resolvedType) {
      case 'Purchase':
        return 'SUPPLIER';
      default:
        return 'CUSTOMER';
    }
  }

  String get _recordTypeLabel {
    switch (invoice.resolvedType) {
      case 'Purchase':
        return 'Stock Purchase';
      default:
        return 'Sales Dispatch';
    }
  }

  InvoiceTemplateConfig _resolveConfig(InvoiceTemplateConfig globalCfg) {
    if (overrideConfig != null) return overrideConfig!;
    if (!forceLatestTemplate &&
        globalCfg.preserveHistoricalTemplate &&
        invoice.templateId != null &&
        invoice.templateId!.isNotEmpty &&
        invoice.templateId != globalCfg.templateId) {
      return InvoiceTemplateConfig.presetById(invoice.templateId!).copyWith(
        showModifiedBadge: globalCfg.showModifiedBadge,
        showLogo: globalCfg.showLogo,
      );
    }
    return globalCfg;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(appSettingsProvider);
    final globalCfg = ref.watch(invoiceTemplateProvider);
    final cfg = _resolveConfig(globalCfg);

    final primary = cfg.primaryColor;
    final accent = cfg.accentColor;
    final fs = cfg.fontScale;
    final isThermal = cfg.isThermal;
    final styleId = cfg.templateId;

    final refType = invoice.vehicleType ?? 'Vehicle#';
    final refVal = (invoice.vehicleNumber != null &&
            invoice.vehicleNumber!.trim().isNotEmpty)
        ? invoice.vehicleNumber!.trim()
        : 'N/A';
    final primaryWh = invoice.items.isNotEmpty
        ? 'WH #${invoice.items.first.warehouseNumber}'
        : 'N/A';

    final fillerRows =
        (!isThermal && invoice.items.length < 5) ? (5 - invoice.items.length) : 0;

    final isClassic = styleId == 'classic';
    final isModern = styleId == 'modern';
    final isMinimal = styleId == 'minimal';
    final isElegant = styleId == 'elegant';
    final isPremium = styleId == 'premium';

    final sheetWidth = isThermal ? 360.0 : 794.0;
    final sheetPad = isThermal ? 18.0 : 40.0;

    return Container(
      width: sheetWidth,
      constraints: BoxConstraints(minHeight: isThermal ? 420 : 1040),
      padding: EdgeInsets.all(sheetPad),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(isModern ? 16 : 8),
        border: isClassic
            ? Border.all(color: primary, width: 2.2)
            : Border.all(color: _hairline, width: 1),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.14),
            blurRadius: 28,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Container(
        padding: isClassic ? const EdgeInsets.all(14) : EdgeInsets.zero,
        decoration: isClassic
            ? BoxDecoration(
                border: Border.all(color: primary.withValues(alpha: 0.4), width: 1),
              )
            : null,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            // 1. Template-styled Header
            _buildHeader(
              cfg: cfg,
              companyName: settings.companyName,
              primary: primary,
              accent: accent,
              fs: fs,
              isThermal: isThermal,
              isMinimal: isMinimal,
              isModern: isModern,
              isElegant: isElegant,
              isPremium: isPremium,
            ),

            SizedBox(height: isThermal ? 12 : 20),

            // 2. Meta Dates & Record Row (+ MODIFIED badge if applicable)
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 6,
              children: [
                _metaPair('Date:', invoice.saleDate, fs),
                _metaPair('Type:', _recordTypeLabel, fs),
                _metaPair('Lines:', '${invoice.items.length}', fs),
                if (invoice.isModified && cfg.showModifiedBadge)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFF7ED),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: const Color(0xFFEA580C).withValues(alpha: 0.55),
                      ),
                    ),
                    child: Text(
                      'MODIFIED',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 10 * fs,
                        fontWeight: FontWeight.w900,
                        color: const Color(0xFFEA580C),
                        letterSpacing: 0.8,
                      ),
                    ),
                  ),
              ],
            ),

            SizedBox(height: isThermal ? 14 : 22),

            // 3. Vendor & Customer Block
            if (isThermal)
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _partyBox(
                    title: _partyHeader,
                    name: invoice.customerName.isEmpty
                        ? 'N/A'
                        : invoice.customerName,
                    sub: '$refType: $refVal',
                    primary: primary,
                    accent: accent,
                    fs: fs,
                    tinted: isModern || isPremium,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    '${settings.companyName} • ${settings.accountName}',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 11 * fs,
                      color: _textMuted,
                    ),
                  ),
                ],
              )
            else
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: _vendorBox(
                      companyName: settings.companyName,
                      subtitle: cfg.headerSubtitle,
                      accountName: settings.accountName,
                      primary: primary,
                      fs: fs,
                      tinted: isModern || isPremium,
                    ),
                  ),
                  const SizedBox(width: 24),
                  Expanded(
                    child: _partyBox(
                      title: _partyHeader,
                      name: invoice.customerName.isEmpty
                          ? 'N/A'
                          : invoice.customerName,
                      sub: '$refType: $refVal',
                      primary: primary,
                      accent: accent,
                      fs: fs,
                      tinted: isModern || isPremium,
                    ),
                  ),
                ],
              ),

            if (cfg.showReferenceBlock) ...[
              SizedBox(height: isThermal ? 10 : 18),
              Container(
                padding: EdgeInsets.symmetric(
                  horizontal: isThermal ? 8 : 14,
                  vertical: isThermal ? 6 : 9,
                ),
                decoration: BoxDecoration(
                  color: primary.withValues(alpha: 0.05),
                  borderRadius: BorderRadius.circular(isModern ? 10 : 4),
                  border: Border.all(color: primary.withValues(alpha: 0.14)),
                ),
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  spacing: 12,
                  runSpacing: 4,
                  children: [
                    _metaPair('Ref Type:', refType, fs),
                    _metaPair('Dispatch Ref:', refVal, fs),
                    _metaPair('Primary WH:', primaryWh, fs),
                  ],
                ),
              ),
            ],

            SizedBox(height: isThermal ? 14 : 22),

            // 4. Line-Items Table
            _buildItemsTable(
              cfg: cfg,
              primary: primary,
              accent: accent,
              fs: fs,
              isThermal: isThermal,
              isMinimal: isMinimal,
              isModern: isModern,
              isClassic: isClassic,
              fillerRows: fillerRows,
            ),

            SizedBox(height: isThermal ? 14 : 24),

            // 5. Summary Total Block
            Align(
              alignment:
                  isThermal ? Alignment.center : Alignment.centerRight,
              child: Container(
                width: isThermal ? double.infinity : 290,
                padding: isPremium || isModern
                    ? const EdgeInsets.all(14)
                    : EdgeInsets.zero,
                decoration: isPremium || isModern
                    ? BoxDecoration(
                        color: primary.withValues(alpha: 0.06),
                        borderRadius: BorderRadius.circular(10),
                        border:
                            Border.all(color: primary.withValues(alpha: 0.2)),
                      )
                    : null,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _summaryRow(
                        'Total Line Items:', '${invoice.items.length}', fs),
                    const SizedBox(height: 5),
                    _summaryRow('Dispatch Reference:', refVal, fs),
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(vertical: 9),
                      decoration: BoxDecoration(
                        border: Border(
                          top: BorderSide(color: primary, width: 1.5),
                          bottom: BorderSide(color: primary, width: 2.2),
                        ),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'TOTAL QUANTITY',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: (isThermal ? 12 : 13.5) * fs,
                              fontWeight: FontWeight.w900,
                              color: primary,
                              letterSpacing: 0.5,
                            ),
                          ),
                          Text(
                            '${invoice.totalQuantity} PCS',
                            style: GoogleFonts.jetBrainsMono(
                              fontSize: (isThermal ? 14 : 16.5) * fs,
                              fontWeight: FontWeight.w900,
                              color: accent,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // 6. Signature Strip
            if (cfg.showSignatures && !isThermal) ...[
              const SizedBox(height: 40),
              Row(
                children: [
                  _sigLine('Prepared By', fs),
                  const SizedBox(width: 24),
                  _sigLine('Warehouse Supervisor', fs),
                  const SizedBox(width: 24),
                  _sigLine('Receiver Signature', fs),
                ],
              ),
            ],

            // 7. Bottom Notes & Footer Terms
            if (cfg.showNotes) ...[
              SizedBox(height: isThermal ? 16 : 28),
              Text(
                'NOTES & TERMS',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 10.5 * fs,
                  fontWeight: FontWeight.w800,
                  color: primary,
                  letterSpacing: 0.8,
                ),
              ),
              const SizedBox(height: 5),
              AutoDirText(
                (invoice.notes != null && invoice.notes!.trim().isNotEmpty)
                    ? '${invoice.notes!.trim()}\n${cfg.footerText}'
                    : cfg.footerText,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: (isThermal ? 10.5 : 11.5) * fs,
                  color: _textMuted,
                  height: 1.45,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildHeader({
    required InvoiceTemplateConfig cfg,
    required String companyName,
    required Color primary,
    required Color accent,
    required double fs,
    required bool isThermal,
    required bool isMinimal,
    required bool isModern,
    required bool isElegant,
    required bool isPremium,
  }) {
    final logoWidget = cfg.showLogo
        ? ClipOval(
            child: Image.asset(
              'assets/images/app-icon.png',
              width: isThermal ? 32 : 42,
              height: isThermal ? 32 : 42,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => Container(
                width: isThermal ? 32 : 42,
                height: isThermal ? 32 : 42,
                decoration: BoxDecoration(
                  color: accent,
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Text(
                  'UW',
                  style: GoogleFonts.plusJakartaSans(
                    color: Colors.white,
                    fontWeight: FontWeight.w900,
                    fontSize: 13 * fs,
                  ),
                ),
              ),
            ),
          )
        : null;

    if (isMinimal) {
      return Container(
        padding: EdgeInsets.only(bottom: isThermal ? 10 : 16),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: primary, width: 2.2)),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Row(
                children: [
                  if (logoWidget != null) ...[
                    logoWidget,
                    const SizedBox(width: 10),
                  ],
                  Flexible(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _bannerTitle,
                          style: GoogleFonts.plusJakartaSans(
                            color: primary,
                            fontSize: (isThermal ? 15 : 22) * fs,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 1.2,
                          ),
                        ),
                        Text(
                          companyName,
                          style: GoogleFonts.plusJakartaSans(
                            color: _textMuted,
                            fontSize: 11 * fs,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Text(
              '# ${invoice.invoiceNumber}',
              style: GoogleFonts.jetBrainsMono(
                color: primary,
                fontSize: (isThermal ? 13 : 18) * fs,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: EdgeInsets.symmetric(
            horizontal: isThermal ? 12 : 22,
            vertical: isThermal ? 12 : 16,
          ),
          decoration: BoxDecoration(
            color: primary,
            borderRadius: isModern
                ? BorderRadius.circular(14)
                : isPremium || isElegant
                    ? const BorderRadius.only(
                        topLeft: Radius.circular(10),
                        topRight: Radius.circular(10),
                      )
                    : BorderRadius.zero,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Row(
                  children: [
                    if (logoWidget != null) ...[
                      logoWidget,
                      const SizedBox(width: 12),
                    ],
                    Flexible(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _bannerTitle,
                            style: GoogleFonts.plusJakartaSans(
                              color: Colors.white,
                              fontSize: (isThermal ? 14 : 22) * fs,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.9,
                            ),
                          ),
                          if (!isThermal)
                            Text(
                              companyName,
                              style: GoogleFonts.plusJakartaSans(
                                color: Colors.white.withValues(alpha: 0.8),
                                fontSize: 11.5 * fs,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: isModern || isPremium
                    ? const EdgeInsets.symmetric(horizontal: 10, vertical: 5)
                    : EdgeInsets.zero,
                decoration: isModern || isPremium
                    ? BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(8),
                        border:
                            Border.all(color: accent.withValues(alpha: 0.8)),
                      )
                    : null,
                child: Text(
                  '# ${invoice.invoiceNumber}',
                  style: GoogleFonts.jetBrainsMono(
                    color: isModern ? Colors.white : accent,
                    fontSize: (isThermal ? 13 : 18) * fs,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
        ),
        if (isPremium || isElegant) Container(height: 4, color: accent),
      ],
    );
  }

  Widget _vendorBox({
    required String companyName,
    required String subtitle,
    required String accountName,
    required Color primary,
    required double fs,
    required bool tinted,
  }) {
    return Container(
      padding: tinted ? const EdgeInsets.all(12) : EdgeInsets.zero,
      decoration: tinted
          ? BoxDecoration(
              color: const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: _hairline),
            )
          : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'VENDOR / WAREHOUSE',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 10.5 * fs,
              fontWeight: FontWeight.w800,
              color: primary,
              letterSpacing: 0.9,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            companyName,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 15.5 * fs,
              fontWeight: FontWeight.w800,
              color: _textDark,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            subtitle,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 11.5 * fs,
              color: _textMuted,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            'Managed by: $accountName',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 11.5 * fs,
              color: _textMuted,
            ),
          ),
        ],
      ),
    );
  }

  Widget _partyBox({
    required String title,
    required String name,
    required String sub,
    required Color primary,
    required Color accent,
    required double fs,
    required bool tinted,
  }) {
    return Container(
      padding: tinted ? const EdgeInsets.all(12) : EdgeInsets.zero,
      decoration: tinted
          ? BoxDecoration(
              color: const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: _hairline),
            )
          : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 10.5 * fs,
              fontWeight: FontWeight.w800,
              color: primary,
              letterSpacing: 0.9,
            ),
          ),
          const SizedBox(height: 5),
          AutoDirText(
            name,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 15.5 * fs,
              fontWeight: FontWeight.w800,
              color: _textDark,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            sub,
            style: GoogleFonts.jetBrainsMono(
              fontSize: 12 * fs,
              fontWeight: FontWeight.w800,
              color: accent,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildItemsTable({
    required InvoiceTemplateConfig cfg,
    required Color primary,
    required Color accent,
    required double fs,
    required bool isThermal,
    required bool isMinimal,
    required bool isModern,
    required bool isClassic,
    required int fillerRows,
  }) {
    final showWh = cfg.showWarehouseColumn && !isThermal;
    final colWidths = <int, TableColumnWidth>{
      0: FlexColumnWidth(isThermal ? 10 : 8),
      1: FlexColumnWidth(isThermal ? 32 : 22),
      2: FlexColumnWidth(showWh ? 42 : 56),
      if (showWh) 3: const FlexColumnWidth(14),
      if (showWh) 4: const FlexColumnWidth(14) else 3: const FlexColumnWidth(16),
    };

    final darkHeader = isModern || cfg.templateId == 'premium' || cfg.templateId == 'elegant';

    return Container(
      decoration: BoxDecoration(
        border: isClassic
            ? Border.all(color: primary, width: 1.2)
            : Border(top: BorderSide(color: primary, width: 1.8)),
        borderRadius: isModern ? BorderRadius.circular(10) : BorderRadius.zero,
      ),
      clipBehavior: isModern ? Clip.antiAlias : Clip.none,
      child: Table(
        columnWidths: colWidths,
        border: isClassic
            ? TableBorder.symmetric(
                inside: BorderSide(color: _hairline, width: 0.8),
              )
            : null,
        children: [
          TableRow(
            decoration: BoxDecoration(
              color: darkHeader
                  ? primary
                  : isMinimal
                      ? Colors.white
                      : const Color(0xFFF1F5F9),
              border: Border(
                bottom: BorderSide(color: primary, width: 1.5),
              ),
            ),
            children: [
              _th(cfg.colSrLabel, TextAlign.center, primary, fs, darkHeader),
              _th(cfg.colModelLabel, TextAlign.left, primary, fs, darkHeader),
              _th(cfg.colDescLabel, TextAlign.left, primary, fs, darkHeader),
              if (showWh)
                _th(cfg.colWhLabel, TextAlign.center, primary, fs, darkHeader),
              _th(cfg.colQtyLabel, TextAlign.right, primary, fs, darkHeader),
            ],
          ),
          for (var i = 0; i < invoice.items.length; i++)
            TableRow(
              decoration: BoxDecoration(
                color: (isModern && i.isOdd)
                    ? const Color(0xFFF8FAFC)
                    : Colors.white,
                border: const Border(
                  bottom: BorderSide(color: _hairline, width: 1),
                ),
              ),
              children: [
                Padding(
                  padding: EdgeInsets.symmetric(
                      horizontal: 6, vertical: isThermal ? 7 : 10),
                  child: Text(
                    '${i + 1}',
                    textAlign: TextAlign.center,
                    style: GoogleFonts.jetBrainsMono(
                      fontSize: (isThermal ? 10.5 : 11.5) * fs,
                      color: _textMuted,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Padding(
                  padding: EdgeInsets.symmetric(
                      horizontal: 6, vertical: isThermal ? 7 : 10),
                  child: Text(
                    invoice.items[i].modelNumber,
                    style: GoogleFonts.jetBrainsMono(
                      fontSize: (isThermal ? 10.5 : 12) * fs,
                      fontWeight: FontWeight.w700,
                      color: _textDark,
                    ),
                  ),
                ),
                Padding(
                  padding: EdgeInsets.symmetric(
                      horizontal: 6, vertical: isThermal ? 7 : 10),
                  child: AutoDirText(
                    invoice.items[i].itemName.isNotEmpty
                        ? invoice.items[i].itemName
                        : invoice.items[i].modelNumber,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: (isThermal ? 10.5 : 12) * fs,
                      fontWeight: FontWeight.w600,
                      color: _textDark,
                    ),
                  ),
                ),
                if (showWh)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 6, vertical: 10),
                    child: Text(
                      'WH #${invoice.items[i].warehouseNumber}',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.jetBrainsMono(
                        fontSize: 11.5 * fs,
                        color: _textMuted,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                Padding(
                  padding: EdgeInsets.symmetric(
                      horizontal: 6, vertical: isThermal ? 7 : 10),
                  child: Text(
                    '${invoice.items[i].quantity}',
                    textAlign: TextAlign.right,
                    style: GoogleFonts.jetBrainsMono(
                      fontSize: (isThermal ? 11 : 12.5) * fs,
                      fontWeight: FontWeight.w800,
                      color: _textDark,
                    ),
                  ),
                ),
              ],
            ),
          for (var f = 0; f < fillerRows; f++)
            TableRow(
              decoration: const BoxDecoration(
                border: Border(
                  bottom: BorderSide(color: _hairline, width: 1),
                ),
              ),
              children: [
                const SizedBox(height: 32),
                const SizedBox(height: 32),
                const SizedBox(height: 32),
                if (showWh) const SizedBox(height: 32),
                const SizedBox(height: 32),
              ],
            ),
        ],
      ),
    );
  }

  Widget _metaPair(String label, String value, double fs) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          '$label ',
          style: GoogleFonts.plusJakartaSans(
            fontSize: 12 * fs,
            color: _textMuted,
            fontWeight: FontWeight.w500,
          ),
        ),
        Text(
          value,
          style: GoogleFonts.plusJakartaSans(
            fontSize: 12 * fs,
            color: _textDark,
            fontWeight: FontWeight.w800,
          ),
        ),
      ],
    );
  }

  Widget _th(String label, TextAlign align, Color primary, double fs,
      bool darkHeader) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 9),
      child: Text(
        label,
        textAlign: align,
        style: GoogleFonts.plusJakartaSans(
          fontSize: 10.5 * fs,
          fontWeight: FontWeight.w800,
          color: darkHeader ? Colors.white : primary,
          letterSpacing: 0.5,
        ),
      ),
    );
  }

  Widget _summaryRow(String label, String value, double fs) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: GoogleFonts.plusJakartaSans(
            fontSize: 12 * fs,
            color: _textMuted,
            fontWeight: FontWeight.w600,
          ),
        ),
        Text(
          value,
          style: GoogleFonts.jetBrainsMono(
            fontSize: 12 * fs,
            color: _textDark,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }

  Widget _sigLine(String label, double fs) {
    return Expanded(
      child: Column(
        children: [
          Container(height: 1, color: const Color(0xFFCBD5E1)),
          const SizedBox(height: 6),
          Text(
            label,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 10.5 * fs,
              fontWeight: FontWeight.w700,
              color: _textMuted,
            ),
          ),
        ],
      ),
    );
  }
}
