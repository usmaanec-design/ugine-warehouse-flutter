import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/constants/app_colors.dart';
import '../../core/constants/app_constants.dart';
import '../../providers/app_settings_provider.dart';
import '../../providers/inventory_provider.dart';
import '../../services/excel_service.dart';

class ExcelImportModal extends ConsumerStatefulWidget {
  const ExcelImportModal({super.key});

  static Future<void> show(BuildContext context) {
    return showDialog<void>(
      context: context,
      builder: (_) => const ExcelImportModal(),
    );
  }

  @override
  ConsumerState<ExcelImportModal> createState() => _ExcelImportModalState();
}

class _ExcelImportModalState extends ConsumerState<ExcelImportModal> {
  String _defaultWarehouse = kDefaultWarehouse;
  bool _replaceExistingStock = false;
  bool _importing = false;
  double _progress = 0;
  String? _statusMessage;
  bool _isError = false;

  Future<void> _pickAndImport() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['xlsx', 'xls'],
        withData: true,
      );
      if (result == null || result.files.isEmpty) return;
      final bytes = result.files.first.bytes;
      if (bytes == null) {
        setState(() {
          _isError = true;
          _statusMessage = 'Could not read file bytes.';
        });
        return;
      }

      setState(() {
        _importing = true;
        _isError = false;
        _progress = 0.15;
        _statusMessage = 'Reading Excel workbook...';
      });
      await Future<void>.delayed(const Duration(milliseconds: 120));

      setState(() {
        _progress = 0.30;
        _statusMessage =
            'Matching columns (WH #10, #26, #25, #21, #19) & parsing rows...';
      });
      final rows = ExcelService.parseExcelBytes(
        bytes,
        defaultWarehouse: _defaultWarehouse,
      );

      if (rows.isEmpty) {
        setState(() {
          _importing = false;
          _isError = true;
          _progress = 0;
          _statusMessage = 'No valid stock rows found in the spreadsheet.';
        });
        return;
      }

      final uniqueModels =
          rows.map((r) => r.modelNumber.trim().toUpperCase()).toSet().length;

      setState(() {
        _progress = 0.60;
        _statusMessage =
            'Uploading $uniqueModels model(s) across ${rows.length} warehouse entries...';
      });

      final service = ref.read(inventoryServiceProvider);
      final res = await service.importBulkItems(
        rows,
        replaceExistingStock: _replaceExistingStock,
      );

      setState(() {
        _progress = 0.85;
        _statusMessage = 'Finalizing multi-warehouse totals...';
      });
      await Future<void>.delayed(const Duration(milliseconds: 120));

      if (!mounted) return;
      if (!res.success) {
        setState(() {
          _importing = false;
          _isError = true;
          _statusMessage = res.error ?? 'Import failed.';
        });
        return;
      }

      setState(() {
        _importing = false;
        _progress = 1.0;
        _isError = false;
        _statusMessage =
            'Done! Uploaded $uniqueModels model(s) (${res.data ?? rows.length} warehouse stock entries) in one go!';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _importing = false;
        _isError = true;
        _progress = 0;
        _statusMessage = 'Import error: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(appSettingsProvider);
    final palette = settings.palette;
    final whOptions = {
      ...settings.visibleWarehouses,
      _defaultWarehouse,
    }.toList();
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
                      color: palette.soft,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      LucideIcons.fileSpreadsheet,
                      color: palette.accent,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'One-Go Excel Inventory Upload',
                      style: GoogleFonts.plusJakartaSans(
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
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.pageBackground,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.border),
                ),
                child: Text(
                  'Supports the exact 15-column Inventory sheet (SR #, Model Number, Item Name, Total Quantity, Primary Warehouse, Date Added, Notes, WH #10, WH #26, WH #25, WH #21, WH #19) as well as simple 5-column sheets & Arabic digits (٠١٢٣).',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                    height: 1.45,
                  ),
                ),
              ),
              const SizedBox(height: 14),

              DropdownButtonFormField<String>(
                value: _defaultWarehouse,
                decoration: const InputDecoration(
                  labelText: 'Fallback Warehouse (if WH columns are empty)',
                ),
                items: whOptions
                    .map((wh) => DropdownMenuItem(
                          value: wh,
                          child: Text('WH #$wh'),
                        ))
                    .toList(),
                onChanged: _importing
                    ? null
                    : (v) {
                        if (v != null) setState(() => _defaultWarehouse = v);
                      },
              ),
              const SizedBox(height: 12),

              // Mode Toggle: Merge vs Replace Exact Stock
              InkWell(
                onTap: _importing
                    ? null
                    : () => setState(
                        () => _replaceExistingStock = !_replaceExistingStock),
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: _replaceExistingStock
                        ? AppColors.amberSoft
                        : AppColors.blueSoft,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: _replaceExistingStock
                          ? AppColors.amberBorder
                          : AppColors.blueBorder,
                    ),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _replaceExistingStock
                                  ? 'Mode: Set Exact Stock (Replace)'
                                  : 'Mode: Add / Merge Stock',
                              style: GoogleFonts.plusJakartaSans(
                                fontWeight: FontWeight.w800,
                                fontSize: 13,
                                color: _replaceExistingStock
                                    ? AppColors.amberText
                                    : AppColors.infoBlue,
                              ),
                            ),
                            Text(
                              _replaceExistingStock
                                  ? 'Overwrites existing model quantities with exact Excel sheet values'
                                  : 'Adds Excel quantities on top of existing warehouse stock',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 11.5,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Switch(
                        value: _replaceExistingStock,
                        onChanged: _importing
                            ? null
                            : (v) => setState(() => _replaceExistingStock = v),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),

              OutlinedButton.icon(
                onPressed: _importing ? null : ExcelService.downloadTemplate,
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                icon: const Icon(LucideIcons.download, size: 18),
                label: Text(
                  'Download 15-Column Excel Template (.xlsx)',
                  style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w700),
                ),
              ),
              const SizedBox(height: 10),

              FilledButton.icon(
                onPressed: _importing ? null : _pickAndImport,
                style: FilledButton.styleFrom(
                  backgroundColor: palette.accent,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                icon: const Icon(LucideIcons.upload, size: 18),
                label: Text(
                  _importing
                      ? 'Uploading Inventory...'
                      : 'Select Excel File (.xlsx / .xls)',
                  style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w700),
                ),
              ),

              if (_progress > 0 || _statusMessage != null) ...[
                const SizedBox(height: 16),
                if (_progress > 0) ...[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: LinearProgressIndicator(
                      value: _progress,
                      minHeight: 8,
                      backgroundColor: AppColors.slate100,
                      color: _isError
                          ? AppColors.dangerRose
                          : (_progress >= 1.0
                              ? const Color(0xFF059669)
                              : AppColors.blue600),
                    ),
                  ),
                  const SizedBox(height: 6),
                ],
                if (_statusMessage != null)
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: _isError
                          ? AppColors.roseSoft
                          : (_progress >= 1.0
                              ? const Color(0xFFECFDF5)
                              : AppColors.blueSoft),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      '${(_progress * 100).round()}% — $_statusMessage',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: _isError
                            ? AppColors.dangerRose
                            : (_progress >= 1.0
                                ? const Color(0xFF047857)
                                : AppColors.infoBlue),
                      ),
                    ),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
