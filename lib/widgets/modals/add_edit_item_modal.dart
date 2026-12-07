import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/constants/app_colors.dart';
import '../../core/constants/app_constants.dart';
import '../../core/utils/date_utils.dart';
import '../../core/utils/text_direction_utils.dart';
import '../../models/inventory_item.dart';
import '../../providers/app_settings_provider.dart';
import '../../providers/inventory_provider.dart';
import '../celebration_confetti.dart';
import 'invoice_preview_modal.dart';

class AddEditItemModal extends ConsumerStatefulWidget {
  final InventoryItem? editItem;

  const AddEditItemModal({super.key, this.editItem});

  static Future<void> show(BuildContext context, {InventoryItem? editItem}) {
    return showDialog<void>(
      context: context,
      builder: (_) => AddEditItemModal(editItem: editItem),
    );
  }

  @override
  ConsumerState<AddEditItemModal> createState() => _AddEditItemModalState();
}

class _AddEditItemModalState extends ConsumerState<AddEditItemModal> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _modelCtrl;
  late final TextEditingController _nameCtrl;
  late final TextEditingController _oracleCtrl;
  late final TextEditingController _qtyCtrl;
  late final TextEditingController _dateCtrl;
  late final TextEditingController _notesCtrl;

  late String _warehouse;
  bool _recordAsPurchase = false;
  bool _saving = false;
  String? _error;

  bool get _isEditing => widget.editItem != null;

  @override
  void initState() {
    super.initState();
    final item = widget.editItem;
    _modelCtrl = TextEditingController(text: item?.modelNumber ?? '');
    _nameCtrl = TextEditingController(text: item?.itemName ?? '');
    _oracleCtrl = TextEditingController(text: item?.oracleCode ?? '');
    _warehouse = (item != null && kWarehouses.contains(item.warehouseNumber))
        ? item.warehouseNumber
        : kDefaultWarehouse;

    final initialQty = item == null
        ? 1
        : (item.isInWarehouse
            ? (item.effectiveWarehouseQuantities[_warehouse] ?? item.quantity)
            : item.quantity);

    _qtyCtrl = TextEditingController(text: '$initialQty');
    _dateCtrl = TextEditingController(text: item?.dateAdded ?? AppDateUtils.today());
    _notesCtrl = TextEditingController(text: item?.notes ?? '');
  }

  @override
  void dispose() {
    _modelCtrl.dispose();
    _nameCtrl.dispose();
    _oracleCtrl.dispose();
    _qtyCtrl.dispose();
    _dateCtrl.dispose();
    _notesCtrl.dispose();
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

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });

    final service = ref.read(inventoryServiceProvider);
    final model = _modelCtrl.text.trim().toUpperCase();
    final name = _nameCtrl.text.trim();
    final oracle = _oracleCtrl.text.trim();
    final qty = int.tryParse(TextDirectionUtils.normalizeDigits(_qtyCtrl.text.trim())) ?? 1;
    final date = _dateCtrl.text.trim().isEmpty ? AppDateUtils.today() : _dateCtrl.text.trim();
    final notes = _notesCtrl.text.trim();

    if (_isEditing) {
      // Quantity is strictly locked in Edit modal — always preserve existing stock
      final origWh = widget.editItem!.warehouseNumber;
      final lockedQty = widget.editItem!.isInWarehouse
          ? (widget.editItem!.effectiveWarehouseQuantities[origWh] ??
              widget.editItem!.quantity)
          : widget.editItem!.quantity;
      final res = await service.updateItemDetails(
        widget.editItem!.id,
        modelNumber: model,
        itemName: name,
        oracleCode: oracle,
        warehouseNumber: origWh,
        quantity: lockedQty,
        dateAdded: date,
        notes: notes,
      );
      if (!mounted) return;
      if (!res.success) {
        setState(() {
          _saving = false;
          _error = res.error;
        });
        return;
      }
      CelebrationConfetti.show(context);
      Navigator.of(context).pop();
    } else if (_recordAsPurchase) {
      final res = await service.purchaseReturnItem(
        modelNumber: model,
        itemName: name,
        oracleCode: oracle,
        warehouseNumber: _warehouse,
        quantity: qty,
        date: date,
        notes: notes,
        transactionType: 'Purchase',
      );
      if (!mounted) return;
      if (!res.success) {
        setState(() {
          _saving = false;
          _error = res.error;
        });
        return;
      }
      CelebrationConfetti.show(context);
      Navigator.of(context).pop();
      if (res.data != null) {
        InvoicePreviewModal.show(context, res.data!);
      }
    } else {
      final res = await service.addItem(
        modelNumber: model,
        itemName: name,
        oracleCode: oracle,
        warehouseNumber: _warehouse,
        quantity: qty,
        dateAdded: date,
        notes: notes,
      );
      if (!mounted) return;
      if (!res.success) {
        setState(() {
          _saving = false;
          _error = res.error;
        });
        return;
      }
      CelebrationConfetti.show(context);
      Navigator.of(context).pop();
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
    return Dialog(
      insetPadding: const EdgeInsets.all(16),
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(22),
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: palette.soft,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        LucideIcons.packagePlus,
                        color: palette.accent,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        _isEditing ? 'Edit Item Details' : 'Add Warehouse Item',
                        style: GoogleFonts.inter(
                          fontSize: 18,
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
                const SizedBox(height: 18),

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

                TextFormField(
                  controller: _modelCtrl,
                  textCapitalization: TextCapitalization.characters,
                  style: GoogleFonts.jetBrainsMono(fontWeight: FontWeight.w700),
                  decoration: const InputDecoration(
                    labelText: 'Model Number *',
                    hintText: 'e.g. UASG24SH',
                  ),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Required' : null,
                ),
                const SizedBox(height: 12),

                TextFormField(
                  controller: _nameCtrl,
                  textDirection: TextDirectionUtils.detectDirection(_nameCtrl.text),
                  onChanged: (_) => setState(() {}),
                  style: TextDirectionUtils.applyArabicFont(
                    _nameCtrl.text,
                    GoogleFonts.inter(),
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Item Name',
                    hintText: 'Product description',
                  ),
                ),
                const SizedBox(height: 12),

                TextFormField(
                  controller: _oracleCtrl,
                  style: GoogleFonts.jetBrainsMono(),
                  decoration: const InputDecoration(
                    labelText: 'Oracle Code (Optional)',
                    hintText: 'e.g. ORC-1001',
                  ),
                ),
                const SizedBox(height: 12),

                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        value: _warehouse,
                        decoration: const InputDecoration(
                          labelText: 'Warehouse Number',
                        ),
                        items: whOptions
                            .map((wh) => DropdownMenuItem(
                                  value: wh,
                                  child: Text('WH #$wh'),
                                ))
                            .toList(),
                        onChanged: _isEditing
                            ? null
                            : (v) {
                                if (v == null) return;
                                setState(() => _warehouse = v);
                              },
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: _qtyCtrl,
                        readOnly: _isEditing,
                        enabled: !_isEditing,
                        keyboardType: TextInputType.number,
                        style: GoogleFonts.jetBrainsMono(
                          fontWeight: FontWeight.w700,
                          color: _isEditing
                              ? AppColors.textMuted
                              : AppColors.textPrimary,
                        ),
                        decoration: InputDecoration(
                          labelText:
                              _isEditing ? 'Quantity (Locked)' : 'Quantity',
                          prefixIcon: _isEditing
                              ? const Icon(LucideIcons.lock, size: 15)
                              : null,
                          filled: _isEditing,
                          fillColor: _isEditing ? AppColors.slate100 : null,
                        ),
                        validator: (v) {
                          if (_isEditing) return null;
                          final n = int.tryParse(
                              TextDirectionUtils.normalizeDigits(v ?? ''));
                          if (n == null || n < 1) {
                            return 'Enter >= 1';
                          }
                          return null;
                        },
                      ),
                    ),
                  ],
                ),
                if (_isEditing)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      'Stock quantity cannot be edited here. Use Purchase or Sell invoices to adjust stock.',
                      style: GoogleFonts.inter(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                const SizedBox(height: 12),

                TextFormField(
                  controller: _dateCtrl,
                  readOnly: true,
                  onTap: _pickDate,
                  decoration: const InputDecoration(
                    labelText: 'Date Added',
                    suffixIcon: Icon(LucideIcons.calendar, size: 18),
                  ),
                ),
                const SizedBox(height: 12),

                TextFormField(
                  controller: _notesCtrl,
                  maxLines: 3,
                  textDirection: TextDirectionUtils.detectDirection(_notesCtrl.text),
                  onChanged: (_) => setState(() {}),
                  style: TextDirectionUtils.applyArabicFont(
                    _notesCtrl.text,
                    GoogleFonts.inter(),
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Note',
                    hintText: 'Optional warehouse notes...',
                  ),
                ),

                if (!_isEditing) ...[
                  const SizedBox(height: 14),
                  InkWell(
                    onTap: () =>
                        setState(() => _recordAsPurchase = !_recordAsPurchase),
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.blueSoft,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppColors.blueBorder),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Purchase Item',
                                  style: GoogleFonts.inter(
                                    color: AppColors.infoBlue,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 13.5,
                                  ),
                                ),
                                Text(
                                  'Also record in Purchase Items tab',
                                  style: GoogleFonts.inter(
                                    color: AppColors.textSecondary,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Switch(
                            value: _recordAsPurchase,
                            activeColor: AppColors.infoBlue,
                            onChanged: (v) =>
                                setState(() => _recordAsPurchase = v),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],

                const SizedBox(height: 20),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed:
                            _saving ? null : () => Navigator.of(context).pop(),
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
                      child: FilledButton(
                        onPressed: _saving ? null : _submit,
                        style: FilledButton.styleFrom(
                          backgroundColor: palette.accent,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: Text(
                          _saving
                              ? 'Saving...'
                              : (_isEditing
                                  ? 'Save Changes'
                                  : (_recordAsPurchase
                                      ? 'Add & Record Purchase'
                                      : 'Add Item')),
                          style: GoogleFonts.inter(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
