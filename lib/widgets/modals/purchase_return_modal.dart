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

class PurchaseReturnModal extends ConsumerStatefulWidget {
  final String initialType; // "Purchase" | "Return"

  const PurchaseReturnModal({super.key, this.initialType = 'Purchase'});

  static Future<void> show(BuildContext context,
      {String initialType = 'Purchase'}) {
    return showDialog<void>(
      context: context,
      builder: (_) => PurchaseReturnModal(initialType: initialType),
    );
  }

  @override
  ConsumerState<PurchaseReturnModal> createState() =>
      _PurchaseReturnModalState();
}

class _PurchaseReturnModalState extends ConsumerState<PurchaseReturnModal> {
  late String _transactionType;
  String _nextInvoicePreview = 'P-...';

  final _partyCtrl = TextEditingController();
  final _vehicleNoCtrl = TextEditingController();
  final _dateCtrl = TextEditingController(text: AppDateUtils.today());
  final _searchCtrl = TextEditingController();
  final _qtyCtrl = TextEditingController(text: '1');
  final _notesCtrl = TextEditingController();
  String _vehicleType = 'Vehicle#';

  // Inline "+ Add New Item" controllers
  bool _addNewMode = false;
  final _newModelCtrl = TextEditingController();
  final _newNameCtrl = TextEditingController();
  final _newOracleCtrl = TextEditingController();
  final _newCategoryCtrl = TextEditingController();

  String _warehouse = kDefaultWarehouse;
  ModelSummary? _selectedModel;
  final List<PurchaseLineInput> _stagedItems = [];
  bool _submitting = false;
  String? _error;

  bool get _isReturn => _transactionType == 'Return';

  @override
  void initState() {
    super.initState();
    _transactionType = widget.initialType;
    _refreshNextNumber();
  }

  Future<void> _refreshNextNumber() async {
    final next = await ref
        .read(inventoryServiceProvider)
        .getNextInvoiceNumber(_transactionType);
    if (mounted) setState(() => _nextInvoicePreview = next);
  }

