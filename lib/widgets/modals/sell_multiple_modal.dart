import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/constants/app_colors.dart';
import '../../core/constants/app_constants.dart';
import '../../core/utils/date_utils.dart';
import '../../core/utils/text_direction_utils.dart';
import '../../models/invoice_template_config.dart';
import '../../models/model_summary.dart';
import '../../providers/app_settings_provider.dart';
import '../../providers/inventory_provider.dart';
import '../../services/firestore_inventory_service.dart';
import '../celebration_confetti.dart';
import 'invoice_preview_modal.dart';

class SellMultipleModal extends ConsumerStatefulWidget {
  final String? preselectedModel;

  const SellMultipleModal({super.key, this.preselectedModel});

  static Future<void> show(BuildContext context, {String? preselectedModel}) {
    return showDialog<void>(
      context: context,
      builder: (_) => SellMultipleModal(preselectedModel: preselectedModel),
    );
  }

  @override
  ConsumerState<SellMultipleModal> createState() => _SellMultipleModalState();
}

class _SellMultipleModalState extends ConsumerState<SellMultipleModal> {
  final _customerCtrl = TextEditingController();
  final _vehicleNoCtrl = TextEditingController();
  final _dateCtrl = TextEditingController(text: AppDateUtils.today());
  final _searchCtrl = TextEditingController();
  final _qtyCtrl = TextEditingController(text: '1');
  final _notesCtrl = TextEditingController();

  String _vehicleType = 'Vehicle#';
  String _selectedWarehouse = kDefaultWarehouse;
  ModelSummary? _selectedModel;
  String _nextInvoicePreview = 'S-...';
  final List<SaleLineInput> _stagedItems = [];

