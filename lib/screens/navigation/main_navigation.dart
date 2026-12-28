import 'package:flutter/material.dart';
import '../../config/app_theme.dart';
import '../../config/responsive_utils.dart';
import '../../services/app_settings.dart';
import '../../services/api_service.dart';
import '../../services/data_sync_notifier.dart';
import '../../widgets/spend_hike_logo.dart';
import '../../widgets/notifications_sheet.dart';
import '../dashboard/dashboard_screen.dart';
import '../transaction/new_transaction_screen.dart';
import '../profile/profile_screen.dart';
import '../groups/groups_screen.dart';
import '../labour/labour_main_screen.dart';
import '../reports/reports_screen.dart';
import '../../widgets/language_switcher.dart';
import '../../widgets/theme_switcher.dart';

class MainNavigation extends StatefulWidget {
  const MainNavigation({super.key});

  @override
  State<MainNavigation> createState() => _MainNavigationState();
}

class _MainNavigationState extends State<MainNavigation> {
  int _selectedIndex = 0;
  bool _sidebarExpanded = true;
  final TextEditingController _searchController = TextEditingController();
  Future<int>? _pendingCountFuture;

  // Lazy-loaded tab tracking so inactive tabs don't build until first visited,
  // and once visited stay mounted in IndexedStack for 0ms instant switching.
  List<bool>? _visitedTabs;
  List<bool> get _safeVisitedTabs =>
      _visitedTabs ??= [true, false, false, false, false];

  Future<int> get _safePendingCountFuture =>
      _pendingCountFuture ??= ApiService.getPendingInvitationCount();

