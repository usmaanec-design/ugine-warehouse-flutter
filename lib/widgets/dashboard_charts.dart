import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/constants/app_colors.dart';
import '../core/utils/date_utils.dart';
import '../core/utils/text_direction_utils.dart';
import '../providers/app_settings_provider.dart';
import '../providers/inventory_provider.dart';

const List<Color> _kSlicePalette = [
  Color(0xFFEA580C), // Pure Orange
  Color(0xFF2563EB), // Pure Blue
  Color(0xFF10B981), // Pure Emerald
  Color(0xFF7C3AED), // Pure Purple
  Color(0xFFE11D48), // Pure Rose
  Color(0xFFF59E0B), // Pure Gold
  Color(0xFF0D9488), // Pure Teal
];

/// Adjustable, mouse-draggable Analytics Grid (Pie, Top Models, Top Customer, Low-Stock by WH).
class DashboardChartsSection extends ConsumerWidget {
  final bool editMode;

  const DashboardChartsSection({super.key, this.editMode = false});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(appSettingsProvider);
    final palette = settings.palette;
    final order = settings.analyticsOrder;
    final spans = settings.analyticsSpan;

    const double kUniformChartHeight = 330.0;

    Widget buildCard(String id) {
      late final Widget inner;
      switch (id) {
        case 'warehouse_pie':
          inner = const _WarehousePieChartCard();
          break;
        case 'top_models':
          inner = const _MonthlyTopSoldModelsCard();
          break;
        case 'top_customer':
          inner = const _MonthlyTopCustomerCard();
          break;
        case 'low_stock_wh':
          inner = const _LowStockByWarehouseCard();
          break;
        default:
          return const SizedBox.shrink();
      }
      return SizedBox(height: kUniformChartHeight, child: inner);
    }