  bool _submitting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadNextInvoiceNumber();
    if (widget.preselectedModel != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final summaries = ref.read(modelSummariesProvider);
        final match = summaries.cast<ModelSummary?>().firstWhere(
              (s) => s!.modelNumber == widget.preselectedModel!.toUpperCase(),
              orElse: () => null,
            );
        if (match != null && mounted) {
          _selectModel(match);
        }
      });
    }
  }

  Future<void> _loadNextInvoiceNumber() async {
    final next = await ref
        .read(inventoryServiceProvider)
        .getNextInvoiceNumber('Sold');
    if (mounted) setState(() => _nextInvoicePreview = next);
  }

  @override
  void dispose() {
    _customerCtrl.dispose();
    _vehicleNoCtrl.dispose();
    _dateCtrl.dispose();
    _searchCtrl.dispose();
    _qtyCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  void _selectModel(ModelSummary summary) {
    // Auto-select first warehouse that has stock > 0
    String bestWh = kDefaultWarehouse;
    for (final wh in kWarehouses) {
      if ((summary.warehouseBreakdown[wh]?.inStockQuantity ?? 0) > 0) {
        bestWh = wh;
        break;
      }
    }
    setState(() {
      _selectedModel = summary;
      _selectedWarehouse = bestWh;
      _searchCtrl.text = summary.modelNumber;
      _error = null;
    });
  }

  int _alreadyStagedQty(String model, String wh) {
    return _stagedItems
        .where((i) => i.modelNumber == model && i.warehouseNumber == wh)
        .fold<int>(0, (s, i) => s + i.quantity);
  }

  int _alreadyStagedTotalForModel(String model) {
    return _stagedItems
        .where((i) => i.modelNumber == model)
        .fold<int>(0, (s, i) => s + i.quantity);
  }

  void _addStagedItem() {
    final model = _selectedModel;
    if (model == null) {
      setState(() => _error = 'Please search and select a model first.');
      return;
    }
    final qty = int.tryParse(
            TextDirectionUtils.normalizeDigits(_qtyCtrl.text.trim())) ??
        0;
    if (qty <= 0) {
      setState(() => _error = 'Quantity must be at least 1.');
      return;
    }

    final totalAvail = model.totalInWarehouse;
    final alreadyTotal = _alreadyStagedTotalForModel(model.modelNumber);
    if (alreadyTotal + qty > totalAvail) {
      setState(() => _error =
          'Only ${totalAvail - alreadyTotal} unit(s) remaining in warehouse stock for ${model.modelNumber}.');
      return;
    }

    final existingIdx = _stagedItems.indexWhere((i) =>
        i.modelNumber == model.modelNumber &&
        i.warehouseNumber == _selectedWarehouse);

    setState(() {
      _error = null;
      if (existingIdx != -1) {
        final cur = _stagedItems[existingIdx];
        _stagedItems[existingIdx] = SaleLineInput(
          modelNumber: cur.modelNumber,
          itemName: cur.itemName,
          warehouseNumber: cur.warehouseNumber,
          quantity: cur.quantity + qty,
        );
      } else {
        _stagedItems.add(SaleLineInput(
          modelNumber: model.modelNumber,
          itemName: model.itemName,
          warehouseNumber: _selectedWarehouse,
          quantity: qty,
        ));
      }
      _qtyCtrl.text = '1';
      _selectedModel = null;
      _searchCtrl.clear();
    });
  }

  Future<void> _pickDate() async {
    final initial = AppDateUtils.tryParse(_dateCtrl.text) ?? DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (picked != null) {
      setState(() => _dateCtrl.text = AppDateUtils.format(picked));
    }
  }

  Future<void> _submit() async {
    if (_customerCtrl.text.trim().isEmpty) {
      setState(() => _error = 'Customer Name is required.');
      return;
    }
    if (_stagedItems.isEmpty) {
      setState(() => _error = 'Add at least one item to the sale list.');
      return;
    }

    setState(() {
      _submitting = true;
      _error = null;
    });

    final tpl = ref.read(invoiceTemplateProvider);
    final res = await ref.read(inventoryServiceProvider).sellMultipleItems(
          customerName: _customerCtrl.text.trim(),
          vehicleType: _vehicleType,
          vehicleNumber: _vehicleNoCtrl.text.trim(),
          saleDate: _dateCtrl.text.trim(),
          notes: _notesCtrl.text.trim(),
          saleItems: List.of(_stagedItems),
          templateId: tpl.templateId,
          templateVersion: tpl.version,
        );

    if (!mounted) return;
    if (!res.success) {
      setState(() {
        _submitting = false;
        _error = res.error;
      });
      return;
    }

    CelebrationConfetti.show(context);
    Navigator.of(context).pop();
    if (res.data != null) {
      InvoicePreviewModal.show(context, res.data!);
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(appSettingsProvider);
    final palette = settings.palette;
    final whOptions = {
      ...settings.visibleWarehouses,
      _selectedWarehouse,
    }.toList();
    final summaries = ref.watch(modelSummariesProvider);
    final query = _searchCtrl.text.trim().toLowerCase();
    final suggestions = (_selectedModel == null && query.isNotEmpty)
        ? summaries
            .where((s) =>
                s.modelNumber.toLowerCase().contains(query) ||
                s.itemName.toLowerCase().contains(query) ||
                s.oracleCode.toLowerCase().contains(query))
            .take(10)
            .toList()
        : const <ModelSummary>[];

    final totalStagedQty =
        _stagedItems.fold<int>(0, (sum, i) => sum + i.quantity);

    return Dialog(
      insetPadding: const EdgeInsets.all(14),
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 880, maxHeight: 900),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Header
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
              color: palette.soft,
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(9),
                    decoration: BoxDecoration(
                      color: palette.accent,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      LucideIcons.truck,
                      color: Colors.white,
                      size: 19,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Multi-Item Sale (Dispatch)',
                          style: GoogleFonts.inter(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: palette.dark,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            'INVOICE: $_nextInvoicePreview',
                            style: GoogleFonts.jetBrainsMono(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(LucideIcons.x, size: 20),
                  ),
                ],
              ),
            ),

            // Body
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_error != null) ...[
                      Container(
                        padding: const EdgeInsets.all(10),
                        margin: const EdgeInsets.only(bottom: 14),
                        decoration: BoxDecoration(
                          color: AppColors.roseSoft,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: AppColors.roseBorder),
                        ),
                        child: Text(
                          _error!,
                          style: GoogleFonts.inter(
                            color: AppColors.dangerRose,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],

                    // Customer & Dispatch Info
                    TextField(
                      controller: _customerCtrl,
                      textDirection:
                          TextDirectionUtils.detectDirection(_customerCtrl.text),
                      onChanged: (_) => setState(() {}),
                      style: TextDirectionUtils.applyArabicFont(
                        _customerCtrl.text,
                        GoogleFonts.inter(fontWeight: FontWeight.w600),
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Customer Name *',
                        hintText: 'Enter customer or company name (English / Arabic)',
                      ),
                    ),
                    const SizedBox(height: 12),

                    Row(
                      children: [
                        SizedBox(
                          width: 135,
                          child: DropdownButtonFormField<String>(
                            value: _vehicleType,
                            decoration: const InputDecoration(labelText: 'Ref Type'),
                            items: kVehicleTypes
                                .map((t) =>
                                    DropdownMenuItem(value: t, child: Text(t)))
                                .toList(),
                            onChanged: (v) {
                              if (v != null) setState(() => _vehicleType = v);
                            },
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextField(
                            controller: _vehicleNoCtrl,
                            textCapitalization: TextCapitalization.characters,
                            style: GoogleFonts.jetBrainsMono(
                                fontWeight: FontWeight.w700),
                            decoration: const InputDecoration(
                              labelText: 'Dispatch Ref / Vehicle (Optional)',
                              hintText: 'e.g. TRK-405',
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        SizedBox(
                          width: 140,
                          child: TextField(
                            controller: _dateCtrl,
                            readOnly: true,
                            onTap: _pickDate,
                            style: GoogleFonts.jetBrainsMono(fontSize: 13),
                            decoration: const InputDecoration(
                              labelText: 'Sale Date',
                              suffixIcon: Icon(LucideIcons.calendar, size: 16),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),

                    // Search & Select Item
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppColors.pageBackground,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'Search & Select Sale Item',
                            style: GoogleFonts.inter(
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 10),
                          TextField(
                            controller: _searchCtrl,
                            onChanged: (_) =>
                                setState(() => _selectedModel = null),
                            decoration: InputDecoration(
                              hintText:
                                  'Search by Model #, Item Name, or Oracle Code...',
                              prefixIcon:
                                  const Icon(LucideIcons.search, size: 18),
                              suffixIcon: _searchCtrl.text.isNotEmpty
                                  ? IconButton(
                                      onPressed: () => setState(() {
                                        _searchCtrl.clear();
                                        _selectedModel = null;
                                      }),
                                      icon: const Icon(LucideIcons.x, size: 16),
                                    )
                                  : null,
                            ),
                          ),

                          if (suggestions.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            Container(
                              constraints: const BoxConstraints(maxHeight: 200),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: AppColors.borderStrong),
                              ),
                              child: ListView.separated(
                                shrinkWrap: true,
                                itemCount: suggestions.length,
                                separatorBuilder: (_, __) => const Divider(
                                    height: 1, color: AppColors.border),
                                itemBuilder: (_, i) {
                                  final s = suggestions[i];
                                  final avail = s.totalInWarehouse;
                                  return ListTile(
                                    dense: true,
                                    onTap: avail > 0
                                        ? () => _selectModel(s)
                                        : null,
                                    title: Row(
                                      children: [
                                        Text(
                                          s.modelNumber,
                                          style: GoogleFonts.jetBrainsMono(
                                            fontWeight: FontWeight.w700,
                                            color: AppColors.infoBlue,
                                            fontSize: 13,
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: AutoDirText(
                                            s.itemName,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: GoogleFonts.inter(
                                              fontSize: 12.5,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    trailing: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 3,
                                      ),
                                      decoration: BoxDecoration(
                                        color: avail > 0
                                            ? AppColors.emerald50
                                            : AppColors.roseSoft,
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Text(
                                        avail > 0
                                            ? '$avail avail'
                                            : 'Out of Stock',
                                        style: GoogleFonts.jetBrainsMono(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700,
                                          color: avail > 0
                                              ? AppColors.accentEmerald
                                              : AppColors.dangerRose,
                                        ),
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ),
                          ],

                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(
                                flex: 3,
                                child: DropdownButtonFormField<String>(
                                  value: _selectedWarehouse,
                                  decoration: const InputDecoration(
                                    labelText: 'Warehouse',
                                  ),
                                  items: whOptions.map((wh) {
                                    final rawAvail = _selectedModel
                                            ?.warehouseBreakdown[wh]
                                            ?.inStockQuantity ??
                                        0;
                                    final staged = _selectedModel == null
                                        ? 0
                                        : _alreadyStagedQty(
                                            _selectedModel!.modelNumber, wh);
                                    final rem = (rawAvail - staged).clamp(0, 999999);
                                    return DropdownMenuItem(
                                      value: wh,
                                      child: Text(
                                        _selectedModel == null
                                            ? 'WH #$wh'
                                            : 'WH #$wh ($rem avail)',
                                      ),
                                    );
                                  }).toList(),
                                  onChanged: (v) {
                                    if (v != null) {
                                      setState(() => _selectedWarehouse = v);
                                    }
                                  },
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                flex: 2,
                                child: TextField(
                                  controller: _qtyCtrl,
                                  keyboardType: TextInputType.number,
                                  style: GoogleFonts.jetBrainsMono(
                                      fontWeight: FontWeight.w700),
                                  decoration: const InputDecoration(
                                    labelText: 'Quantity (PCS)',
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          FilledButton.icon(
                            onPressed: _addStagedItem,
                            style: FilledButton.styleFrom(
                              backgroundColor: palette.accent,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                            icon: const Icon(LucideIcons.plus, size: 17),
                            label: Text(
                              'Add Item to List',
                              style: GoogleFonts.inter(
                                  fontWeight: FontWeight.w700),
                            ),
                          ),
                        ],
                      ),
                    ),

                    // Staged Items Table
                    if (_stagedItems.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Selected Sale Items (${_stagedItems.length})',
                            style: GoogleFonts.inter(
                              fontWeight: FontWeight.w800,
                              fontSize: 13.5,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.emerald50,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              'Total Qty: $totalStagedQty PCS',
                              style: GoogleFonts.jetBrainsMono(
                                color: AppColors.primaryDarkEmerald,
                                fontWeight: FontWeight.w800,
                                fontSize: 12,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Container(
                        decoration: BoxDecoration(
                          border: Border.all(color: AppColors.border),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: Column(
                          children: [
                            for (var i = 0; i < _stagedItems.length; i++)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 9,
                                ),
                                decoration: BoxDecoration(
                                  color: i.isEven
                                      ? Colors.white
                                      : AppColors.pageBackground,
                                  border: Border(
                                    bottom: i < _stagedItems.length - 1
                                        ? const BorderSide(
                                            color: AppColors.border)
                                        : BorderSide.none,
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Text(
                                      _stagedItems[i].modelNumber,
                                      style: GoogleFonts.jetBrainsMono(
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.infoBlue,
                                        fontSize: 12.5,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: AutoDirText(
                                        '${_stagedItems[i].itemName} (WH #${_stagedItems[i].warehouseNumber})',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: GoogleFonts.inter(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      '${_stagedItems[i].quantity} PCS',
                                      style: GoogleFonts.jetBrainsMono(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 12.5,
                                      ),
                                    ),
                                    IconButton(
                                      tooltip: 'Remove',
                                      visualDensity: VisualDensity.compact,
                                      onPressed: () => setState(
                                          () => _stagedItems.removeAt(i)),
                                      icon: const Icon(
                                        LucideIcons.trash2,
                                        size: 16,
                                        color: AppColors.dangerRose,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],

                    const SizedBox(height: 14),
                    TextField(
                      controller: _notesCtrl,
                      maxLines: 2,
                      textDirection:
                          TextDirectionUtils.detectDirection(_notesCtrl.text),
                      onChanged: (_) => setState(() {}),
                      style: TextDirectionUtils.applyArabicFont(
                        _notesCtrl.text,
                        GoogleFonts.inter(),
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Dispatch / Sale Notes (Optional)',
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // Footer
            Container(
              padding: const EdgeInsets.all(16),
              decoration: const BoxDecoration(
                border: Border(top: BorderSide(color: AppColors.border)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed:
                          _submitting ? null : () => Navigator.of(context).pop(),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: const Text('Cancel'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: FilledButton.icon(
                      onPressed: _submitting ? null : _submit,
                      style: FilledButton.styleFrom(
                        backgroundColor: palette.accent,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      icon: const Icon(LucideIcons.fileCheck, size: 18),
                      label: Text(
                        _submitting
                            ? 'Processing...'
                            : 'Confirm Sale & Generate Invoice',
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