  @override
  void dispose() {
    _partyCtrl.dispose();
    _vehicleNoCtrl.dispose();
    _dateCtrl.dispose();
    _searchCtrl.dispose();
    _qtyCtrl.dispose();
    _notesCtrl.dispose();
    _newModelCtrl.dispose();
    _newNameCtrl.dispose();
    _newOracleCtrl.dispose();
    _newCategoryCtrl.dispose();
    super.dispose();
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

  void _addStagedItem() {
    final qty = int.tryParse(
            TextDirectionUtils.normalizeDigits(_qtyCtrl.text.trim())) ??
        0;
    if (qty <= 0) {
      setState(() => _error = 'Quantity must be at least 1.');
      return;
    }

    late PurchaseLineInput line;
    if (_addNewMode) {
      final model = _newModelCtrl.text.trim().toUpperCase();
      if (model.isEmpty) {
        setState(() => _error = 'Model Number is required for new item.');
        return;
      }
      line = PurchaseLineInput(
        modelNumber: model,
        itemName: _newNameCtrl.text.trim().isEmpty
            ? 'Item $model'
            : _newNameCtrl.text.trim(),
        oracleCode: _newOracleCtrl.text.trim(),
        category: _newCategoryCtrl.text.trim(),
        warehouseNumber: _warehouse,
        quantity: qty,
      );
    } else {
      final sel = _selectedModel;
      if (sel == null) {
        setState(() => _error = 'Select an existing item or toggle "+ Add New Item".');
        return;
      }
      line = PurchaseLineInput(
        modelNumber: sel.modelNumber,
        itemName: sel.itemName,
        oracleCode: sel.oracleCode,
        category: sel.category,
        warehouseNumber: _warehouse,
        quantity: qty,
      );
    }

    final idx = _stagedItems.indexWhere((e) =>
        e.modelNumber == line.modelNumber &&
        e.warehouseNumber == line.warehouseNumber);

    setState(() {
      _error = null;
      if (idx != -1) {
        final cur = _stagedItems[idx];
        _stagedItems[idx] = PurchaseLineInput(
          modelNumber: cur.modelNumber,
          itemName: cur.itemName,
          oracleCode: cur.oracleCode,
          category: cur.category,
          warehouseNumber: cur.warehouseNumber,
          quantity: cur.quantity + line.quantity,
        );
      } else {
        _stagedItems.add(line);
      }
      _qtyCtrl.text = '1';
      _selectedModel = null;
      _searchCtrl.clear();
      _newModelCtrl.clear();
      _newNameCtrl.clear();
      _newOracleCtrl.clear();
      _newCategoryCtrl.clear();
    });
  }

  Future<void> _submit() async {
    if (_stagedItems.isEmpty) {
      setState(() => _error = 'Add at least one item before saving.');
      return;
    }
    setState(() {
      _submitting = true;
      _error = null;
    });

    final tpl = ref.read(invoiceTemplateProvider);
    final res = await ref.read(inventoryServiceProvider).purchaseMultipleItems(
          supplierName: _partyCtrl.text.trim(),
          purchaseDate: _dateCtrl.text.trim(),
          notes: _notesCtrl.text.trim(),
          transactionType: 'Purchase',
          vehicleType: _vehicleType,
          vehicleNumber: _vehicleNoCtrl.text.trim(),
          purchaseItems: List.of(_stagedItems),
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
      _warehouse,
    }.toList();
    final summaries = ref.watch(modelSummariesProvider);
    final query = _searchCtrl.text.trim().toLowerCase();
    final suggestions = (!_addNewMode && _selectedModel == null && query.isNotEmpty)
        ? summaries
            .where((s) =>
                s.modelNumber.toLowerCase().contains(query) ||
                s.itemName.toLowerCase().contains(query) ||
                s.oracleCode.toLowerCase().contains(query))
            .take(10)
            .toList()
        : const <ModelSummary>[];

    final accentColor = _isReturn ? AppColors.warningAmber : palette.accent;
    final headerBg = _isReturn ? AppColors.amberSoft : palette.soft;
    final totalQty = _stagedItems.fold<int>(0, (s, i) => s + i.quantity);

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
            // Dynamic Header
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
              color: headerBg,
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(9),
                    decoration: BoxDecoration(
                      color: accentColor,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      _isReturn
                          ? LucideIcons.rotateCcw
                          : LucideIcons.shoppingCart,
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
                          _isReturn
                              ? 'Multi-Item Return Form'
                              : 'Multi-Item Purchase Form',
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
                            color: accentColor,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            _isReturn
                                ? 'RETURN INV: $_nextInvoicePreview'
                                : 'INVOICE: $_nextInvoicePreview',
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

                    // Top Supplier + Ref/Vehicle + Purchase Date
                    TextField(
                      controller: _partyCtrl,
                      textDirection:
                          TextDirectionUtils.detectDirection(_partyCtrl.text),
                      onChanged: (_) => setState(() {}),
                      style: TextDirectionUtils.applyArabicFont(
                        _partyCtrl.text,
                        GoogleFonts.inter(fontWeight: FontWeight.w600),
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Supplier Name / Source',
                        hintText: 'Enter supplier or source name (English / Arabic)',
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        SizedBox(
                          width: 140,
                          child: DropdownButtonFormField<String>(
                            value: _vehicleType,
                            decoration:
                                const InputDecoration(labelText: 'Ref Type'),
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
                              labelText: 'Purchase Ref / Vehicle (Optional)',
                              hintText: 'e.g. SHP-204 / TRK-405',
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        SizedBox(
                          width: 150,
                          child: TextField(
                            controller: _dateCtrl,
                            readOnly: true,
                            onTap: _pickDate,
                            style: GoogleFonts.jetBrainsMono(fontSize: 13),
                            decoration: const InputDecoration(
                              labelText: 'Purchase Date',
                              suffixIcon: Icon(LucideIcons.calendar, size: 16),
                            ),
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 16),

                    // Item entry card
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
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                _addNewMode
                                    ? 'Add Brand-New Item'
                                    : 'Search & Select Existing Item',
                                style: GoogleFonts.inter(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 13,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                              TextButton.icon(
                                onPressed: () => setState(() {
                                  _addNewMode = !_addNewMode;
                                  _error = null;
                                }),
                                icon: Icon(
                                  _addNewMode
                                      ? LucideIcons.search
                                      : LucideIcons.plus,
                                  size: 15,
                                ),
                                label: Text(
                                  _addNewMode
                                      ? 'Search Existing'
                                      : '+ Add New Item',
                                  style: GoogleFonts.inter(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 12.5),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),

                          if (_addNewMode) ...[
                            Row(
                              children: [
                                Expanded(
                                  child: TextField(
                                    controller: _newModelCtrl,
                                    textCapitalization:
                                        TextCapitalization.characters,
                                    style: GoogleFonts.jetBrainsMono(
                                        fontWeight: FontWeight.w700),
                                    decoration: const InputDecoration(
                                      labelText: 'Model Number *',
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: TextField(
                                    controller: _newNameCtrl,
                                    textDirection:
                                        TextDirectionUtils.detectDirection(
                                            _newNameCtrl.text),
                                    onChanged: (_) => setState(() {}),
                                    decoration: const InputDecoration(
                                      labelText: 'Item Name',
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                Expanded(
                                  child: TextField(
                                    controller: _newOracleCtrl,
                                    decoration: const InputDecoration(
                                      labelText: 'Oracle Code',
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: TextField(
                                    controller: _newCategoryCtrl,
                                    decoration: const InputDecoration(
                                      labelText: 'Category',
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ] else ...[
                            TextField(
                              controller: _searchCtrl,
                              onChanged: (_) =>
                                  setState(() => _selectedModel = null),
                              decoration: const InputDecoration(
                                hintText:
                                    'Search Model #, Item Name, or Oracle Code...',
                                prefixIcon: Icon(LucideIcons.search, size: 18),
                              ),
                            ),
                            if (suggestions.isNotEmpty) ...[
                              const SizedBox(height: 8),
                              Container(
                                constraints:
                                    const BoxConstraints(maxHeight: 180),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(10),
                                  border:
                                      Border.all(color: AppColors.borderStrong),
                                ),
                                child: ListView.separated(
                                  shrinkWrap: true,
                                  itemCount: suggestions.length,
                                  separatorBuilder: (_, __) => const Divider(
                                      height: 1, color: AppColors.border),
                                  itemBuilder: (_, i) {
                                    final s = suggestions[i];
                                    return ListTile(
                                      dense: true,
                                      onTap: () => setState(() {
                                        _selectedModel = s;
                                        _searchCtrl.text = s.modelNumber;
                                      }),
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
                                                  fontSize: 12.5),
                                            ),
                                          ),
                                        ],
                                      ),
                                      trailing: Text(
                                        'In Stock: ${s.totalInWarehouse}',
                                        style: GoogleFonts.jetBrainsMono(
                                          fontSize: 11,
                                          color: AppColors.textSecondary,
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              ),
                            ],
                          ],

                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Expanded(
                                child: DropdownButtonFormField<String>(
                                  value: _warehouse,
                                  decoration: const InputDecoration(
                                      labelText: 'Warehouse'),
                                  items: whOptions
                                      .map((wh) => DropdownMenuItem(
                                            value: wh,
                                            child: Text('WH #$wh'),
                                          ))
                                      .toList(),
                                  onChanged: (v) {
                                    if (v != null) {
                                      setState(() => _warehouse = v);
                                    }
                                  },
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: TextField(
                                  controller: _qtyCtrl,
                                  keyboardType: TextInputType.number,
                                  style: GoogleFonts.jetBrainsMono(
                                      fontWeight: FontWeight.w700),
                                  decoration: const InputDecoration(
                                      labelText: 'Quantity'),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          FilledButton.icon(
                            onPressed: _addStagedItem,
                            style: FilledButton.styleFrom(
                              backgroundColor: accentColor,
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

                    if (_stagedItems.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Staged Items (${_stagedItems.length})',
                            style: GoogleFonts.inter(
                              fontWeight: FontWeight.w800,
                              fontSize: 13.5,
                            ),
                          ),
                          Text(
                            'Total Qty: $totalQty PCS',
                            style: GoogleFonts.jetBrainsMono(
                              fontWeight: FontWeight.w800,
                              color: accentColor,
                              fontSize: 12.5,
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
                        child: Column(
                          children: [
                            for (var i = 0; i < _stagedItems.length; i++)
                              ListTile(
                                dense: true,
                                title: Row(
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
                                        style: GoogleFonts.inter(fontSize: 12.5),
                                      ),
                                    ),
                                  ],
                                ),
                                trailing: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      '+${_stagedItems[i].quantity}',
                                      style: GoogleFonts.jetBrainsMono(
                                        fontWeight: FontWeight.w800,
                                        color: accentColor,
                                      ),
                                    ),
                                    IconButton(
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
                      decoration: const InputDecoration(
                        labelText: 'Notes (Optional)',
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
                        backgroundColor: accentColor,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      icon: const Icon(LucideIcons.fileCheck, size: 18),
                      label: Text(
                        _submitting
                            ? 'Saving...'
                            : (_isReturn
                                ? 'Save Return / Generate Invoice'
                                : 'Save Purchase / Generate Invoice'),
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