    String labelFor(String id) {
      switch (id) {
        case 'warehouse_pie':
          return 'Warehouse Share (Pie)';
        case 'top_models':
          return 'Monthly Top Sold Models';
        case 'top_customer':
          return 'Top Monthly Customer';
        case 'low_stock_wh':
          return 'Low-Stock by Warehouse';
        default:
          return id;
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Container(
              width: 9,
              height: 9,
              decoration: BoxDecoration(
                color: palette.accent,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 8),
            Text(
              'Live Warehouse Analytics',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(width: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
              decoration: BoxDecoration(
                color: palette.soft,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: palette.soft200),
              ),
              child: Text(
                editMode ? 'Drag boxes to reorder • Click ↔ to resize' : 'Real-Time KPIs',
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
            final maxW = constraints.maxWidth;
            final isDesktop = maxW >= 820;
            const gap = 14.0;
            final halfW = isDesktop ? (maxW - gap) / 2 : maxW;

            return Wrap(
              spacing: gap,
              runSpacing: gap,
              children: order.map((cardId) {
                final isFull = !isDesktop || (spans[cardId] ?? 1) == 2;
                final cardW = isFull ? maxW : halfW;
                final content = buildCard(cardId);

                if (!editMode) {
                  return SizedBox(width: cardW, child: content);
                }

                return SizedBox(
                  width: cardW,
                  child: DragTarget<String>(
                    onWillAcceptWithDetails: (d) =>
                        d.data != cardId &&
                        kDefaultAnalyticsCards.contains(d.data),
                    onAcceptWithDetails: (d) {
                      ref
                          .read(appSettingsProvider.notifier)
                          .reorderAnalyticsCard(d.data, cardId);
                    },
                    builder: (context, candidate, _) {
                      final isTarget = candidate.isNotEmpty;
                      return Draggable<String>(
                        data: cardId,
                        feedback: Material(
                          color: Colors.transparent,
                          child: Opacity(
                            opacity: 0.9,
                            child: Container(
                              width: min(cardW, 380),
                              padding: const EdgeInsets.all(16),
                              decoration: BoxDecoration(
                                color: palette.accent,
                                borderRadius: BorderRadius.circular(16),
                                boxShadow: [
                                  BoxShadow(
                                    color: palette.accent.withValues(alpha: 0.4),
                                    blurRadius: 20,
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
                                    labelFor(cardId),
                                    style: GoogleFonts.plusJakartaSans(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w800,
                                      fontSize: 14,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        childWhenDragging: Opacity(opacity: 0.35, child: content),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 160),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(22),
                            border: Border.all(
                              color: isTarget
                                  ? palette.accent
                                  : palette.soft200,
                              width: isTarget ? 2.5 : 1.5,
                            ),
                          ),
                          child: Column(
                            children: [
                              // Drag & Resize Handle Bar
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 7,
                                ),
                                decoration: BoxDecoration(
                                  color: palette.soft,
                                  borderRadius: const BorderRadius.only(
                                    topLeft: Radius.circular(20),
                                    topRight: Radius.circular(20),
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Icon(LucideIcons.gripVertical,
                                        size: 16, color: palette.dark),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Text(
                                        'Drag to Move • ${labelFor(cardId)}',
                                        style: GoogleFonts.plusJakartaSans(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w800,
                                          color: palette.dark,
                                        ),
                                      ),
                                    ),
                                    if (isDesktop)
                                      TextButton.icon(
                                        onPressed: () => ref
                                            .read(appSettingsProvider.notifier)
                                            .toggleAnalyticsCardSpan(cardId),
                                        style: TextButton.styleFrom(
                                          visualDensity: VisualDensity.compact,
                                          foregroundColor: palette.dark,
                                        ),
                                        icon: Icon(
                                          isFull
                                              ? LucideIcons.minimize2
                                              : LucideIcons.maximize2,
                                          size: 14,
                                        ),
                                        label: Text(
                                          isFull ? 'Half Width' : 'Full Width',
                                          style: GoogleFonts.plusJakartaSans(
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              content,
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                );
              }).toList(),
            );
          },
        ),
      ],
    );
  }
}

// =============================================================================
// 1. WAREHOUSE DISTRIBUTION DONUT / PIE CHART
// =============================================================================

class _WarehousePieChartCard extends ConsumerWidget {
  const _WarehousePieChartCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final metrics = ref.watch(dashboardMetricsProvider);
    final visibleWhs = ref.watch(appSettingsProvider).visibleWarehouses;
    final total = visibleWhs.fold<int>(
        0, (sum, wh) => sum + (metrics.warehouseTotals[wh] ?? 0));

    final slices = List.generate(visibleWhs.length, (i) {
      final wh = visibleWhs[i];
      final qty = metrics.warehouseTotals[wh] ?? 0;
      return (
        wh: wh,
        qty: qty,
        color: _kSlicePalette[i % _kSlicePalette.length],
      );
    });

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.border),
        boxShadow: AppColors.softCardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppColors.blueSoft,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  LucideIcons.chartPie,
                  color: AppColors.infoBlue,
                  size: 18,
                ),
              ),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Warehouse Share (Pie)',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  Text(
                    'Click any warehouse pill to filter stock',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 11,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 16),
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                SizedBox(
                  width: 168,
                  height: 168,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      CustomPaint(
                        size: const Size(168, 168),
                        painter: _DonutPiePainter(
                          slices: slices,
                          total: total,
                        ),
                      ),
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '$total',
                            style: GoogleFonts.jetBrainsMono(
                              fontSize: 22,
                              fontWeight: FontWeight.w900,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          Text(
                            'IN STOCK',
                            style: GoogleFonts.jetBrainsMono(
                              fontSize: 9.5,
                              fontWeight: FontWeight.w800,
                              color: AppColors.textSecondary,
                              letterSpacing: 0.8,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: SingleChildScrollView(
                    child: Column(
                      children: slices.map((s) {
                        final pct = total > 0 ? ((s.qty / total) * 100) : 0.0;
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 7),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(10),
                            onTap: () {
                              ref.read(inventorySubTabProvider.notifier).state =
                                  0;
                              ref
                                  .read(inventoryWarehouseFilterProvider
                                      .notifier)
                                  .state = s.wh;
                              ref.read(activeTabProvider.notifier).state = 1;
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 7,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.pageBackground,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: AppColors.border),
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    width: 10,
                                    height: 10,
                                    decoration: BoxDecoration(
                                      color: s.color,
                                      borderRadius: BorderRadius.circular(3),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    'WH #${s.wh}',
                                    style: GoogleFonts.jetBrainsMono(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w800,
                                      color: AppColors.textPrimary,
                                    ),
                                  ),
                                  const Spacer(),
                                  Text(
                                    '${s.qty}',
                                    style: GoogleFonts.jetBrainsMono(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w800,
                                      color: s.qty > 0
                                          ? AppColors.textPrimary
                                          : AppColors.slate400,
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  SizedBox(
                                    width: 38,
                                    child: Text(
                                      '${pct.toStringAsFixed(0)}%',
                                      textAlign: TextAlign.right,
                                      style: GoogleFonts.jetBrainsMono(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.textSecondary,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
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

class _DonutPiePainter extends CustomPainter {
  final List<({String wh, int qty, Color color})> slices;
  final int total;

  _DonutPiePainter({required this.slices, required this.total});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = min(size.width, size.height) / 2 - 14;
    const strokeWidth = 22.0;
    final rect = Rect.fromCircle(center: center, radius: radius);

    final trackPaint = Paint()
      ..color = AppColors.slate100
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;
    canvas.drawCircle(center, radius, trackPaint);

    if (total <= 0) {
      var start = -pi / 2;
      final segSweep = (2 * pi / max(1, slices.length)) - 0.08;
      for (final s in slices) {
        final p = Paint()
          ..color = s.color.withValues(alpha: 0.25)
          ..style = PaintingStyle.stroke
          ..strokeWidth = strokeWidth;
        canvas.drawArc(rect, start, segSweep, false, p);
        start += (2 * pi / max(1, slices.length));
      }
      return;
    }

    var startAngle = -pi / 2;
    const gap = 0.04;
    final activeSlices = slices.where((s) => s.qty > 0).toList();

    for (final s in activeSlices) {
      final rawSweep = (s.qty / total) * 2 * pi;
      final sweep =
          activeSlices.length > 1 ? max(0.03, rawSweep - gap) : rawSweep;
      final paint = Paint()
        ..color = s.color
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth;
      canvas.drawArc(rect, startAngle, sweep, false, paint);
      startAngle += rawSweep;
    }
  }

  @override
  bool shouldRepaint(covariant _DonutPiePainter oldDelegate) =>
      oldDelegate.total != total || oldDelegate.slices != slices;
}

// =============================================================================
// 2. MONTHLY TOP SOLD MODELS — SMOOTH MOUNTAIN AREA LINE CHART (REAL-TIME)
// =============================================================================

class _MonthlyTopSoldModelsCard extends ConsumerWidget {
  const _MonthlyTopSoldModelsCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = ref.watch(appSettingsProvider).palette;
    final items = ref.watch(itemsListProvider);
    final monthPrefix = AppDateUtils.today().substring(0, 7);

    final soldByModel = <String, int>{};
    for (final item in items) {
      if (item.isSold && (item.saleDate ?? '').startsWith(monthPrefix)) {
        final m = item.modelNumber.trim().toUpperCase();
        soldByModel[m] = (soldByModel[m] ?? 0) + item.quantity;
      }
    }

    final ranked = soldByModel.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final top = ranked.take(7).toList();
    final totalMonthSold =
        ranked.fold<int>(0, (sum, entry) => sum + entry.value);

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.border),
        boxShadow: AppColors.softCardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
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
                  LucideIcons.trendingUp,
                  color: palette.accent,
                  size: 18,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Monthly Top Sold Models',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    Text(
                      'Mountain Area Chart • $monthPrefix • $totalMonthSold PCS',
                      style: GoogleFonts.jetBrainsMono(
                        fontSize: 11,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Expanded(
            child: top.isEmpty
                ? Stack(
                    alignment: Alignment.center,
                    children: [
                      CustomPaint(
                        size: Size.infinite,
                        painter: _MountainAreaPainter(
                          points: const [
                            (label: '', value: 2.0),
                            (label: '', value: 5.0),
                            (label: '', value: 3.5),
                            (label: '', value: 7.5),
                            (label: '', value: 4.5),
                          ],
                          lineColor: palette.accent.withValues(alpha: 0.28),
                          isPlaceholder: true,
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.9),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: Text(
                          'No sales recorded in $monthPrefix yet.',
                          style: GoogleFonts.plusJakartaSans(
                            color: AppColors.textSecondary,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  )
                : Column(
                    children: [
                      Expanded(
                        child: CustomPaint(
                          size: Size.infinite,
                          painter: _MountainAreaPainter(
                            points: top
                                .map((e) => (
                                      label: e.key,
                                      value: e.value.toDouble(),
                                    ))
                                .toList(),
                            lineColor: palette.accent,
                            isPlaceholder: false,
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: top.map((e) {
                          return Expanded(
                            child: Column(
                              children: [
                                Text(
                                  e.key,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  textAlign: TextAlign.center,
                                  style: GoogleFonts.jetBrainsMono(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w800,
                                    color: palette.dark,
                                  ),
                                ),
                                Text(
                                  '${e.value} PCS',
                                  textAlign: TextAlign.center,
                                  style: GoogleFonts.jetBrainsMono(
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          );
                        }).toList(),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

class _MountainAreaPainter extends CustomPainter {
  final List<({String label, double value})> points;
  final Color lineColor;
  final bool isPlaceholder;

  _MountainAreaPainter({
    required this.points,
    required this.lineColor,
    required this.isPlaceholder,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (points.isEmpty) return;

    const topPad = 24.0;
    const bottomPad = 10.0;
    const sidePad = 20.0;
    final chartH = max(20.0, size.height - topPad - bottomPad);
    final chartW = max(20.0, size.width - sidePad * 2);

    // Subtle horizontal gridlines
    final gridPaint = Paint()
      ..color = AppColors.border
      ..strokeWidth = 1;
    for (var i = 0; i <= 3; i++) {
      final y = topPad + (chartH / 3) * i;
      canvas.drawLine(
        Offset(sidePad, y),
        Offset(size.width - sidePad, y),
        gridPaint,
      );
    }

    final maxVal = max(1.0, points.map((p) => p.value).reduce(max));
    final coords = <Offset>[];
    if (points.length == 1) {
      final y = topPad + chartH * 0.2;
      coords.add(Offset(sidePad, topPad + chartH));
      coords.add(Offset(size.width / 2, y));
      coords.add(Offset(size.width - sidePad, topPad + chartH));
    } else {
      for (var i = 0; i < points.length; i++) {
        final x = sidePad + (chartW * i / (points.length - 1));
        final ratio = (points[i].value / maxVal).clamp(0.05, 1.0);
        final y = topPad + chartH * (1 - ratio);
        coords.add(Offset(x, y));
      }
    }

    // Smooth mountain curve path
    final linePath = Path()..moveTo(coords.first.dx, coords.first.dy);
    for (var i = 0; i < coords.length - 1; i++) {
      final p0 = coords[i];
      final p1 = coords[i + 1];
      final midX = (p0.dx + p1.dx) / 2;
      linePath.cubicTo(midX, p0.dy, midX, p1.dy, p1.dx, p1.dy);
    }

    // Filled mountain area underneath
    final fillPath = Path.from(linePath)
      ..lineTo(coords.last.dx, topPad + chartH)
      ..lineTo(coords.first.dx, topPad + chartH)
      ..close();

    final fillPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          lineColor.withValues(alpha: isPlaceholder ? 0.20 : 0.42),
          lineColor.withValues(alpha: 0.03),
        ],
      ).createShader(Rect.fromLTWH(0, topPad, size.width, chartH));
    canvas.drawPath(fillPath, fillPaint);

    // Crisp mountain ridge stroke
    final strokePaint = Paint()
      ..color = lineColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.0
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(linePath, strokePaint);

    if (isPlaceholder) return;

    // Peak dots & exact PCS labels
    final dotCoords =
        points.length == 1 ? [coords[1]] : coords;
    for (var i = 0; i < dotCoords.length; i++) {
      final pt = dotCoords[i];
      canvas.drawCircle(pt, 6, Paint()..color = Colors.white);
      canvas.drawCircle(pt, 4.2, Paint()..color = lineColor);

      final tp = TextPainter(
        text: TextSpan(
          text: '${points[i].value.round()}',
          style: TextStyle(
            color: AppColors.textPrimary,
            fontSize: 10.5,
            fontWeight: FontWeight.w800,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(pt.dx - tp.width / 2, pt.dy - 19));
    }
  }

  @override
  bool shouldRepaint(covariant _MountainAreaPainter oldDelegate) =>
      oldDelegate.points != points || oldDelegate.lineColor != lineColor;
}

// =============================================================================
// 3. MONTHLY TOP CUSTOMER / BUYER REAL-TIME LEADERBOARD
// =============================================================================

class _MonthlyTopCustomerCard extends ConsumerWidget {
  const _MonthlyTopCustomerCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = ref.watch(appSettingsProvider).palette;
    final invoices = ref.watch(invoicesListProvider);
    final monthPrefix = AppDateUtils.today().substring(0, 7);

    final qtyByCustomer = <String, int>{};
    final invCountByCustomer = <String, int>{};

    for (final inv in invoices) {
      if (inv.isSold && inv.saleDate.startsWith(monthPrefix)) {
        final name = inv.customerName.trim().isEmpty
            ? 'Walk-in Customer'
            : inv.customerName.trim();
        qtyByCustomer[name] = (qtyByCustomer[name] ?? 0) + inv.totalQuantity;
        invCountByCustomer[name] = (invCountByCustomer[name] ?? 0) + 1;
      }
    }

    final ranked = qtyByCustomer.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final top = ranked.take(5).toList();

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.border),
        boxShadow: AppColors.softCardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppColors.amberSoft,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  LucideIcons.trophy,
                  color: AppColors.warningAmber,
                  size: 18,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Top Monthly Customer',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    Text(
                      'Live #1 Buyer • $monthPrefix',
                      style: GoogleFonts.jetBrainsMono(
                        fontSize: 11,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Expanded(
            child: top.isEmpty
                ? Center(
                    child: Text(
                      'No customer purchases in $monthPrefix yet.',
                      style: GoogleFonts.plusJakartaSans(
                        color: AppColors.textSecondary,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  )
                : SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            gradient: palette.headerGradient,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(9),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.2),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: const Icon(
                                  LucideIcons.crown,
                                  color: AppColors.goldSoft,
                                  size: 20,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '#1 TOP BUYER THIS MONTH',
                                      style: GoogleFonts.jetBrainsMono(
                                        color: AppColors.goldSoft,
                                        fontSize: 9.5,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: 0.7,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    AutoDirText(
                                      top.first.key,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: GoogleFonts.plusJakartaSans(
                                        color: Colors.white,
                                        fontSize: 15.5,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text(
                                    '${top.first.value} PCS',
                                    style: GoogleFonts.jetBrainsMono(
                                      color: Colors.white,
                                      fontSize: 15,
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                  Text(
                                    '${invCountByCustomer[top.first.key] ?? 1} inv',
                                    style: GoogleFonts.jetBrainsMono(
                                      color:
                                          Colors.white.withValues(alpha: 0.85),
                                      fontSize: 10.5,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                        for (var i = 1; i < top.length; i++)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Row(
                              children: [
                                Container(
                                  width: 24,
                                  height: 24,
                                  decoration: BoxDecoration(
                                    color: AppColors.slate100,
                                    borderRadius: BorderRadius.circular(7),
                                  ),
                                  alignment: Alignment.center,
                                  child: Text(
                                    '${i + 1}',
                                    style: GoogleFonts.jetBrainsMono(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w800,
                                      color: AppColors.textPrimary,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: AutoDirText(
                                    top[i].key,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: GoogleFonts.plusJakartaSans(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.textPrimary,
                                    ),
                                  ),
                                ),
                                Text(
                                  '${top[i].value} PCS',
                                  style: GoogleFonts.jetBrainsMono(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                    color: palette.dark,
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

// =============================================================================
// 4. LOW-STOCK MODELS BY WAREHOUSE CHART + KPI
// =============================================================================

class _LowStockByWarehouseCard extends ConsumerWidget {
  const _LowStockByWarehouseCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(appSettingsProvider);
    final visibleWhs = settings.visibleWarehouses;
    final threshold = settings.lowStockThreshold;
    final summaries = ref.watch(modelSummariesProvider);

    final lowByWh = <String, List<({String model, int qty})>>{
      for (final wh in visibleWhs) wh: [],
    };
    var totalLowAlerts = 0;

    for (final s in summaries) {
      for (final wh in visibleWhs) {
        final q = s.warehouseBreakdown[wh]?.inStockQuantity ?? 0;
        if (q > 0 && q <= threshold) {
          lowByWh[wh]!.add((model: s.modelNumber, qty: q));
          totalLowAlerts++;
        }
      }
    }

    final maxCount = max(
      1,
      lowByWh.values.fold<int>(0, (prev, list) => max(prev, list.length)),
    );

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.border),
        boxShadow: AppColors.softCardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppColors.roseSoft,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  LucideIcons.triangleAlert,
                  color: AppColors.dangerRose,
                  size: 18,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Low-Stock by Warehouse',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    Text(
                      'Models ≤ $threshold PCS • $totalLowAlerts alerts',
                      style: GoogleFonts.jetBrainsMono(
                        fontSize: 11,
                        color: AppColors.dangerRose,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Expanded(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final wh in visibleWhs) ...[
                    Builder(
                      builder: (_) {
                        final list = lowByWh[wh] ?? [];
                        final ratio = list.isEmpty
                            ? 0.0
                            : (list.length / maxCount).clamp(0.1, 1.0);
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    'WH #$wh',
                                    style: GoogleFonts.jetBrainsMono(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w800,
                                      color: AppColors.textPrimary,
                                    ),
                                  ),
                                  Text(
                                    '${list.length} low model(s)',
                                    style: GoogleFonts.jetBrainsMono(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: list.isEmpty
                                          ? AppColors.textSecondary
                                          : AppColors.dangerRose,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(5),
                                child: LinearProgressIndicator(
                                  value: ratio,
                                  minHeight: 6,
                                  backgroundColor: AppColors.slate100,
                                  color: AppColors.dangerRose,
                                ),
                              ),
                              if (list.isNotEmpty) ...[
                                const SizedBox(height: 5),
                                Wrap(
                                  spacing: 5,
                                  runSpacing: 4,
                                  children: list.take(6).map((e) {
                                    return Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 6,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: AppColors.roseSoft,
                                        borderRadius: BorderRadius.circular(5),
                                        border: Border.all(
                                            color: AppColors.roseBorder),
                                      ),
                                      child: Text(
                                        '${e.model} (${e.qty})',
                                        style: GoogleFonts.jetBrainsMono(
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w800,
                                          color: AppColors.dangerRose,
                                        ),
                                      ),
                                    );
                                  }).toList(),
                                ),
                              ],
                            ],
                          ),
                        );
                      },
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
