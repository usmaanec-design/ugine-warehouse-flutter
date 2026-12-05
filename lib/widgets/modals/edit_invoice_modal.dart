import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/constants/app_colors.dart';
import '../../core/constants/app_constants.dart';
import '../../core/utils/date_utils.dart';
import '../../core/utils/text_direction_utils.dart';
import '../../models/invoice.dart';
import '../../providers/app_settings_provider.dart';
import '../../providers/auth_pin_provider.dart';
import '../../providers/inventory_provider.dart';
import '../celebration_confetti.dart';

class _EditableLine {
  final String keyId;
  final TextEditingController modelCtrl;
  final TextEditingController nameCtrl;
  final TextEditingController qtyCtrl;
  String warehouseNumber;

  _EditableLine({
    required this.keyId,
    required String model,
    required String name,
    required int qty,
    required this.warehouseNumber,
  })  : modelCtrl = TextEditingController(text: model),
        nameCtrl = TextEditingController(text: name),
        qtyCtrl = TextEditingController(text: '$qty');

  void dispose() {
    modelCtrl.dispose();
    nameCtrl.dispose();
    qtyCtrl.dispose();
  }
}

class EditInvoiceModal extends ConsumerStatefulWidget {
  final Invoice invoice;

  const EditInvoiceModal({super.key, required this.invoice});

  static Future<void> show(BuildContext context, Invoice invoice) {
    return showDialog<void>(
      context: context,
      builder: (_) => EditInvoiceModal(invoice: invoice),
    );
  }

  @override
  ConsumerState<EditInvoiceModal> createState() => _EditInvoiceModalState();
}

