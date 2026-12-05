import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/constants/app_colors.dart';
import '../../core/utils/text_direction_utils.dart';
import '../../providers/app_settings_provider.dart';
import '../../providers/auth_pin_provider.dart';
import '../../providers/inventory_provider.dart';
import 'item_history_modal.dart';
import 'sell_multiple_modal.dart';

class GlobalSearchModal extends ConsumerStatefulWidget {
  const GlobalSearchModal({super.key});

  static Future<void> show(BuildContext context) {
    return showDialog<void>(
      context: context,
      builder: (_) => const GlobalSearchModal(),
    );
  }

  @override
  ConsumerState<GlobalSearchModal> createState() => _GlobalSearchModalState();
}

class _GlobalSearchModalState extends ConsumerState<GlobalSearchModal> {
  final _searchCtrl = TextEditingController();

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(appSettingsProvider);
    final palette = settings.palette;
    final isViewOnly = ref.watch(pinAuthProvider).isViewOnly;
    final summaries = ref.watch(modelSummariesProvider);
    final items = ref.watch(itemsListProvider);
    final query = _searchCtrl.text.trim().toLowerCase();

    // Match models by Model #, Item Name, Oracle Code, Customer, or Vehicle #
    final matched = summaries.where((s) {
      if (query.isEmpty) return true;
      if (s.modelNumber.toLowerCase().contains(query)) return true;
      if (s.itemName.toLowerCase().contains(query)) return true;
      if (s.oracleCode.toLowerCase().contains(query)) return true;
      for (final rec in s.itemRecords) {
        if ((rec.customerName ?? '').toLowerCase().contains(query)) return true;
        if ((rec.vehicleNumber ?? '').toLowerCase().contains(query)) return true;
        if ((rec.invoiceNumber ?? '').toLowerCase().contains(query)) return true;
      }
      return false;
    }).toList();

    final quickChips = <String>[
      ...summaries.take(4).map((s) => s.modelNumber),
      if (items.any((i) => (i.vehicleNumber ?? '').toUpperCase().contains('TRK-')))
        'TRK-',
    ];