  @override
  void initState() {
    super.initState();
    _pendingCountFuture = ApiService.getPendingInvitationCount();
    DataSyncNotifier.instance.addListener(_onDataSyncChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (ApiService.currentUser?.role == 'Labour') {
        Navigator.pushNamedAndRemoveUntil(context, '/labour-panel', (route) => false);
      }
    });
  }

  void _onDataSyncChanged() {
    if (mounted) {
      setState(() {
        _pendingCountFuture = ApiService.getPendingInvitationCount();
      });
    }
  }

  void _selectTab(int index) {
    if (_selectedIndex == index) return;
    setState(() {
      _selectedIndex = index;
      final tabs = _safeVisitedTabs;
      if (index >= 0 && index < tabs.length) {
        tabs[index] = true;
      }
    });
  }

  static const _navItems = [
    _NavItem(Icons.dashboard_outlined, Icons.dashboard, 'Dashboard'),
    _NavItem(Icons.engineering_outlined, Icons.engineering, 'Labour'),
    _NavItem(Icons.grid_view_outlined, Icons.grid_view, 'Groups'),
    _NavItem(Icons.analytics_outlined, Icons.analytics, 'Reports'),
    _NavItem(Icons.person_outline, Icons.person, 'Profile'),
  ];

  @override
  void dispose() {
    DataSyncNotifier.instance.removeListener(_onDataSyncChanged);
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final width = ResponsiveUtils.widthOf(context);
    final isDesktop = width >= 900;
    final isTablet = width >= 600 && width < 900;

    return ListenableBuilder(
      listenable: AppSettings.instance,
      builder: (context, child) {
        final colors = AppTheme.of(context);
        return Scaffold(
          backgroundColor: colors.background,
          appBar: isDesktop ? null : _buildAppBar(width),
          body: isDesktop
              ? _buildDesktopLayout()
              : isTablet
                  ? _buildTabletLayout()
                  : _buildBody(),
          floatingActionButton: isDesktop
              ? null
              : (_selectedIndex == 0 || _selectedIndex == 1)
                  ? FloatingActionButton(
                      onPressed: _openNewTransaction,
                      backgroundColor: colors.primary,
                      foregroundColor: Colors.white,
                      elevation: 3,
                      child: const Icon(Icons.add, size: 28),
                    )
                  : null,
          bottomNavigationBar: (isDesktop || isTablet) ? null : _buildBottomNavigationBar(),
        );
      },
    );
  }

  // ─── Tablet Layout (600px - 899px) ───────────────────────────────────────────

  Widget _buildTabletLayout() {
    final colors = AppTheme.of(context);
    return Row(
      children: [
        NavigationRail(
          selectedIndex: _selectedIndex,
          onDestinationSelected: _selectTab,
          labelType: NavigationRailLabelType.all,
          backgroundColor: colors.surface,
          indicatorColor: colors.primary.withValues(alpha: 0.14),
          selectedIconTheme: IconThemeData(color: colors.primary),
          unselectedIconTheme: IconThemeData(color: colors.textSecondary),
          selectedLabelTextStyle: TextStyle(
            color: colors.primary,
            fontWeight: FontWeight.w600,
            fontSize: 11,
          ),
          unselectedLabelTextStyle: TextStyle(
            color: colors.textSecondary,
            fontSize: 11,
          ),
          destinations: _navItems
              .map(
                (item) => NavigationRailDestination(
                  icon: Icon(item.icon),
                  selectedIcon: Icon(item.activeIcon),
                  label: Text(AppSettings.instance.tr(item.label)),
                ),
              )
              .toList(),
        ),
        VerticalDivider(width: 1, color: colors.border),
        Expanded(child: _buildBody()),
      ],
    );
  }

  // ─── Desktop Layout (>= 900px) ───────────────────────────────────────────────

  Widget _buildDesktopLayout() {
    final colors = AppTheme.of(context);
    return Row(
      children: [
        _buildSidebar(),
        VerticalDivider(width: 1, color: colors.border),
        Expanded(
          child: Column(
            children: [
              _buildDesktopAppBar(),
              Expanded(child: _buildBody()),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildDesktopAppBar() {
    final colors = AppTheme.of(context);
    final userName = ApiService.currentUser?.name ?? 'User';
    final initial = userName.isNotEmpty ? userName[0].toUpperCase() : 'U';

    return Container(
      height: 64,
      padding: const EdgeInsets.symmetric(horizontal: 24),
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(bottom: BorderSide(color: colors.border)),
      ),
      child: Row(
        children: [
          Text(
            AppSettings.instance.tr(_navItems[_selectedIndex].label),
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: colors.textPrimary,
            ),
          ),
          const Spacer(),
          if (_selectedIndex == 0 || _selectedIndex == 1)
            ElevatedButton.icon(
              onPressed: _openNewTransaction,
              icon: const Icon(Icons.add, size: 18),
              label: Text(AppSettings.instance.tr('New Transaction')),
              style: ElevatedButton.styleFrom(
                backgroundColor: colors.primary,
                foregroundColor: Colors.white,
                elevation: 0,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
            ),
          const SizedBox(width: 12),
          const LanguageSwitcherButton(),
          const SizedBox(width: 6),
          const ThemeSwitcherButton(),
          const SizedBox(width: 4),
          _buildNotificationBellIcon(),
          const SizedBox(width: 8),
          InkWell(
            onTap: () => _selectTab(4),
            borderRadius: BorderRadius.circular(18),
            child: CircleAvatar(
              radius: 18,
              backgroundColor: colors.primary.withValues(alpha: 0.14),
              child: Text(
                initial,
                style: TextStyle(
                  color: colors.primary,
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSidebar() {
    final colors = AppTheme.of(context);
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOutCubic,
      width: _sidebarExpanded ? 248 : 72,
      decoration: BoxDecoration(
        color: colors.surface,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Logo area
          Container(
            height: 64,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Row(
              children: [
                SpendHikeIcon(
                  size: 32,
                  walletColor: colors.textPrimary,
                  arrowColor: colors.primary,
                ),
                if (_sidebarExpanded) ...[
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'SpendHike',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: colors.textPrimary,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
                IconButton(
                  visualDensity: VisualDensity.compact,
                  icon: Icon(
                    _sidebarExpanded ? Icons.chevron_left : Icons.chevron_right,
                    color: colors.textSecondary,
                    size: 20,
                  ),
                  onPressed: () => setState(() => _sidebarExpanded = !_sidebarExpanded),
                ),
              ],
            ),
          ),
          Divider(color: colors.border, height: 1),

          // Nav Items
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.symmetric(vertical: 12),
              itemCount: _navItems.length,
              itemBuilder: (context, index) {
                final item = _navItems[index];
                final isSelected = _selectedIndex == index;
                final localizedLabel = AppSettings.instance.tr(item.label);
                return Tooltip(
                  message: _sidebarExpanded ? '' : localizedLabel,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () => _selectTab(index),
                      child: Container(
                        padding: EdgeInsets.symmetric(
                          horizontal: _sidebarExpanded ? 14 : 12,
                          vertical: 11,
                        ),
                        decoration: BoxDecoration(
                          color: isSelected
                              ? colors.primary
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          mainAxisAlignment: _sidebarExpanded
                              ? MainAxisAlignment.start
                              : MainAxisAlignment.center,
                          children: [
                            Icon(
                              isSelected ? item.activeIcon : item.icon,
                              color: isSelected ? Colors.white : colors.textSecondary,
                              size: 21,
                            ),
                            if (_sidebarExpanded) ...[
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  localizedLabel,
                                  style: TextStyle(
                                    color: isSelected ? Colors.white : colors.textPrimary,
                                    fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                                    fontSize: 14,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),

          // Export Buttons
          Divider(color: colors.border, height: 1),
          if (_sidebarExpanded)
            Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    AppSettings.instance.tr('EXPORT REPORT'),
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: colors.textMuted,
                      letterSpacing: 1.1,
                    ),
                  ),
                  const SizedBox(height: 8),
                  _buildSidebarExportButton(
                    icon: Icons.picture_as_pdf_outlined,
                    label: AppSettings.instance.tr('Export as PDF'),
                    color: const Color(0xFFEF4444),
                    onPressed: () => _showExportSnackBar('PDF'),
                  ),
                  const SizedBox(height: 6),
                  _buildSidebarExportButton(
                    icon: Icons.table_view_outlined,
                    label: AppSettings.instance.tr('Export as Excel'),
                    color: const Color(0xFF10B981),
                    onPressed: () => _showExportSnackBar('Excel'),
                  ),
                ],
              ),
            )
          else
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Column(
                children: [
                  IconButton(
                    icon: const Icon(Icons.picture_as_pdf_outlined, color: Color(0xFFEF4444), size: 20),
                    tooltip: AppSettings.instance.tr('Export as PDF'),
                    onPressed: () => _showExportSnackBar('PDF'),
                  ),
                  IconButton(
                    icon: const Icon(Icons.table_view_outlined, color: Color(0xFF10B981), size: 20),
                    tooltip: AppSettings.instance.tr('Export as Excel'),
                    onPressed: () => _showExportSnackBar('Excel'),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildSidebarExportButton({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onPressed,
  }) {
    return OutlinedButton.icon(
      onPressed: onPressed,
      icon: Icon(icon, color: color, size: 16),
      label: Text(
        label,
        style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w600),
        overflow: TextOverflow.ellipsis,
      ),
      style: OutlinedButton.styleFrom(
        side: BorderSide(color: color.withValues(alpha: 0.35)),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
        alignment: Alignment.centerLeft,
      ),
    );
  }

  // ─── Mobile & Tablet AppBar ──────────────────────────────────────────────────

  PreferredSizeWidget _buildAppBar(double screenWidth) {
    final colors = AppTheme.of(context);
    final isCompact = screenWidth < 380;

    return AppBar(
      backgroundColor: colors.surface,
      elevation: 0,
      scrolledUnderElevation: 0,
      titleSpacing: isCompact ? 12 : 16,
      bottom: PreferredSize(
        preferredSize: const Size.fromHeight(1.0),
        child: Container(color: colors.border, height: 1.0),
      ),
      title: SpendHikeLogo(
        iconSize: isCompact ? 26 : 30,
        fontSize: isCompact ? 17 : 19,
      ),
      actions: [
        LanguageSwitcherButton(isCompact: isCompact),
        const ThemeSwitcherButton(),
        _buildNotificationBellIcon(),
        SizedBox(width: isCompact ? 2 : 6),
      ],
    );
  }

  Widget _buildNotificationBellIcon() {
    final colors = AppTheme.of(context);
    return FutureBuilder<int>(
      future: _safePendingCountFuture,
      builder: (context, snapshot) {
        final count = snapshot.data ?? 0;
        return Stack(
          alignment: Alignment.center,
          children: [
            IconButton(
              visualDensity: VisualDensity.compact,
              icon: Icon(Icons.notifications_outlined, color: colors.textPrimary, size: 22),
              onPressed: _openNotificationsSheet,
            ),
            if (count > 0)
              Positioned(
                right: 6,
                top: 6,
                child: IgnorePointer(
                  child: Container(
                    padding: const EdgeInsets.all(3.5),
                    decoration: const BoxDecoration(
                      color: Color(0xFFEF4444),
                      shape: BoxShape.circle,
                    ),
                    constraints: const BoxConstraints(
                      minWidth: 15,
                      minHeight: 15,
                    ),
                    child: Text(
                      '$count',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 9,
                        fontWeight: FontWeight.bold,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _buildBody() {
    final tabs = _safeVisitedTabs;
    return IndexedStack(
      index: _selectedIndex,
      children: [
        tabs[0] ? const DashboardScreen() : const SizedBox.shrink(),
        tabs[1] ? const LabourMainScreen() : const SizedBox.shrink(),
        tabs[2] ? const GroupsScreen() : const SizedBox.shrink(),
        tabs[3] ? const ReportsScreen() : const SizedBox.shrink(),
        tabs[4] ? const ProfileScreen() : const SizedBox.shrink(),
      ],
    );
  }

  Widget _buildBottomNavigationBar() {
    final colors = AppTheme.of(context);
    final isCompact = ResponsiveUtils.isCompact(context);

    return NavigationBar(
      height: isCompact ? 62 : 68,
      selectedIndex: _selectedIndex,
      onDestinationSelected: _selectTab,
      backgroundColor: colors.surface,
      indicatorColor: colors.primary.withValues(alpha: 0.14),
      elevation: 4,
      labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
      destinations: _navItems
          .map(
            (item) => NavigationDestination(
              icon: Icon(item.icon, size: 22, color: colors.textSecondary),
              selectedIcon: Icon(item.activeIcon, size: 22, color: colors.primary),
              label: AppSettings.instance.tr(item.label),
            ),
          )
          .toList(),
    );
  }

  // ─── Helpers ──────────────────────────────────────────────────────────────────

  void _openNotificationsSheet() async {
    final result = await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => const NotificationsSheet(),
    );
    if (result == true && mounted) {
      setState(() {
        _pendingCountFuture = ApiService.getPendingInvitationCount();
      });
    }
  }

  void _openNewTransaction() async {
    final result = await Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => const NewTransactionScreen()),
    );
    if (result == true && mounted) {
      DataSyncNotifier.instance.notifyDataChanged();
    }
  }

  void _showExportSnackBar(String format) {
    final colors = AppTheme.of(context);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Icon(
              format == 'PDF' ? Icons.picture_as_pdf : Icons.table_view,
              color: Colors.white,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                AppSettings.instance.isHindi
                    ? '$format के रूप में रिपोर्ट निर्यात कर रहे हैं...'
                    : 'Exporting report as $format...',
              ),
            ),
          ],
        ),
        backgroundColor: colors.isDark ? colors.surfaceSubtle : const Color(0xFF0F172A),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        duration: const Duration(seconds: 2),
      ),
    );
  }
}

class _NavItem {
  final IconData icon;
  final IconData activeIcon;
  final String label;
  const _NavItem(this.icon, this.activeIcon, this.label);
}
