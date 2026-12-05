import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/constants/app_colors.dart';
import '../../core/constants/app_constants.dart';
import '../../core/utils/text_direction_utils.dart';
import '../../providers/inventory_provider.dart';
import '../../services/firestore_inventory_service.dart';

class ItemHistoryModal extends ConsumerWidget {
  final String modelNumber;

  const ItemHistoryModal({super.key, required this.modelNumber});

  static Future<void> show(BuildContext context, String modelNumber) {
    return showDialog<void>(
      context: context,
      builder: (_) => ItemHistoryModal(modelNumber: modelNumber),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = ref.watch(itemsListProvider);
    final transactions = ref.watch(transactionsListProvider);
    final summary = FirestoreInventoryService.getModelSummary(
      modelNumber: modelNumber,
      allItems: items,
      allTransactions: transactions,
    );

    final inStockWarehouses = kWarehouses
        .where((wh) => (summary.warehouseBreakdown[wh]?.inStockQuantity ?? 0) > 0)
        .toList();

    return Dialog(
      insetPadding: const EdgeInsets.all(16),
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.blueSoft,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: AppColors.blueBorder),
                    ),
                    child: Text(
                      summary.modelNumber,
                      style: GoogleFonts.jetBrainsMono(
                        color: AppColors.infoBlue,
                        fontWeight: FontWeight.w800,
                        fontSize: 13.5,
                      ),
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(LucideIcons.x, size: 20),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              AutoDirText(
                summary.itemName,
                style: GoogleFonts.inter(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textPrimary,
                ),
              ),
              if (summary.oracleCode.isNotEmpty) ...[
                const SizedBox(height: 3),
                Text(
                  'Oracle Code: ${summary.oracleCode}',
                  style: GoogleFonts.jetBrainsMono(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
              const SizedBox(height: 16),

              // 3 KPI tiles
              Row(
                children: [
                  _KpiTile(
                    label: 'Total Items',
                    value: '${summary.totalQuantity}',
                    bg: AppColors.slate100,
                    fg: AppColors.textPrimary,
                  ),
                  const SizedBox(width: 10),
                  _KpiTile(
                    label: 'Total Sold',
                    value: '${summary.totalSold}',
                    bg: AppColors.blueSoft,
                    fg: AppColors.infoBlue,
                  ),
                  const SizedBox(width: 10),
                  _KpiTile(
                    label: 'In Stock',
                    value: '${summary.totalInWarehouse}',
                    bg: AppColors.emerald50,
                    fg: AppColors.accentEmerald,
                  ),
                ],
              ),
              const SizedBox(height: 16),

              Text(
                'Warehouses In Stock',
                style: GoogleFonts.inter(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 8),
              if (inStockWarehouses.isEmpty)
                Text(
                  'Out of stock across all warehouses.',
                  style: GoogleFonts.inter(
                    color: AppColors.dangerRose,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                )
              else
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: inStockWarehouses.map((wh) {
                    final qty =
                        summary.warehouseBreakdown[wh]?.inStockQuantity ?? 0;
                    return Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.emerald50,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: AppColors.emerald200),
                      ),
                      child: Text(
                        'WH #$wh ($qty)',
                        style: GoogleFonts.jetBrainsMono(
                          color: AppColors.primaryDarkEmerald,
                          fontWeight: FontWeight.w700,
                          fontSize: 12.5,
                        ),
                      ),
                    );
                  }).toList(),
                ),

              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.pageBackground,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.border),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Latest Date Added',
                      style: GoogleFonts.inter(
                        fontSize: 12.5,
                        color: AppColors.textSecondary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      summary.latestDateAdded,
                      style: GoogleFonts.jetBrainsMono(
                        fontSize: 12.5,
                        color: AppColors.textPrimary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _KpiTile extends StatelessWidget {
  final String label;
  final String value;
  final Color bg;
  final Color fg;

  const _KpiTile({
    required this.label,
    required this.value,
    required this.bg,
    required this.fg,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          children: [
            Text(
              value,
              style: GoogleFonts.jetBrainsMono(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: fg,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: GoogleFonts.inter(
                fontSize: 11.5,
                color: AppColors.textSecondary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