class _EditInvoiceModalState extends ConsumerState<EditInvoiceModal>
    with SingleTickerProviderStateMixin {
  late final TextEditingController _customerCtrl;
  late final TextEditingController _vehicleNoCtrl;
  late final TextEditingController _dateCtrl;
  late final TextEditingController _notesCtrl;
  late String _vehicleType;
  late final List<_EditableLine> _lines;

  final _scrollCtrl = ScrollController();
  late final AnimationController _blinkCtrl;
  String? _highlightedLineKey;
  int _keyCounter = 0;

  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _blinkCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 360),
    );
    final inv = widget.invoice;
    _customerCtrl = TextEditingController(text: inv.customerName);
    _vehicleNoCtrl = TextEditingController(text: inv.vehicleNumber ?? '');
    _dateCtrl = TextEditingController(text: inv.saleDate);
    _notesCtrl = TextEditingController(text: inv.notes ?? '');
    _vehicleType = kVehicleTypes.contains(inv.vehicleType)
        ? inv.vehicleType!
        : 'Vehicle#';
    _lines = inv.items
        .map((l) => _EditableLine(
              keyId: 'line_${_keyCounter++}',
              model: l.modelNumber,
              name: l.itemName,
              qty: l.quantity,
              warehouseNumber: kWarehouses.contains(l.warehouseNumber)
                  ? l.warehouseNumber
                  : kDefaultWarehouse,
            ))
        .toList();
    if (_lines.isEmpty) {
      _lines.add(_EditableLine(
        keyId: 'line_${_keyCounter++}',
        model: '',
        name: '',
        qty: 1,
        warehouseNumber: kDefaultWarehouse,
      ));
    }
  }

  @override
  void dispose() {
    _scrollCtrl.dispose();
    _blinkCtrl.dispose();
    _customerCtrl.dispose();
    _vehicleNoCtrl.dispose();
    _dateCtrl.dispose();
    _notesCtrl.dispose();
    for (final l in _lines) {
      l.dispose();
    }
    super.dispose();
  }

  void _addNewLineAtFront() {
    final newKey = 'line_${_keyCounter++}';
    setState(() {
      _lines.insert(
        0,
        _EditableLine(
          keyId: newKey,
          model: '',
          name: '',
          qty: 1,
          warehouseNumber: ref.read(appSettingsProvider).defaultWarehouse,
        ),
      );
      _highlightedLineKey = newKey;
    });

    // Smoothly scroll to show the newly inserted front item
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollCtrl.hasClients) {
        _scrollCtrl.animateTo(
          160,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOutCubic,
        );
      }
    });

    // Blink/pulse animation for 1.8s so user immediately sees the new item
    _blinkCtrl.repeat(reverse: true);
    Future<void>.delayed(const Duration(milliseconds: 1800), () {
      if (!mounted) return;
      if (_highlightedLineKey == newKey) {
        _blinkCtrl.stop();
        _blinkCtrl.value = 0;
        setState(() => _highlightedLineKey = null);
      }
    });
  }

  int get _liveTotalQty {
    var total = 0;
    for (final l in _lines) {
      total += int.tryParse(
              TextDirectionUtils.normalizeDigits(l.qtyCtrl.text.trim())) ??
          0;
    }
    return total;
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

  Future<void> _save() async {
    final parsedLines = <InvoiceLineItem>[];
    for (var i = 0; i < _lines.length; i++) {
      final l = _lines[i];
      final model = l.modelCtrl.text.trim().toUpperCase();
      final qty = int.tryParse(
              TextDirectionUtils.normalizeDigits(l.qtyCtrl.text.trim())) ??
          0;
      if (model.isEmpty) {
        setState(() => _error = 'Item #${i + 1}: Model Number is required.');
        return;
      }
      if (qty <= 0) {
        setState(() => _error = 'Item #${i + 1}: Quantity must be >= 1.');
        return;
      }
      parsedLines.add(InvoiceLineItem(
        modelNumber: model,
        itemName: l.nameCtrl.text.trim().isEmpty
            ? model
            : l.nameCtrl.text.trim(),
        warehouseNumber: l.warehouseNumber,
        quantity: qty,
      ));
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    final updated = widget.invoice.copyWith(
      customerName: _customerCtrl.text.trim(),
      vehicleType: _vehicleType,
      vehicleNumber: _vehicleNoCtrl.text.trim().toUpperCase(),
      saleDate: _dateCtrl.text.trim(),
      notes: _notesCtrl.text.trim(),
      items: parsedLines,
    );

    final userName = ref.read(pinAuthProvider).userName;
    final res = await ref.read(inventoryServiceProvider).updateInvoice(
          widget.invoice.invoiceNumber,
          updated,
          modifiedBy: userName,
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

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(appSettingsProvider);
    final palette = settings.palette;
    final type = widget.invoice.resolvedType;
    final summaries = ref.watch(modelSummariesProvider);

    return Dialog(
      insetPadding: const EdgeInsets.all(14),
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 700, maxHeight: 860),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Header Banner
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
              decoration: BoxDecoration(gradient: palette.headerGradient),
              child: Row(
                children: [
                  const Icon(
                    LucideIcons.filePenLine,
                    color: AppColors.lightEmeraldGlow,
                    size: 20,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Editing $type Invoice',
                      style: GoogleFonts.inter(
                        color: Colors.white,
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: AppColors.primaryDarkEmerald,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: AppColors.lightEmeraldGlow.withValues(alpha: 0.4),
                      ),
                    ),
                    child: Text(
                      widget.invoice.invoiceNumber,
                      style: GoogleFonts.jetBrainsMono(
                        color: AppColors.lightEmeraldGlow,
                        fontWeight: FontWeight.w800,
                        fontSize: 13,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(LucideIcons.x, color: Colors.white70),
                  ),
                ],
              ),
            ),

            // Body
            Flexible(
              child: SingleChildScrollView(
                controller: _scrollCtrl,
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

                    TextField(
                      controller: _customerCtrl,
                      textDirection:
                          TextDirectionUtils.detectDirection(_customerCtrl.text),
                      onChanged: (_) => setState(() {}),
                      style: TextDirectionUtils.applyArabicFont(
                        _customerCtrl.text,
                        GoogleFonts.inter(fontWeight: FontWeight.w600),
                      ),
                      decoration: InputDecoration(
                        labelText: type == 'Purchase'
                            ? 'Supplier Name'
                            : 'Customer / Party Name',
                      ),
                    ),
                    const SizedBox(height: 12),

                    Row(
                      children: [
                        SizedBox(
                          width: 130,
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
                            style: GoogleFonts.jetBrainsMono(),
                            decoration:
                                const InputDecoration(labelText: 'Ref / Vehicle #'),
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
                              labelText: 'Date',
                              suffixIcon: Icon(LucideIcons.calendar, size: 16),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),

                    TextField(
                      controller: _notesCtrl,
                      maxLines: 2,
                      textDirection:
                          TextDirectionUtils.detectDirection(_notesCtrl.text),
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(labelText: 'Notes'),
                    ),
                    const SizedBox(height: 18),

                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Invoice Line Items',
                          style: GoogleFonts.inter(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        FilledButton.icon(
                          onPressed: _addNewLineAtFront,
                          style: FilledButton.styleFrom(
                            backgroundColor: palette.accent,
                            foregroundColor: Colors.white,
                            visualDensity: VisualDensity.compact,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                          ),
                          icon: const Icon(LucideIcons.plus, size: 15),
                          label: const Text('Add Item Line'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),

                    for (var i = 0; i < _lines.length; i++) ...[
                      AnimatedBuilder(
                        key: ValueKey(_lines[i].keyId),
                        animation: _blinkCtrl,
                        builder: (context, child) {
                          final isNew = _highlightedLineKey == _lines[i].keyId;
                          final blinkVal = isNew ? _blinkCtrl.value : 0.0;
                          return Container(
                            margin: const EdgeInsets.only(bottom: 10),
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: isNew
                                  ? Color.lerp(
                                      palette.soft,
                                      palette.soft200,
                                      blinkVal,
                                    )
                                  : AppColors.pageBackground,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: isNew
                                    ? palette.accent
                                    : AppColors.border,
                                width: isNew ? 2.2 : 1,
                              ),
                              boxShadow: isNew
                                  ? [
                                      BoxShadow(
                                        color: palette.accent.withValues(
                                            alpha: 0.25 + blinkVal * 0.25),
                                        blurRadius: 14,
                                      ),
                                    ]
                                  : null,
                            ),
                            child: child,
                          );
                        },
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Row(
                                  children: [
                                    Text(
                                      'Item #${i + 1}',
                                      style: GoogleFonts.jetBrainsMono(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 12,
                                        color: AppColors.textSecondary,
                                      ),
                                    ),
                                    if (_highlightedLineKey ==
                                        _lines[i].keyId) ...[
                                      const SizedBox(width: 8),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 7,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color: palette.accent,
                                          borderRadius:
                                              BorderRadius.circular(6),
                                        ),
                                        child: Text(
                                          'NEW ITEM ADDED',
                                          style: GoogleFonts.jetBrainsMono(
                                            color: Colors.white,
                                            fontSize: 9.5,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  onPressed: _lines.length <= 1
                                      ? null
                                      : () {
                                          setState(() {
                                            _lines[i].dispose();
                                            _lines.removeAt(i);
                                          });
                                        },
                                  icon: Icon(
                                    LucideIcons.trash2,
                                    size: 16,
                                    color: _lines.length <= 1
                                        ? AppColors.slate400
                                        : AppColors.dangerRose,
                                  ),
                                ),
                              ],
                            ),
                            Row(
                              children: [
                                Expanded(
                                  flex: 2,
                                  child: Autocomplete<String>(
                                    initialValue: _lines[i].modelCtrl.value,
                                    optionsBuilder: (val) {
                                      final q = val.text.trim().toLowerCase();
                                      if (q.isEmpty) {
                                        return summaries
                                            .take(8)
                                            .map((s) => s.modelNumber);
                                      }
                                      return summaries
                                          .where((s) =>
                                              s.modelNumber
                                                  .toLowerCase()
                                                  .contains(q) ||
                                              s.itemName
                                                  .toLowerCase()
                                                  .contains(q))
                                          .take(8)
                                          .map((s) => s.modelNumber);
                                    },
                                    onSelected: (selection) {
                                      _lines[i].modelCtrl.text = selection;
                                      final match = summaries
                                          .where(
                                              (s) => s.modelNumber == selection)
                                          .firstOrNull;
                                      if (match != null) {
                                        _lines[i].nameCtrl.text =
                                            match.itemName;
                                      }
                                      setState(() {});
                                    },
                                    fieldViewBuilder: (ctx, ctrl, focus, _) {
                                      ctrl.addListener(() {
                                        _lines[i].modelCtrl.text = ctrl.text;
                                      });
                                      return TextField(
                                        controller: ctrl,
                                        focusNode: focus,
                                        textCapitalization:
                                            TextCapitalization.characters,
                                        style: GoogleFonts.jetBrainsMono(
                                            fontWeight: FontWeight.w700,
                                            fontSize: 13),
                                        decoration: const InputDecoration(
                                            labelText: 'Model #'),
                                      );
                                    },
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  flex: 3,
                                  child: TextField(
                                    controller: _lines[i].nameCtrl,
                                    decoration: const InputDecoration(
                                        labelText: 'Item Description'),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Expanded(
                                  child: DropdownButtonFormField<String>(
                                    value: _lines[i].warehouseNumber,
                                    decoration: const InputDecoration(
                                        labelText: 'Warehouse'),
                                    items: {
                                      ...settings.visibleWarehouses,
                                      _lines[i].warehouseNumber,
                                    }
                                        .map((wh) => DropdownMenuItem(
                                              value: wh,
                                              child: Text('WH #$wh'),
                                            ))
                                        .toList(),
                                    onChanged: (v) {
                                      if (v != null) {
                                        setState(() =>
                                            _lines[i].warehouseNumber = v);
                                      }
                                    },
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: TextField(
                                    controller: _lines[i].qtyCtrl,
                                    keyboardType: TextInputType.number,
                                    onChanged: (_) => setState(() {}),
                                    style: GoogleFonts.jetBrainsMono(
                                        fontWeight: FontWeight.w700),
                                    decoration: const InputDecoration(
                                        labelText: 'Qty (PCS)'),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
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
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.emerald50,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      'Total Quantity: $_liveTotalQty PCS',
                      style: GoogleFonts.jetBrainsMono(
                        color: AppColors.primaryDarkEmerald,
                        fontWeight: FontWeight.w800,
                        fontSize: 12.5,
                      ),
                    ),
                  ),
                  const Spacer(),
                  OutlinedButton(
                    onPressed:
                        _saving ? null : () => Navigator.of(context).pop(),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 13,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: const Text('Cancel'),
                  ),
                  const SizedBox(width: 10),
                  FilledButton(
                    onPressed: _saving ? null : _save,
                    style: FilledButton.styleFrom(
                      backgroundColor: palette.accent,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 22,
                        vertical: 13,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: Text(
                      _saving ? 'Saving...' : 'Save Changes',
                      style: GoogleFonts.inter(fontWeight: FontWeight.w700),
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
