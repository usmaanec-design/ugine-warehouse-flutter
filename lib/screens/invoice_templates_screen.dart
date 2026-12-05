import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/constants/app_colors.dart';
import '../models/invoice.dart';
import '../models/invoice_template_config.dart';
import '../providers/auth_pin_provider.dart';
import '../widgets/invoice_sheet_widget.dart';

class InvoiceTemplatesScreen extends ConsumerStatefulWidget {
  const InvoiceTemplatesScreen({super.key});

  @override
  ConsumerState<InvoiceTemplatesScreen> createState() =>
      _InvoiceTemplatesScreenState();
}

class _InvoiceTemplatesScreenState
    extends ConsumerState<InvoiceTemplatesScreen> {
  late InvoiceTemplateConfig _draft;
  late TextEditingController _subtitleCtrl;
  late TextEditingController _footerCtrl;
  late TextEditingController _colSrCtrl;
  late TextEditingController _colModelCtrl;
  late TextEditingController _colDescCtrl;
  late TextEditingController _colWhCtrl;
  late TextEditingController _colQtyCtrl;
  bool _previewArabic = false;
  bool _previewModified = false;
  bool _saving = false;

  static const _primaryPalette = [
    Color(0xFF2C3E50),
    Color(0xFFEA580C),
    Color(0xFF111827),
    Color(0xFF1E3A8A),
    Color(0xFF4C1D95),
    Color(0xFF064E3B),
    Color(0xFF0F766E),
    Color(0xFF991B1B),
  ];

  static const _accentPalette = [
    Color(0xFFD97706),
    Color(0xFF2563EB),
    Color(0xFF10B981),
    Color(0xFF7C3AED),
    Color(0xFFEA580C),
    Color(0xFF0284C7),
    Color(0xFF4B5563),
    Color(0xFFDB2777),
  ];

  @override
  void initState() {
    super.initState();
    _draft = ref.read(invoiceTemplateProvider);
    _subtitleCtrl = TextEditingController(text: _draft.headerSubtitle);
    _footerCtrl = TextEditingController(text: _draft.footerText);
    _colSrCtrl = TextEditingController(text: _draft.colSrLabel);
    _colModelCtrl = TextEditingController(text: _draft.colModelLabel);
    _colDescCtrl = TextEditingController(text: _draft.colDescLabel);
    _colWhCtrl = TextEditingController(text: _draft.colWhLabel);
    _colQtyCtrl = TextEditingController(text: _draft.colQtyLabel);
  }

  @override
  void dispose() {
    _subtitleCtrl.dispose();
    _footerCtrl.dispose();
    _colSrCtrl.dispose();
    _colModelCtrl.dispose();
    _colDescCtrl.dispose();
    _colWhCtrl.dispose();
    _colQtyCtrl.dispose();
    super.dispose();
  }

  Invoice get _sampleInvoice => Invoice(
        invoiceNumber: 'INV-2026-0842',
        invoiceType: 'Sold',
        customerName: _previewArabic
            ? 'شركة النور للتجارة والتوزيع'
            : 'Al-Noor Wholesale Trading Co.',
        saleDate: '2026-12-04',
        createdAt: '2026-12-04T12:00:00Z',
        vehicleType: 'Vehicle#',
        vehicleNumber: 'KSA-4821',
        notes: _previewArabic
            ? 'يرجى مراجعة الكميات عند الاستلام.'
            : 'Fragile appliances — handle with care on loading dock.',
        items: [
          InvoiceLineItem(
            modelNumber: 'UG-AC-18000',
            itemName: _previewArabic
                ? 'مكيف سبليت يوجين ١٨٠٠٠ وحدة'
                : 'Ugine Split AC 18000 BTU Inverter',
            warehouseNumber: '16',
            quantity: 12,
          ),
          InvoiceLineItem(
            modelNumber: 'UG-FR-450L',
            itemName: _previewArabic
                ? 'ثلاجة يوجين ٤٥٠ لتر ستانلس ستيل'
                : 'Ugine Double Door Refrigerator 450L',
            warehouseNumber: '16',
            quantity: 8,
          ),
          InvoiceLineItem(
            modelNumber: 'UG-WM-9KG',
            itemName: _previewArabic
                ? 'غسالة أتوماتيك ٩ كيلو'
                : 'Front Load Washing Machine 9KG',
            warehouseNumber: '17',
            quantity: 15,
          ),
        ],
        totalQuantity: 35,
        isModified: _previewModified,
        lastModifiedBy: _previewModified ? 'Admin' : null,
        lastModifiedAt: _previewModified ? '2026-12-04T15:30:00Z' : null,
      );

  Future<void> _publish() async {
    setState(() => _saving = true);
    try {
      final finalCfg = _draft.copyWith(
        headerSubtitle: _subtitleCtrl.text.trim().isEmpty
            ? 'Warehouse Inventory & Dispatch System'
            : _subtitleCtrl.text.trim(),
        footerText: _footerCtrl.text.trim(),
        colSrLabel: _colSrCtrl.text.trim().isEmpty ? 'SR #' : _colSrCtrl.text.trim(),
        colModelLabel:
            _colModelCtrl.text.trim().isEmpty ? 'MODEL #' : _colModelCtrl.text.trim(),
        colDescLabel: _colDescCtrl.text.trim().isEmpty
            ? 'DESCRIPTION'
            : _colDescCtrl.text.trim(),
        colWhLabel:
            _colWhCtrl.text.trim().isEmpty ? 'WAREHOUSE' : _colWhCtrl.text.trim(),
        colQtyLabel:
            _colQtyCtrl.text.trim().isEmpty ? 'QTY (PCS)' : _colQtyCtrl.text.trim(),
      );
      await ref
          .read(invoiceTemplateProvider.notifier)
          .publishTemplate(finalCfg);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: AppColors.accentEmerald,
            content: Text(
              'Published "${finalCfg.templateId.toUpperCase()}" globally across all previews, prints & PDFs!',
              style: GoogleFonts.inter(fontWeight: FontWeight.w700),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isAdmin = ref.watch(pinAuthProvider).isAdmin;
    final wide = MediaQuery.sizeOf(context).width >= 1020;

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        elevation: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Invoice Templates & Visual Editor',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 17,
                fontWeight: FontWeight.w800,
                color: AppColors.textPrimary,
              ),
            ),
            Text(
              'Global design synced across Preview, Print, Download & Share PDF',
              style: GoogleFonts.inter(
                fontSize: 11.5,
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ),
        actions: [
          if (isAdmin)
            Padding(
              padding: const EdgeInsets.only(right: 14),
              child: FilledButton.icon(
                onPressed: _saving ? null : _publish,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.accentEmerald,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                icon: _saving
                    ? const SizedBox(
                        width: 15,
                        height: 15,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white),
                      )
                    : const Icon(LucideIcons.globe, size: 16),
                label: Text(
                  'Save & Publish Global',
                  style: GoogleFonts.inter(fontWeight: FontWeight.w700),
                ),
              ),
            ),
        ],
      ),
      body: wide
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 430,
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(16),
                    child: _buildControlsPanel(isAdmin),
                  ),
                ),
                const VerticalDivider(width: 1, color: AppColors.border),
                Expanded(child: _buildLivePreviewPanel()),
              ],
            )
          : ListView(
              padding: const EdgeInsets.all(14),
              children: [
                _buildControlsPanel(isAdmin),
                const SizedBox(height: 16),
                SizedBox(height: 680, child: _buildLivePreviewPanel()),
              ],
            ),
    );
  }

  Widget _buildControlsPanel(bool isAdmin) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!isAdmin)
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.amberSoft,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                  color: AppColors.warningAmber.withValues(alpha: 0.4)),
            ),
            child: Text(
              'View-Only Mode: Only Administrators can modify and publish global invoice templates.',
              style: GoogleFonts.inter(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppColors.warningAmber,
              ),
            ),
          ),

        // 1. 6 Presets Selector
        _sectionCard(
          title: '1. Select Template Design (6 Presets)',
          icon: LucideIcons.layoutTemplate,
          child: GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: kInvoiceTemplatePresets.length,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              crossAxisSpacing: 8,
              mainAxisSpacing: 8,
              childAspectRatio: 2.05,
            ),
            itemBuilder: (_, idx) {
              final preset = kInvoiceTemplatePresets[idx];
              final selected = _draft.templateId == preset.id;
              return InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: !isAdmin
                    ? null
                    : () => setState(() {
                          _draft = _draft.copyWith(
                            templateId: preset.id,
                            primaryColorValue: preset.primaryColor.toARGB32(),
                            accentColorValue: preset.accentColor.toARGB32(),
                          );
                        }),
                child: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: selected
                        ? preset.primaryColor.withValues(alpha: 0.08)
                        : Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: selected ? preset.primaryColor : AppColors.border,
                      width: selected ? 2 : 1,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 14,
                            height: 14,
                            decoration: BoxDecoration(
                              color: preset.primaryColor,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Container(
                            width: 10,
                            height: 10,
                            decoration: BoxDecoration(
                              color: preset.accentColor,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              preset.name,
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                                color: AppColors.textPrimary,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (selected)
                            Icon(LucideIcons.circleCheck,
                                size: 15, color: preset.primaryColor),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        preset.description,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.inter(
                          fontSize: 10,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),

        const SizedBox(height: 12),

        // 2. Colors, Paper Size & Typography
        _sectionCard(
          title: '2. Brand Colors, Paper Size & Scale',
          icon: LucideIcons.palette,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Primary Color',
                  style: GoogleFonts.inter(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textSecondary)),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _primaryPalette.map((c) {
                  final active = _draft.primaryColorValue == c.toARGB32();
                  return GestureDetector(
                    onTap: !isAdmin
                        ? null
                        : () => setState(() => _draft =
                            _draft.copyWith(primaryColorValue: c.toARGB32())),
                    child: Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        color: c,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: active ? Colors.black : Colors.white,
                          width: active ? 2.5 : 1.5,
                        ),
                      ),
                      child: active
                          ? const Icon(Icons.check,
                              size: 14, color: Colors.white)
                          : null,
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 12),
              Text('Accent Color',
                  style: GoogleFonts.inter(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textSecondary)),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _accentPalette.map((c) {
                  final active = _draft.accentColorValue == c.toARGB32();
                  return GestureDetector(
                    onTap: !isAdmin
                        ? null
                        : () => setState(() => _draft =
                            _draft.copyWith(accentColorValue: c.toARGB32())),
                    child: Container(
                      width: 26,
                      height: 26,
                      decoration: BoxDecoration(
                        color: c,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: active ? Colors.black : Colors.white,
                          width: active ? 2.5 : 1.5,
                        ),
                      ),
                      child: active
                          ? const Icon(Icons.check,
                              size: 13, color: Colors.white)
                          : null,
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Paper Size',
                            style: GoogleFonts.inter(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: AppColors.textSecondary)),
                        const SizedBox(height: 6),
                        SegmentedButton<String>(
                          segments: const [
                            ButtonSegment(value: 'A4', label: Text('A4')),
                            ButtonSegment(
                                value: 'Thermal 80mm',
                                label: Text('80mm')),
                          ],
                          selected: {_draft.paperSize},
                          onSelectionChanged: !isAdmin
                              ? null
                              : (s) => setState(() => _draft =
                                  _draft.copyWith(paperSize: s.first)),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Font Size',
                            style: GoogleFonts.inter(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: AppColors.textSecondary)),
                        const SizedBox(height: 6),
                        SegmentedButton<double>(
                          segments: const [
                            ButtonSegment(value: 0.9, label: Text('S')),
                            ButtonSegment(value: 1.0, label: Text('M')),
                            ButtonSegment(value: 1.12, label: Text('L')),
                          ],
                          selected: {_draft.fontScale},
                          onSelectionChanged: !isAdmin
                              ? null
                              : (s) => setState(() => _draft =
                                  _draft.copyWith(fontScale: s.first)),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),

        const SizedBox(height: 12),

        // 3. Sections & Policy Toggles
        _sectionCard(
          title: '3. Invoice Sections & Integrity Policy',
          icon: LucideIcons.slidersHorizontal,
          child: Column(
            children: [
              _toggleRow('Company Logo', _draft.showLogo, isAdmin,
                  (v) => _draft = _draft.copyWith(showLogo: v)),
              _toggleRow('Warehouse Column', _draft.showWarehouseColumn,
                  isAdmin, (v) => _draft = _draft.copyWith(showWarehouseColumn: v)),
              _toggleRow('Dispatch Reference Strip', _draft.showReferenceBlock,
                  isAdmin, (v) => _draft = _draft.copyWith(showReferenceBlock: v)),
              _toggleRow('Signature Strip (A4)', _draft.showSignatures, isAdmin,
                  (v) => _draft = _draft.copyWith(showSignatures: v)),
              _toggleRow('Notes & Footer Terms', _draft.showNotes, isAdmin,
                  (v) => _draft = _draft.copyWith(showNotes: v)),
              _toggleRow('Show MODIFIED Badge', _draft.showModifiedBadge,
                  isAdmin, (v) => _draft = _draft.copyWith(showModifiedBadge: v)),
              _toggleRow(
                'Preserve Historical Template on Old Invoices',
                _draft.preserveHistoricalTemplate,
                isAdmin,
                (v) => _draft = _draft.copyWith(preserveHistoricalTemplate: v),
              ),
            ],
          ),
        ),

        const SizedBox(height: 12),

        // 4. Header, Footer & Column Labels
        _sectionCard(
          title: '4. Header, Footer & Column Labels',
          icon: LucideIcons.type,
          child: Column(
            children: [
              _textInput('Header Subtitle', _subtitleCtrl, isAdmin,
                  (v) => _draft = _draft.copyWith(headerSubtitle: v)),
              const SizedBox(height: 8),
              _textInput('Footer Terms', _footerCtrl, isAdmin,
                  (v) => _draft = _draft.copyWith(footerText: v),
                  maxLines: 2),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: _textInput('Col 1 (SR)', _colSrCtrl, isAdmin,
                        (v) => _draft = _draft.copyWith(colSrLabel: v)),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _textInput('Col 2 (Model)', _colModelCtrl, isAdmin,
                        (v) => _draft = _draft.copyWith(colModelLabel: v)),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: _textInput('Col 3 (Desc)', _colDescCtrl, isAdmin,
                        (v) => _draft = _draft.copyWith(colDescLabel: v)),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _textInput('Col 4 (WH)', _colWhCtrl, isAdmin,
                        (v) => _draft = _draft.copyWith(colWhLabel: v)),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _textInput('Col 5 (Qty)', _colQtyCtrl, isAdmin,
                        (v) => _draft = _draft.copyWith(colQtyLabel: v)),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildLivePreviewPanel() {
    return Container(
      color: AppColors.slate100,
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            color: Colors.white,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    const Icon(LucideIcons.eye,
                        size: 16, color: AppColors.infoBlue),
                    const SizedBox(width: 8),
                    Text(
                      'Real-Time Live Preview (${_draft.templateId.toUpperCase()} • ${_draft.paperSize})',
                      style: GoogleFonts.inter(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ],
                ),
                Wrap(
                  spacing: 8,
                  children: [
                    FilterChip(
                      label: const Text('Arabic RTL Sample'),
                      selected: _previewArabic,
                      onSelected: (v) => setState(() => _previewArabic = v),
                    ),
                    FilterChip(
                      label: const Text('MODIFIED Badge'),
                      selected: _previewModified,
                      onSelected: (v) => setState(() => _previewModified = v),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: AppColors.border),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Center(
                  child: Transform.scale(
                    scale: _draft.isThermal ? 1.0 : 0.78,
                    alignment: Alignment.topCenter,
                    child: InvoiceSheetWidget(
                      invoice: _sampleInvoice,
                      overrideConfig: _draft,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionCard({
    required String title,
    required IconData icon,
    required Widget child,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 16, color: AppColors.accentEmerald),
              const SizedBox(width: 8),
              Text(
                title,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textPrimary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }

  Widget _toggleRow(
    String label,
    bool value,
    bool enabled,
    void Function(bool) onChanged,
  ) {
    return SwitchListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      title: Text(
        label,
        style: GoogleFonts.inter(
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
          color: AppColors.textPrimary,
        ),
      ),
      value: value,
      onChanged: !enabled ? null : (v) => setState(() => onChanged(v)),
    );
  }

  Widget _textInput(
    String label,
    TextEditingController ctrl,
    bool enabled,
    void Function(String) onChanged, {
    int maxLines = 1,
  }) {
    return TextField(
      controller: ctrl,
      enabled: enabled,
      maxLines: maxLines,
      onChanged: (v) => setState(() => onChanged(v)),
      style: GoogleFonts.inter(fontSize: 12.5),
      decoration: InputDecoration(
        labelText: label,
        isDense: true,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
  }
}
