import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/constants/app_colors.dart';
import '../providers/app_settings_provider.dart';
import '../providers/auth_pin_provider.dart';
import '../providers/inventory_provider.dart';
import '../widgets/modals/add_edit_item_modal.dart';
import '../widgets/modals/global_search_modal.dart';
import '../widgets/modals/sell_multiple_modal.dart';
import 'dashboard_screen.dart';
import 'inventory_screen.dart';
import 'reports_screen.dart';
import 'settings_screen.dart';

class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key});

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell>
    with TickerProviderStateMixin {
  late final AnimationController _pulseCtrl;
  late final AnimationController _shimmerCtrl;
  bool _sidebarExpanded = false; // Click to expand names, click again for icon-only

  @override
  void initState() {
    super.initState();
    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat(reverse: true);
    _shimmerCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 5200),
    )..repeat();
  }

  @override
  void dispose() {
    _pulseCtrl.dispose();
    _shimmerCtrl.dispose();
    super.dispose();
  }

  void _openGlobalSearch() {
    GlobalSearchModal.show(context);
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(pinAuthProvider);
    final isViewOnly = auth.isViewOnly;
    final rawTab = ref.watch(activeTabProvider);
    final activeTab = isViewOnly && rawTab > 2 ? 0 : rawTab;
    final settings = ref.watch(appSettingsProvider);
    final palette = settings.palette;
    final screenW = MediaQuery.sizeOf(context).width;
    final isMobile = screenW < 700;
    final isDesktop = screenW >= 960;

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyK, control: true):
            _openGlobalSearch,
        const SingleActivator(LogicalKeyboardKey.keyK, meta: true):
            _openGlobalSearch,
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          backgroundColor: palette.pageBg,
          body: Column(
            children: [
              // Sticky Full-Width Animated Shimmer Gradient Header
              AnimatedBuilder(
                animation: _shimmerCtrl,
                builder: (context, child) {
                  final shift = (_shimmerCtrl.value * 2.6) - 0.8;
                  return Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment(shift - 1.0, -1),
                        end: Alignment(shift + 1.0, 1),
                        colors: [
                          palette.dark,
                          palette.accent,
                          palette.glow.withValues(alpha: 0.92),
                          palette.accent,
                          palette.dark,
                        ],
                        stops: const [0.0, 0.35, 0.5, 0.65, 1.0],
                      ),
                      border: Border(
                        bottom: BorderSide(
                          color: Colors.white.withValues(alpha: 0.25),
                          width: 1,
                        ),
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: palette.deep.withValues(alpha: 0.22),
                          blurRadius: 16,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: child,
                  );
                },
                child: SafeArea(
                  bottom: false,
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: isMobile ? 12 : 20,
                      vertical: 11,
                    ),
                    child: Row(
                      children: [
                        // Sidebar Toggle Button (Desktop / Tablet Web only; Mobile uses Bottom Nav)
                        if (!isMobile) ...[
                          IconButton(
                            tooltip: _sidebarExpanded
                                ? 'Collapse Sidebar (Icons Only)'
                                : 'Expand Sidebar (Show Names)',
                            onPressed: () => setState(
                                () => _sidebarExpanded = !_sidebarExpanded),
                            style: IconButton.styleFrom(
                              backgroundColor:
                                  Colors.white.withValues(alpha: 0.14),
                            ),
                            icon: Icon(
                              _sidebarExpanded
                                  ? LucideIcons.panelLeftClose
                                  : LucideIcons.panelLeftOpen,
                              color: Colors.white,
                              size: 19,
                            ),
                          ),
                          const SizedBox(width: 10),
                        ],

                        // Larger Circular Portrait-Framed App Icon (52x52)
                        Container(
                          width: 52,
                          height: 52,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.85),
                              width: 2.2,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.22),
                                blurRadius: 10,
                                offset: const Offset(0, 3),
                              ),
                            ],
                          ),
                          child: ClipOval(
                            child: Image.asset(
                              'assets/images/app-icon.png',
                              fit: BoxFit.cover,
                              alignment: Alignment.topCenter,
                              errorBuilder: (_, __, ___) => Container(
                                color: palette.dark,
                                alignment: Alignment.center,
                                child: const Icon(
                                  LucideIcons.warehouse,
                                  color: Colors.white,
                                  size: 22,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),

                        // Title + pulsing LIVE pill + subtitle
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      'Warehouse Tracker',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: GoogleFonts.plusJakartaSans(
                                        color: Colors.white,
                                        fontSize: isMobile ? 15.5 : 18,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: -0.3,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  FadeTransition(
                                    opacity: Tween(begin: 0.4, end: 1.0)
                                        .animate(_pulseCtrl),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 7,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: Colors.white
                                            .withValues(alpha: 0.18),
                                        borderRadius: BorderRadius.circular(20),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Container(
                                            width: 6,
                                            height: 6,
                                            decoration: const BoxDecoration(
                                              color: AppColors.goldSoft,
                                              shape: BoxShape.circle,
                                            ),
                                          ),
                                          const SizedBox(width: 4),
                                          Text(
                                            'LIVE',
                                            style: GoogleFonts.jetBrainsMono(
                                              color: Colors.white,
                                              fontSize: 9.5,
                                              fontWeight: FontWeight.w800,
                                              letterSpacing: 0.6,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              Text(
                                'Fast Mobile Inventory • ${settings.companyName}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: GoogleFonts.plusJakartaSans(
                                  color: Colors.white.withValues(alpha: 0.88),
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        ),

                        // Quick Action Buttons in Header (Admin Only)
                        if (isViewOnly) ...[
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.18),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.35),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(LucideIcons.eye,
                                    color: Colors.white, size: 14),
                                const SizedBox(width: 6),
                                Text(
                                  'VIEW-ONLY • ${auth.userName}',
                                  style: GoogleFonts.jetBrainsMono(
                                    color: Colors.white,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                        ] else if (isDesktop) ...[
                          _HeaderQuickButton(
                            icon: LucideIcons.plus,
                            label: 'Add Item',
                            onTap: () => AddEditItemModal.show(context),
                          ),
                          const SizedBox(width: 8),
                          _HeaderQuickButton(
                            icon: LucideIcons.truck,
                            label: 'Sell',
                            onTap: () => SellMultipleModal.show(context),
                          ),
                          const SizedBox(width: 8),
                        ],

                        // Global Search Pill Button (Ctrl+K / Cmd+K)
                        Material(
                          color: Colors.white.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(14),
                          child: InkWell(
                            onTap: _openGlobalSearch,
                            borderRadius: BorderRadius.circular(14),
                            child: Container(
                              padding: EdgeInsets.symmetric(
                                horizontal: isMobile ? 11 : 14,
                                vertical: 9,
                              ),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.2),
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    LucideIcons.search,
                                    color: Colors.white,
                                    size: 16,
                                  ),
                                  if (!isMobile) ...[
                                    const SizedBox(width: 8),
                                    Text(
                                      'Search model #, customer...',
                                      style: GoogleFonts.plusJakartaSans(
                                        color:
                                            Colors.white.withValues(alpha: 0.92),
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 6,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: Colors.black
                                            .withValues(alpha: 0.22),
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Text(
                                        '⌘K',
                                        style: GoogleFonts.jetBrainsMono(
                                          color: Colors.white,
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),

                        // Lock App (PIN) Icon
                        IconButton(
                          tooltip: 'Lock App (PIN)',
                          onPressed: () =>
                              ref.read(pinAuthProvider.notifier).lock(),
                          style: IconButton.styleFrom(
                            backgroundColor:
                                Colors.white.withValues(alpha: 0.14),
                          ),
                          icon: const Icon(
                            LucideIcons.lock,
                            color: Colors.white,
                            size: 18,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),

              // Main Area: Collapsible Left Sidebar (Desktop) + Full-Height Content
              Expanded(
                child: Row(
                  children: [
                    // Collapsible Left Sidebar on Web/Desktop (>= 700px)
                    if (!isMobile)
                      AnimatedContainer(
                      duration: const Duration(milliseconds: 220),
                      curve: Curves.easeOutCubic,
                      width: _sidebarExpanded ? 210 : 68,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [palette.dark, palette.deep],
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: palette.deep.withValues(alpha: 0.18),
                            blurRadius: 14,
                            offset: const Offset(2, 0),
                          ),
                        ],
                      ),
                      child: Column(
                        children: [
                          const SizedBox(height: 12),
                          _SidebarItem(
                            icon: LucideIcons.layoutDashboard,
                            label: 'Home',
                            expanded: _sidebarExpanded,
                            active: activeTab == 0,
                            onTap: () =>
                                ref.read(activeTabProvider.notifier).state = 0,
                          ),
                          _SidebarItem(
                            icon: LucideIcons.boxes,
                            label: 'Inventory',
                            expanded: _sidebarExpanded,
                            active: activeTab == 1,
                            onTap: () =>
                                ref.read(activeTabProvider.notifier).state = 1,
                          ),
                          _SidebarItem(
                            icon: LucideIcons.fileSpreadsheet,
                            label: 'Reports',
                            expanded: _sidebarExpanded,
                            active: activeTab == 2,
                            onTap: () =>
                                ref.read(activeTabProvider.notifier).state = 2,
                          ),
                          if (!isViewOnly)
                            _SidebarItem(
                              icon: LucideIcons.settings,
                              label: 'Settings',
                              expanded: _sidebarExpanded,
                              active: activeTab == 3,
                              onTap: () => ref
                                  .read(activeTabProvider.notifier)
                                  .state = 3,
                            ),
                          const Spacer(),
                          Divider(
                            color: Colors.white.withValues(alpha: 0.18),
                            indent: 12,
                            endIndent: 12,
                          ),
                          _SidebarItem(
                            icon: _sidebarExpanded
                                ? LucideIcons.chevronsLeft
                                : LucideIcons.chevronsRight,
                            label: _sidebarExpanded ? 'Collapse' : 'Expand',
                            expanded: _sidebarExpanded,
                            active: false,
                            onTap: () => setState(
                                () => _sidebarExpanded = !_sidebarExpanded),
                          ),
                          const SizedBox(height: 12),
                        ],
                      ),
                    ),

                    // Main Full-Page Tab Content
                    Expanded(
                      child: IndexedStack(
                        index: activeTab,
                        children: const [
                          DashboardScreen(),
                          InventoryScreen(),
                          ReportsScreen(),
                          SettingsScreen(),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          // Native Android / Mobile Bottom Navigation Bar (< 700px)
          bottomNavigationBar: isMobile
              ? Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    border: const Border(
                      top: BorderSide(color: AppColors.border, width: 1),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.08),
                        blurRadius: 16,
                        offset: const Offset(0, -4),
                      ),
                    ],
                  ),
                  child: SafeArea(
                    top: false,
                    child: SizedBox(
                      height: 66,
                      child: Row(
                        children: [
                          _MobileBottomTab(
                            icon: LucideIcons.layoutDashboard,
                            label: 'Home',
                            active: activeTab == 0,
                            accent: palette.accent,
                            soft: palette.soft,
                            onTap: () =>
                                ref.read(activeTabProvider.notifier).state = 0,
                          ),
                          _MobileBottomTab(
                            icon: LucideIcons.boxes,
                            label: 'Inventory',
                            active: activeTab == 1,
                            accent: palette.accent,
                            soft: palette.soft,
                            onTap: () =>
                                ref.read(activeTabProvider.notifier).state = 1,
                          ),
                          _MobileBottomTab(
                            icon: LucideIcons.fileSpreadsheet,
                            label: 'Reports',
                            active: activeTab == 2,
                            accent: palette.accent,
                            soft: palette.soft,
                            onTap: () =>
                                ref.read(activeTabProvider.notifier).state = 2,
                          ),
                          if (!isViewOnly)
                            _MobileBottomTab(
                              icon: LucideIcons.settings,
                              label: 'Settings',
                              active: activeTab == 3,
                              accent: palette.accent,
                              soft: palette.soft,
                              onTap: () => ref
                                  .read(activeTabProvider.notifier)
                                  .state = 3,
                            ),
                        ],
                      ),
                    ),
                  ),
                )
              : null,
        ),
      ),
    );
  }
}

class _MobileBottomTab extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool active;
  final Color accent;
  final Color soft;
  final VoidCallback onTap;

  const _MobileBottomTab({
    required this.icon,
    required this.label,
    required this.active,
    required this.accent,
    required this.soft,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
              decoration: BoxDecoration(
                color: active ? soft : Colors.transparent,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Icon(
                icon,
                size: 21,
                color: active ? accent : AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              label,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 11,
                fontWeight: active ? FontWeight.w800 : FontWeight.w600,
                color: active ? accent : AppColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SidebarItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool expanded;
  final bool active;
  final VoidCallback onTap;

  const _SidebarItem({
    required this.icon,
    required this.label,
    required this.expanded,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final content = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      child: Material(
        color: active
            ? Colors.white.withValues(alpha: 0.22)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: Container(
            height: 48,
            padding: EdgeInsets.symmetric(horizontal: expanded ? 14 : 0),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: active
                  ? Border.all(color: Colors.white.withValues(alpha: 0.35))
                  : null,
            ),
            child: Row(
              mainAxisAlignment:
                  expanded ? MainAxisAlignment.start : MainAxisAlignment.center,
              children: [
                Icon(
                  icon,
                  color: active
                      ? Colors.white
                      : Colors.white.withValues(alpha: 0.78),
                  size: 21,
                ),
                if (expanded) ...[
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.plusJakartaSans(
                        color: Colors.white,
                        fontSize: 13.5,
                        fontWeight: active ? FontWeight.w800 : FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );

    return expanded ? content : Tooltip(message: label, child: content);
  }
}

class _HeaderQuickButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _HeaderQuickButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white.withValues(alpha: 0.16),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: Colors.white, size: 15),
              const SizedBox(width: 6),
              Text(
                label,
                style: GoogleFonts.plusJakartaSans(
                  color: Colors.white,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