    return Dialog(
      insetPadding: const EdgeInsets.all(14),
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 820, maxHeight: 760),
        child: Column(
          children: [
            // Auto-focused search header
            Container(
              padding: const EdgeInsets.fromLTRB(18, 16, 12, 14),
              decoration: BoxDecoration(gradient: palette.headerGradient),
              child: Row(
                children: [
                  const Icon(
                    LucideIcons.search,
                    color: AppColors.lightEmeraldGlow,
                    size: 20,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      controller: _searchCtrl,
                      autofocus: true,
                      onChanged: (_) => setState(() {}),
                      style: GoogleFonts.inter(
                        color: Colors.white,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                      cursorColor: AppColors.lightEmeraldGlow,
                      decoration: InputDecoration(
                        hintText: 'Search Model #, Item Name, or Vehicle #',
                        hintStyle: GoogleFonts.inter(
                          color: AppColors.emerald200.withValues(alpha: 0.6),
                        ),
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        filled: false,
                        isDense: true,
                        contentPadding: EdgeInsets.zero,
                      ),
                    ),
                  ),
                  if (_searchCtrl.text.isNotEmpty)
                    IconButton(
                      onPressed: () => setState(() => _searchCtrl.clear()),
                      icon: const Icon(LucideIcons.x,
                          color: Colors.white70, size: 18),
                    ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(LucideIcons.x, color: Colors.white),
                  ),
                ],
              ),
            ),

            // Quick suggestion chips
            if (quickChips.isNotEmpty)
              Container(
                width: double.infinity,
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                color: AppColors.pageBackground,
                child: Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      'Quick:',
                      style: GoogleFonts.inter(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    for (final chip in quickChips)
                      ActionChip(
                        visualDensity: VisualDensity.compact,
                        label: Text(
                          chip == 'TRK-' ? 'TRK- Vehicles' : chip,
                          style: GoogleFonts.jetBrainsMono(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        onPressed: () => setState(() => _searchCtrl.text = chip),
                      ),
                  ],
                ),
              ),

            const Divider(height: 1, color: AppColors.border),

            // Results grid
            Expanded(
              child: matched.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            LucideIcons.searchX,
                            size: 40,
                            color: AppColors.slate400,
                          ),
                          const SizedBox(height: 10),
                          Text(
                            'No matching models found.',
                            style: GoogleFonts.inter(
                              color: AppColors.textSecondary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    )
                  : LayoutBuilder(
                      builder: (context, constraints) {
                        final cols = constraints.maxWidth >= 640 ? 2 : 1;
                        return GridView.builder(
                          padding: const EdgeInsets.all(16),
                          gridDelegate:
                              SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: cols,
                            crossAxisSpacing: 12,
                            mainAxisSpacing: 12,
                            mainAxisExtent: 176,
                          ),
                          itemCount: matched.length,
                          itemBuilder: (_, i) {
                            final s = matched[i];
                            final activeWhs = settings.visibleWarehouses
                                .where((wh) =>
                                    (s.warehouseBreakdown[wh]
                                            ?.inStockQuantity ??
                                        0) >
                                    0)
                                .toList();
                            return Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(color: AppColors.border),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 3,
                                        ),
                                        decoration: BoxDecoration(
                                          color: AppColors.blueSoft,
                                          borderRadius:
                                              BorderRadius.circular(6),
                                          border: Border.all(
                                              color: AppColors.blueBorder),
                                        ),
                                        child: Text(
                                          s.modelNumber,
                                          style: GoogleFonts.jetBrainsMono(
                                            color: AppColors.infoBlue,
                                            fontWeight: FontWeight.w800,
                                            fontSize: 12,
                                          ),
                                        ),
                                      ),
                                      const Spacer(),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 3,
                                        ),
                                        decoration: BoxDecoration(
                                          color: s.totalInWarehouse > 0
                                              ? AppColors.emerald50
                                              : AppColors.roseSoft,
                                          borderRadius:
                                              BorderRadius.circular(6),
                                        ),
                                        child: Text(
                                          'Available (${s.totalInWarehouse})',
                                          style: GoogleFonts.jetBrainsMono(
                                            color: s.totalInWarehouse > 0
                                                ? AppColors.accentEmerald
                                                : AppColors.dangerRose,
                                            fontWeight: FontWeight.w700,
                                            fontSize: 11,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  AutoDirText(
                                    s.itemName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: GoogleFonts.inter(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 13.5,
                                      color: AppColors.textPrimary,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'In Stock: ${s.totalInWarehouse} • Sold: ${s.totalSold}',
                                    style: GoogleFonts.inter(
                                      fontSize: 11.5,
                                      color: AppColors.textSecondary,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Expanded(
                                    child: Wrap(
                                      spacing: 5,
                                      runSpacing: 4,
                                      children: activeWhs.take(4).map((wh) {
                                        final q = s.warehouseBreakdown[wh]
                                                ?.inStockQuantity ??
                                            0;
                                        return Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 6,
                                            vertical: 2,
                                          ),
                                          decoration: BoxDecoration(
                                            color: AppColors.slate100,
                                            borderRadius:
                                                BorderRadius.circular(5),
                                          ),
                                          child: Text(
                                            'WH #$wh: $q',
                                            style: GoogleFonts.jetBrainsMono(
                                              fontSize: 10.5,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        );
                                      }).toList(),
                                    ),
                                  ),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: OutlinedButton(
                                          onPressed: () {
                                            Navigator.of(context).pop();
                                            ItemHistoryModal.show(
                                                context, s.modelNumber);
                                          },
                                          style: OutlinedButton.styleFrom(
                                            padding: const EdgeInsets.symmetric(
                                                vertical: 6),
                                            visualDensity: VisualDensity.compact,
                                          ),
                                          child: Text(
                                            'View Full History Log',
                                            style: GoogleFonts.inter(
                                                fontSize: 11.5,
                                                fontWeight: FontWeight.w700),
                                          ),
                                        ),
                                      ),
                                      if (!isViewOnly) ...[
                                        const SizedBox(width: 8),
                                        FilledButton(
                                          onPressed: s.totalInWarehouse <= 0
                                              ? null
                                              : () {
                                                  Navigator.of(context).pop();
                                                  SellMultipleModal.show(
                                                    context,
                                                    preselectedModel:
                                                        s.modelNumber,
                                                  );
                                                },
                                          style: FilledButton.styleFrom(
                                            backgroundColor:
                                                AppColors.dangerRose,
                                            foregroundColor: Colors.white,
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 14,
                                              vertical: 6,
                                            ),
                                            visualDensity:
                                                VisualDensity.compact,
                                          ),
                                          child: Text(
                                            'Sell',
                                            style: GoogleFonts.inter(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ],
                              ),
                            );
                          },
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
