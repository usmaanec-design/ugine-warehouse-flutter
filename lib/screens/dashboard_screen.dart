import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/constants/app_colors.dart';
import '../core/utils/date_utils.dart';
import '../core/utils/text_direction_utils.dart';
import '../providers/app_settings_provider.dart';
import '../providers/auth_pin_provider.dart';
import '../providers/inventory_provider.dart';
import '../widgets/dashboard_charts.dart';
import '../widgets/modals/add_edit_item_modal.dart';
import '../widgets/modals/excel_import_modal.dart';
import '../widgets/modals/invoice_preview_modal.dart';
import '../widgets/modals/purchase_return_modal.dart';
import '../widgets/modals/sell_multiple_modal.dart';

class DashboardScreen extends ConsumerStatefulWidget {
  const DashboardScreen({super.key});

  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends ConsumerState<DashboardScreen> {
  bool _editLayoutMode = false;

  String _sectionLabel(String id) {
    switch (id) {
      case 'metrics':
        return 'Overall Inventory Metrics';
      case 'analytics':
        return 'Live Warehouse Analytics';
      case 'warehouses':
        return 'Warehouses Live Inventory';
      case 'quick_ops':
        return 'Quick Operations';
      case 'recent_activity':
        return 'Recent Invoice Activity';
      default:
        return id;
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(appSettingsProvider);
    final palette = settings.palette;
    final isViewOnly = ref.watch(pinAuthProvider).isViewOnly;
    final editMode = !isViewOnly && _editLayoutMode;

    final metrics = ref.watch(dashboardMetricsProvider);
    final allInvoices = ref.watch(sortedInvoicesProvider);
    final allSummaries = ref.watch(modelSummariesProvider);
    final invoicesCount = allInvoices.length;
    final modelsCount = allSummaries.length;
    final recentInvoices = allInvoices.take(5).toList();
    final visibleWhs = settings.visibleWarehouses;

    final screenW = MediaQuery.sizeOf(context).width;
    final isDesktop = screenW >= 900;
    final isTablet = screenW >= 600;

    Widget buildSection(String id) {
      switch (id) {
        case 'metrics':
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 9,
                    height: 9,
                    decoration: const BoxDecoration(
                      color: AppColors.blue600,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'Overall Inventory Metrics',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: palette.soft,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: palette.soft200),
                    ),
                    child: Text(
                      'Live',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: palette.dark,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              LayoutBuilder(
                builder: (context, constraints) {
                  final cards = [
                    _MetricCard(
                      icon: LucideIcons.package,
                      accentColor: palette.dark,
                      iconBg: AppColors.slate100,
                      iconColor: AppColors.textPrimary,
                      label: 'Total Items',
                      value: '${metrics.totalItems}',
                      valueColor: AppColors.textPrimary,
                    ),
                    _MetricCard(
                      icon: LucideIcons.warehouse,
                      accentColor: palette.accent,
                      iconBg: palette.soft,
                      iconColor: palette.accent,
                      label: 'In Warehouse',
                      value: '${metrics.inWarehouse}',
                      valueColor: palette.accent,
                    ),
                    _MetricCard(
                      icon: LucideIcons.truck,
                      accentColor: AppColors.infoBlue,
                      iconBg: AppColors.blueSoft,
                      iconColor: AppColors.infoBlue,
                      label: 'Sold Today',
                      value: '${metrics.soldToday}',
                      valueColor: AppColors.infoBlue,
                    ),
                  ];

                  if (constraints.maxWidth < 460) {
                    return Column(
                      children: [
                        cards[0],
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(child: cards[1]),
                            const SizedBox(width: 10),
                            Expanded(child: cards[2]),
                          ],
                        ),
                      ],
                    );
                  }
                  return Row(
                    children: [
                      Expanded(child: cards[0]),
                      const SizedBox(width: 14),
                      Expanded(child: cards[1]),
                      const SizedBox(width: 14),
                      Expanded(child: cards[2]),
                    ],
                  );
                },
              ),
            ],
          );

        case 'analytics':
          return DashboardChartsSection(editMode: editMode);

        case 'warehouses':
          return Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: AppColors.border),
              boxShadow: AppColors.softCardShadow,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: palette.soft,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(
                            LucideIcons.building2,
                            color: palette.dark,
                            size: 18,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Text(
                          '${visibleWhs.length} Warehouses Live Inventory',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w800,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ],
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: palette.soft,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: palette.soft200),
                      ),
                      child: Text(
                        'Click WH to view',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: palette.dark,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final cols = constraints.maxWidth >= 760
                        ? min(5, max(1, visibleWhs.length))
                        : (constraints.maxWidth >= 460 ? 3 : 2);
                    final maxWhUnits = max(
                      1,
                      metrics.warehouseTotals.values
                          .fold<int>(0, (a, b) => max(a, b)),
                    );
                    return GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: visibleWhs.length,
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: cols,
                        crossAxisSpacing: 12,
                        mainAxisSpacing: 12,
                        mainAxisExtent: 100,
                      ),
                      itemBuilder: (_, i) {
                        final wh = visibleWhs[i];
                        final units = metrics.warehouseTotals[wh] ?? 0;
                        final ratio = units > 0
                            ? (units / maxWhUnits).clamp(0.08, 1.0)
                            : 0.0;

                        return Material(
                          color: units > 0
                              ? palette.soft
                              : AppColors.pageBackground,
                          borderRadius: BorderRadius.circular(16),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(16),
                            onTap: () {
                              ref.read(inventorySubTabProvider.notifier).state =
                                  0;
                              ref
                                  .read(inventoryWarehouseFilterProvider
                                      .notifier)
                                  .state = wh;
                              ref.read(activeTabProvider.notifier).state = 1;
                            },
                            child: Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: units > 0
                                      ? palette.soft200
                                      : AppColors.border,
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text(
                                        'WH #$wh',
                                        style: GoogleFonts.jetBrainsMono(
                                          fontWeight: FontWeight.w800,
                                          fontSize: 13.5,
                                          color: palette.dark,
                                        ),
                                      ),
                                      Icon(
                                        LucideIcons.arrowUpRight,
                                        size: 15,
                                        color: units > 0
                                            ? palette.accent
                                            : AppColors.slate400,
                                      ),
                                    ],
                                  ),
                                  Text(
                                    '$units units',
                                    style: GoogleFonts.jetBrainsMono(
                                      fontWeight: FontWeight.w900,
                                      fontSize: 17,
                                      color: units > 0
                                          ? AppColors.textPrimary
                                          : AppColors.slate400,
                                    ),
                                  ),
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(4),
                                    child: LinearProgressIndicator(
                                      value: ratio,
                                      minHeight: 5,
                                      backgroundColor: AppColors.border,
                                      color: palette.accent,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    );
                  },
                ),
              ],
            ),
          );

        case 'quick_ops':
          if (isViewOnly) return const SizedBox.shrink();
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Quick Operations',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 12),
              LayoutBuilder(
                builder: (context, constraints) {
                  final cols = constraints.maxWidth >= 780 ? 4 : 2;
                  return GridView.count(
                    crossAxisCount: cols,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    crossAxisSpacing: 14,
                    mainAxisSpacing: 14,
                    childAspectRatio: constraints.maxWidth >= 780 ? 2.6 : 1.75,
                    children: [
                      _QuickOpCard(
                        title: 'Add Item',
                        subtitle: 'New or existing stock',
                        icon: LucideIcons.packagePlus,
                        color: const Color(0xFF059669),
                        onTap: () => AddEditItemModal.show(context),
                      ),
                      _QuickOpCard(
                        title: 'Excel Import',
                        subtitle: 'One-go .xlsx upload',
                        icon: LucideIcons.fileSpreadsheet,
                        color: const Color(0xFF2563EB),
                        onTap: () => ExcelImportModal.show(context),
                      ),
                      _QuickOpCard(
                        title: 'Sell Item',
                        subtitle: 'Dispatch & S- invoice',
                        icon: LucideIcons.truck,
                        color: const Color(0xFFE11D48),
                        onTap: () => SellMultipleModal.show(context),
                      ),
                      _QuickOpCard(
                        title: 'Purchase',
                        subtitle: 'Stock-in & P- invoice',
                        icon: LucideIcons.shoppingCart,
                        color: const Color(0xFFF59E0B),
                        onTap: () => PurchaseReturnModal.show(context),
                      ),
                    ],
                  );
                },
              ),
            ],
          );

        case 'recent_activity':
          if (recentInvoices.isEmpty) return const SizedBox.shrink();
          return Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: AppColors.border),
              boxShadow: AppColors.softCardShadow,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: palette.soft,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(
                            LucideIcons.activity,
                            color: palette.accent,
                            size: 18,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Text(
                          'Recent Invoice Activity',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w800,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ],
                    ),
                    TextButton(
                      onPressed: () =>
                          ref.read(activeTabProvider.notifier).state = 2,
                      child: const Text('View All Reports →'),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                for (var i = 0; i < recentInvoices.length; i++) ...[
                  if (i > 0)
                    const Divider(height: 14, color: AppColors.border),
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: recentInvoices[i].isPurchase
                              ? AppColors.blue600
                              : palette.accent,
                          borderRadius: BorderRadius.circular(7),
                        ),
                        child: Text(
                          recentInvoices[i].invoiceNumber,
                          style: GoogleFonts.jetBrainsMono(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                            fontSize: 11.5,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: AutoDirText(
                          recentInvoices[i].customerName.isEmpty
                              ? 'N/A'
                              : recentInvoices[i].customerName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.plusJakartaSans(
                            fontWeight: FontWeight.w700,
                            fontSize: 13.5,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ),
                      Text(
                        '${recentInvoices[i].saleDate}  •  ${recentInvoices[i].totalQuantity} PCS',
                        style: GoogleFonts.jetBrainsMono(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textSecondary,
                        ),
                      ),
                      const SizedBox(width: 10),
                      OutlinedButton(
                        onPressed: () => InvoicePreviewModal.show(
                          context,
                          recentInvoices[i],
                        ),
                        style: OutlinedButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                        ),
                        child: const Text('Preview'),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          );

        default:
          return const SizedBox.shrink();
      }
    }

    return SingleChildScrollView(
      padding: EdgeInsets.symmetric(
        horizontal: isDesktop ? 28 : (isTablet ? 20 : 16),
        vertical: 20,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Executive Hero Banner + Edit Layout Controls
          Container(
            padding: EdgeInsets.all(isDesktop ? 24 : 18),
            decoration: BoxDecoration(
              gradient: palette.headerGradient,
              borderRadius: BorderRadius.circular(22),
              boxShadow: [
                BoxShadow(
                  color: palette.accent.withValues(alpha: 0.25),
                  blurRadius: 24,
                  offset: const Offset(0, 10),
                ),
              ],
            ),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 16,
              runSpacing: 14,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            LucideIcons.sparkles,
                            color: AppColors.goldSoft,
                            size: 13,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            '${settings.companyName.toUpperCase()} • ${AppDateUtils.today()}',
                            style: GoogleFonts.jetBrainsMono(
                              color: Colors.white,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.6,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'Live Warehouse Command Center',
                      style: GoogleFonts.plusJakartaSans(
                        color: Colors.white,
                        fontSize: isDesktop ? 22 : 18.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.4,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Real-time multi-warehouse stock, instant A4 invoicing & Excel sync.',
                      style: GoogleFonts.plusJakartaSans(
                        color: Colors.white.withValues(alpha: 0.9),
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    _HeroPillStat(label: 'MODELS', value: '$modelsCount'),
                    _HeroPillStat(label: 'INVOICES', value: '$invoicesCount'),
                    if (!isViewOnly) ...[
                      FilledButton.icon(
                        onPressed: () =>
                            setState(() => _editLayoutMode = !_editLayoutMode),
                        style: FilledButton.styleFrom(
                          backgroundColor: Colors.white,
                          foregroundColor: palette.dark,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                        ),
                        icon: Icon(
                          editMode ? LucideIcons.check : LucideIcons.layoutGrid,
                          size: 16,
                        ),
                        label: Text(
                          editMode ? 'Done Editing' : 'Customize Layout',
                          style: GoogleFonts.plusJakartaSans(
                            fontWeight: FontWeight.w800,
                            fontSize: 12.5,
                          ),
                        ),
                      ),
                      if (editMode)
                        OutlinedButton.icon(
                          onPressed: () => ref
                              .read(appSettingsProvider.notifier)
                              .resetDashboardLayout(),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.white,
                            side: const BorderSide(color: Colors.white70),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 12,
                            ),
                          ),
                          icon: const Icon(LucideIcons.rotateCcw, size: 15),
                          label: const Text('Reset'),
                        ),
                    ],
                  ],
                ),
              ],
            ),
          ),

          // Dynamic Ordered & Mouse-Draggable Dashboard Sections
          for (final secId in settings.dashboardOrder) ...[
            Builder(
              builder: (_) {
                final child = buildSection(secId);
                if (child is SizedBox) return const SizedBox.shrink();

                if (!editMode) {
                  return Padding(
                    padding: const EdgeInsets.only(top: 22),
                    child: child,
                  );
                }

                return Padding(
                  padding: const EdgeInsets.only(top: 22),
                  child: DragTarget<String>(
                    onWillAcceptWithDetails: (d) =>
                        d.data != secId &&
                        kDefaultDashboardSections.contains(d.data),
                    onAcceptWithDetails: (d) {
                      ref
                          .read(appSettingsProvider.notifier)
                          .reorderDashboardSection(d.data, secId);
                    },
                    builder: (context, candidate, _) {
                      final isTarget = candidate.isNotEmpty;
                      return Draggable<String>(
                        data: secId,
                        feedback: Material(
                          color: Colors.transparent,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 18,
                              vertical: 12,
                            ),
                            decoration: BoxDecoration(
                              color: palette.accent,
                              borderRadius: BorderRadius.circular(14),
                              boxShadow: [
                                BoxShadow(
                                  color: palette.accent.withValues(alpha: 0.4),
                                  blurRadius: 18,
                                ),
                              ],
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(LucideIcons.gripVertical,
                                    color: Colors.white, size: 18),
                                const SizedBox(width: 8),
                                Text(
                                  'Move Section: ${_sectionLabel(secId)}',
                                  style: GoogleFonts.plusJakartaSans(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        childWhenDragging: Opacity(opacity: 0.3, child: child),
                        child: Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(24),
                            border: Border.all(
                              color: isTarget
                                  ? palette.accent
                                  : palette.soft200,
                              width: isTarget ? 2.5 : 1.5,
                            ),
                            color: isTarget
                                ? palette.soft.withValues(alpha: 0.5)
                                : Colors.transparent,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Padding(
                                padding: const EdgeInsets.only(
                                    left: 6, right: 6, bottom: 8),
                                child: Row(
                                  children: [
                                    Icon(LucideIcons.gripHorizontal,
                                        size: 16, color: palette.dark),
                                    const SizedBox(width: 6),
                                    Text(
                                      'DRAG SECTION: ${_sectionLabel(secId).toUpperCase()}',
                                      style: GoogleFonts.jetBrainsMono(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w800,
                                        color: palette.dark,
                                        letterSpacing: 0.6,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              child,
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                );
              },
            ),
          ],

          const SizedBox(height: 84),
        ],
      ),
    );
  }
}

class _HeroPillStat extends StatelessWidget {
  final String label;
  final String value;

  const _HeroPillStat({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
      ),
      child: Column(
        children: [
          Text(
            value,
            style: GoogleFonts.jetBrainsMono(
              color: Colors.white,
              fontSize: 19,
              fontWeight: FontWeight.w900,
            ),
          ),
          Text(
            label,
            style: GoogleFonts.jetBrainsMono(
              color: AppColors.goldSoft,
              fontSize: 10,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.7,
            ),
          ),
        ],
      ),
    );
  }
}

class _MetricCard extends StatelessWidget {
  final IconData icon;
  final Color accentColor;
  final Color iconBg;
  final Color iconColor;
  final String label;
  final String value;
  final Color valueColor;

  const _MetricCard({
    required this.icon,
    required this.accentColor,
    required this.iconBg,
    required this.iconColor,
    required this.label,
    required this.value,
    required this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.border),
        boxShadow: AppColors.softCardShadow,
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(height: 4, color: accentColor),
          Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(9),
                      decoration: BoxDecoration(
                        color: iconBg,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(icon, color: iconColor, size: 18),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        label,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Text(
                  value,
                  style: GoogleFonts.jetBrainsMono(
                    fontSize: 30,
                    fontWeight: FontWeight.w900,
                    color: valueColor,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Sleek, centered, high-contrast Quick Operation Button
class _QuickOpCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  const _QuickOpCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: color.withValues(alpha: 0.28),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Container(
                  padding: const EdgeInsets.all(11),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.22),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(icon, color: Colors.white, size: 24),
                ),
                const SizedBox(height: 10),
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: GoogleFonts.plusJakartaSans(
                    color: Colors.white,
                    fontSize: 19,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.2,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.plusJakartaSans(
                    color: Colors.white.withValues(alpha: 0.92),
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
