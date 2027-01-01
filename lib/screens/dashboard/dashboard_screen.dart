import 'package:flutter/material.dart';
import '../../config/responsive_utils.dart';
import '../../models/app_models.dart';
import '../../services/api_service.dart';
import '../../services/app_settings.dart';
import '../../services/data_sync_notifier.dart';
import '../../config/app_theme.dart';
import '../../widgets/financial_filter_bar.dart';
import '../reports/site_ledger_screen.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  late Future<DashboardModel> _dashboardFuture;
  String _selectedFilter = ResponsiveUtils.filterAll;

  @override
  void initState() {
    super.initState();
    DataSyncNotifier.instance.addListener(_refresh);
    FinancialFilters.revision.addListener(_refresh);
    _loadDashboard(forceRefresh: false);
  }

  @override
  void dispose() {
    DataSyncNotifier.instance.removeListener(_refresh);
    FinancialFilters.revision.removeListener(_refresh);
    super.dispose();
  }

  void _refresh() {
    _loadDashboard(forceRefresh: true);
  }

  void _loadDashboard({required bool forceRefresh}) {
    if (mounted) {
      setState(() {
        _dashboardFuture = ApiService.getDashboard(
          forceRefresh: forceRefresh,
          siteId: FinancialFilters.siteId,
          from: FinancialFilters.from,
          to: FinancialFilters.to,
        );
      });
    }
  }

  String _tr(String text) => AppSettings.instance.tr(text);

  Widget _buildDashboardErrorNotice(BuildContext context) {
    final colors = AppTheme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: colors.border),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                _tr('Could not refresh dashboard data. Showing saved data.'),
                style: TextStyle(color: colors.textSecondary, fontSize: 13),
              ),
            ),
            TextButton(onPressed: _refresh, child: Text(_tr('Retry'))),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isWide = ResponsiveUtils.isTabletOrWide(context);
    final isCompact = ResponsiveUtils.isCompact(context);
    final hPad = ResponsiveUtils.getHorizontalPadding(context);

    return ListenableBuilder(
      listenable: AppSettings.instance,
      builder: (context, child) {
        return FutureBuilder<DashboardModel>(
          future: _dashboardFuture,
          builder: (context, snapshot) {
            final data =
                snapshot.data ??
                (FinancialFilters.siteId == null &&
                        FinancialFilters.from == null &&
                        FinancialFilters.to == null
                    ? ApiService.cachedDashboard
                    : null);
            if (snapshot.connectionState == ConnectionState.waiting &&
                data == null) {
              return const Center(
                child: CircularProgressIndicator(color: Color(0xFF0453CD)),
              );
            }

            if (data == null) {
              return Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const FinancialFilterBar(),
                    Text(_tr('Dashboard data could not be loaded.')),
                    const SizedBox(height: 8),
                    TextButton.icon(
                      onPressed: _refresh,
                      icon: const Icon(Icons.refresh),
                      label: Text(_tr('Retry')),
                    ),
                  ],
                ),
              );
            }

            return RefreshIndicator(
              color: const Color(0xFF0453CD),
              onRefresh: () async {
                final future = ApiService.getDashboard(
                  forceRefresh: true,
                  siteId: FinancialFilters.siteId,
                  from: FinancialFilters.from,
                  to: FinancialFilters.to,
                );
                setState(() => _dashboardFuture = future);
                try {
                  await future;
                } catch (_) {
                  // The FutureBuilder displays the error while retaining cached data.
                }
              },
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.only(
                  left: hPad,
                  right: hPad,
                  top: isCompact ? 12 : 16,
                  bottom: isWide ? 32 : 120,
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: isWide ? 960 : 576),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Align(
                          alignment: Alignment.centerRight,
                          child: OutlinedButton.icon(
                            onPressed: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => SiteLedgerScreen(
                                  initialSiteId: FinancialFilters.siteId,
                                ),
                              ),
                            ),
                            icon: const Icon(Icons.menu_book_outlined),
                            label: const Text('Site Ledger'),
                          ),
                        ),
                        const SizedBox(height: 12),
                        if (snapshot.hasError)
                          _buildDashboardErrorNotice(context),
                        _buildHeroCard(context, data),
                        SizedBox(height: isCompact ? 20 : 28),
                        _buildQuickWidgets(context, data),
                        SizedBox(height: isCompact ? 20 : 28),
                        _buildActiveSites(context, data),
                        SizedBox(height: isCompact ? 20 : 28),
                        const FinancialFilterBar(),
                        const SizedBox(height: 12),
                        _buildRecentActivity(context, data),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  // ─── Hero Card ──────────────────────────────────────────────────────────────

  Widget _buildHeroCard(BuildContext context, DashboardModel data) {
    final colors = AppTheme.of(context);
    final isCompact = ResponsiveUtils.isCompact(context);

    return Container(
      padding: EdgeInsets.all(isCompact ? 18 : 24),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: colors.isDark
              ? const [Color(0xFF041627), Color(0xFF062C52)]
              : const [Color(0xFF0453CD), Color(0xFF1D4ED8)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(isCompact ? 18 : 24),
        boxShadow: [
          BoxShadow(
            color: const Color(
              0xFF0453CD,
            ).withValues(alpha: colors.isDark ? 0.15 : 0.2),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _tr('TOTAL BALANCE'),
                      style: TextStyle(
                        fontSize: isCompact ? 11 : 12,
                        fontWeight: FontWeight.w600,
                        color: Colors.white.withValues(alpha: 0.8),
                        letterSpacing: 2.0,
                      ),
                    ),
                    const SizedBox(height: 4),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        data.totalBalance,
                        style: TextStyle(
                          fontSize: isCompact ? 32 : 40,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                          letterSpacing: -1.0,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.account_balance_wallet_outlined,
                  color: Colors.white,
                ),
              ),
            ],
          ),
          SizedBox(height: isCompact ? 20 : 28),
          Container(
            decoration: BoxDecoration(
              border: Border(
                top: BorderSide(color: Colors.white.withValues(alpha: 0.15)),
              ),
            ),
            padding: EdgeInsets.only(top: isCompact ? 16 : 20),
            child: Row(
              children: [
                Expanded(
                  child: _buildHeroStat(
                    _tr('Income'),
                    data.income,
                    Icons.south_west,
                    const Color(0xFF86EFAC),
                  ),
                ),
                Container(
                  width: 1,
                  height: 36,
                  color: Colors.white.withValues(alpha: 0.15),
                ),
                Expanded(
                  child: _buildHeroStat(
                    _tr('Debit'),
                    data.debit,
                    Icons.north_east,
                    const Color(0xFFFCA5A5),
                  ),
                ),
                Container(
                  width: 1,
                  height: 36,
                  color: Colors.white.withValues(alpha: 0.15),
                ),
                Expanded(
                  child: _buildHeroStat(
                    _tr('Credit'),
                    data.credit,
                    Icons.credit_card,
                    const Color(0xFFBFDBFE),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeroStat(
    String label,
    String value,
    IconData icon,
    Color color,
  ) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: Colors.white70, size: 12),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: Colors.white70,
                    letterSpacing: 0.8,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ─── Quick Widgets ───────────────────────────────────────────────────────────

  Widget _buildQuickWidgets(BuildContext context, DashboardModel data) {
    final colors = AppTheme.of(context);
    final isCompact = ResponsiveUtils.isCompact(context);
    return Row(
      children: [
        Expanded(
          child: Container(
            padding: EdgeInsets.all(isCompact ? 12 : 16),
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: colors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Flexible(
                      child: Text(
                        _tr('Weekly Trend'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: colors.textSecondary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.green.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        data.weeklyTrend,
                        style: const TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF10B981),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                SizedBox(
                  height: 40,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: List.generate(data.weeklySeries.length, (index) {
                      final maxValue = data.weeklySeries.fold<double>(
                        0,
                        (max, value) => value.abs() > max ? value.abs() : max,
                      );
                      return _buildBar(
                        context,
                        maxValue == 0
                            ? 0
                            : data.weeklySeries[index].abs() / maxValue,
                        index == data.weeklySeries.length - 1,
                      );
                    }),
                  ),
                ),
              ],
            ),
          ),
        ),
        SizedBox(width: isCompact ? 10 : 16),
        Expanded(
          child: Container(
            padding: EdgeInsets.all(isCompact ? 12 : 16),
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: colors.border),
            ),
            child: Row(
              children: [
                Container(
                  width: isCompact ? 34 : 40,
                  height: isCompact ? 34 : 40,
                  decoration: BoxDecoration(
                    color: const Color(0xFFBA1A1A).withValues(alpha: 0.12),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.assignment_late_outlined,
                    size: isCompact ? 18 : 22,
                    color: const Color(0xFFEF4444),
                  ),
                ),
                SizedBox(width: isCompact ? 8 : 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _tr('Pending\nTasks'),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: colors.textSecondary,
                          height: 1.25,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${data.pendingTasks}',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          color: colors.textPrimary,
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
    );
  }

  Widget _buildBar(BuildContext context, double heightFraction, bool isActive) {
    final colors = AppTheme.of(context);
    return Expanded(
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 1.5),
        height: 40 * heightFraction,
        decoration: BoxDecoration(
          color: isActive
              ? colors.primary
              : (colors.isDark
                    ? colors.surfaceSubtle
                    : const Color(0xFF041627).withOpacity(0.1)),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(3)),
        ),
      ),
    );
  }

  // ─── Active Sites ──────────────────────────────────────────────────────────

  Widget _buildActiveSites(BuildContext context, DashboardModel data) {
    final colors = AppTheme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              _tr('Active Sites / Projects'),
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w600,
                color: colors.textPrimary,
              ),
            ),
            TextButton(
              onPressed: () => _showSiteLocationsMapDialog(context, data),
              child: Text(
                _tr('See Map'),
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: colors.primary,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: data.activeSites.map((site) {
              final status = site['status'] as String? ?? 'ON TRACK';
              final isOver = status.contains('OVER');
              final isStarting = status.contains('STARTING');
              final color = isOver
                  ? const Color(0xFFBA1A1A)
                  : isStarting
                  ? Colors.blue[700]!
                  : Colors.green[700]!;
              final bg = isOver
                  ? const Color(0xFFBA1A1A).withValues(alpha: 0.15)
                  : isStarting
                  ? Colors.blue.withValues(alpha: 0.15)
                  : Colors.green.withValues(alpha: 0.15);

              return Padding(
                padding: const EdgeInsets.only(right: 16),
                child: _buildSiteCard(
                  context,
                  site['name'] ?? '',
                  site['amount'] ?? '',
                  _tr(status),
                  (site['progress'] as num?)?.toDouble(),
                  color,
                  bg,
                ),
              );
            }).toList(),
          ),
        ),
      ],
    );
  }

  Widget _buildSiteCard(
    BuildContext context,
    String name,
    String amount,
    String status,
    double? progress,
    Color statusColor,
    Color statusBg,
  ) {
    final colors = AppTheme.of(context);
    final double safeProgress = (progress != null && progress.isFinite)
        ? progress.clamp(0.0, 1.0)
        : 0.0;
    final progressColor = statusColor;

    return Container(
      width: 220,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  name,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: colors.textPrimary,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 4),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                decoration: BoxDecoration(
                  color: statusBg,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  status,
                  style: TextStyle(
                    fontSize: 8,
                    fontWeight: FontWeight.bold,
                    color: statusColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            amount,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: colors.textPrimary,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          if (progress != null) const SizedBox(height: 12),
          if (progress != null)
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: safeProgress,
                backgroundColor: colors.border,
                valueColor: AlwaysStoppedAnimation<Color>(progressColor),
                minHeight: 6,
              ),
            ),
        ],
      ),
    );
  }

  // ─── Recent Activity ──────────────────────────────────────────────────────────

  Widget _buildRecentActivity(BuildContext context, DashboardModel data) {
    final colors = AppTheme.of(context);
    final filteredActivities = data.recentActivities.where((act) {
      final amt = act['amount'] as String? ?? '₹0';
      final type = act['type'] as String?;
      return ResponsiveUtils.matchesFilter(
        filter: _selectedFilter,
        amountText: amt,
        type: type,
      );
    }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              _tr('Recent Activity'),
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w600,
                color: colors.textPrimary,
              ),
            ),
            TextButton(
              onPressed: () => _showAllRecentActivitiesDialog(context, data),
              child: Text(
                _tr('View All'),
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: colors.primary,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        _buildFilterBar(),
        const SizedBox(height: 12),
        if (filteredActivities.isEmpty)
          Container(
            padding: const EdgeInsets.all(24),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: colors.border),
            ),
            child: Text(
              AppSettings.instance.isHindi
                  ? 'कोई लेन-देन नहीं मिला।'
                  : 'No ${_selectedFilter.toLowerCase()} transactions found.',
              style: TextStyle(color: colors.textSecondary, fontSize: 13),
            ),
          )
        else
          ...filteredActivities.map((act) {
            final amt = act['amount'] as String? ?? '₹0';
            final isPositive = amt.startsWith('+');
            final memberName = act['memberName'] ?? 'Author';
            final groupName = act['groupName'] ?? 'Project Group';
            final timing = act['timing'] ?? '';
            final title = act['title'] ?? 'Transaction';

            return Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: colors.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: colors.border),
              ),
              child: Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: isPositive
                          ? Colors.green.withValues(alpha: 0.15)
                          : Colors.red.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Icon(
                      isPositive ? Icons.payments : Icons.construction,
                      color: isPositive
                          ? const Color(0xFF10B981)
                          : const Color(0xFFEF4444),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: colors.textPrimary,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            Icon(Icons.person, size: 13, color: colors.primary),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                '$memberName • $groupName',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: colors.textSecondary,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                        if (timing.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Row(
                            children: [
                              Icon(
                                Icons.access_time,
                                size: 12,
                                color: colors.textMuted,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                timing,
                                style: TextStyle(
                                  fontSize: 11,
                                  color: colors.textMuted,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        amt,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                          color: isPositive
                              ? const Color(0xFF10B981)
                              : const Color(0xFFEF4444),
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 4),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: colors.isDark
                              ? colors.surfaceSubtle
                              : const Color(0xFFE5EEFF),
                          borderRadius: BorderRadius.circular(24),
                        ),
                        child: Text(
                          (act['statusLabel'] ?? 'Settled').toUpperCase(),
                          style: TextStyle(
                            fontSize: 9,
                            fontWeight: FontWeight.bold,
                            color: colors.primary,
                            letterSpacing: 0.8,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            );
          }),
      ],
    );
  }

  void _showSiteLocationsMapDialog(BuildContext context, DashboardModel data) {
    final colors = AppTheme.of(context);
    final dialogWidth = ResponsiveUtils.getDialogWidth(context, max: 550);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: colors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Icon(Icons.map_outlined, color: colors.primary, size: 26),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                _tr('Project Sites & Map Ledger'),
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: colors.textPrimary,
                ),
              ),
            ),
          ],
        ),
        content: SizedBox(
          width: dialogWidth,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  height: 200,
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: const Color(0xFF1E293B),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: colors.primary),
                  ),
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: RepaintBoundary(
                          child: Opacity(
                            opacity: 0.15,
                            child: CustomPaint(painter: _GridPatternPainter()),
                          ),
                        ),
                      ),
                      Center(
                        child: Text(
                          _tr('LIVE SATELLITE MAP VIEW'),
                          style: const TextStyle(
                            color: Colors.white24,
                            letterSpacing: 3,
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                          ),
                        ),
                      ),
                      Positioned(
                        top: 32,
                        left: 24,
                        child: _buildMapPin(
                          context,
                          'North Plaza',
                          '₹45,200',
                          Colors.green,
                        ),
                      ),
                      Positioned(
                        top: 95,
                        right: 24,
                        child: _buildMapPin(
                          context,
                          'West Bridge',
                          '₹12,800',
                          Colors.red,
                        ),
                      ),
                      Positioned(
                        bottom: 24,
                        left: 60,
                        child: _buildMapPin(
                          context,
                          'East Tower',
                          '₹8,500',
                          Colors.blue,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  _tr('ACTIVE SITE LOCATIONS:'),
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: colors.textSecondary,
                  ),
                ),
                const SizedBox(height: 8),
                ...data.activeSites.map((site) {
                  final status = site['status'] as String? ?? 'ON TRACK';
                  return ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(Icons.location_on, color: colors.primary),
                    title: Text(
                      site['name'] ?? '',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: colors.textPrimary,
                      ),
                    ),
                    subtitle: Text(
                      AppSettings.instance.isHindi
                          ? 'बजट स्थिति: ${_tr(status)}'
                          : 'Budget Status: $status',
                      style: TextStyle(
                        color: colors.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                    trailing: Text(
                      site['amount'] ?? '',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: colors.textPrimary,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  );
                }),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(
              _tr('Close Map'),
              style: TextStyle(color: colors.primary),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMapPin(
    BuildContext context,
    String title,
    String amount,
    Color color,
  ) {
    return GestureDetector(
      onTap: () {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              AppSettings.instance.isHindi
                  ? 'चयनित साइट: $title ($amount)'
                  : 'Selected Site: $title ($amount)',
            ),
            backgroundColor: const Color(0xFF0453CD),
            behavior: SnackBarBehavior.floating,
          ),
        );
      },
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(8),
              boxShadow: const [
                BoxShadow(color: Colors.black26, blurRadius: 4),
              ],
            ),
            child: Text(
              '$title • $amount',
              style: const TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.bold,
                color: Color(0xFF041627),
              ),
            ),
          ),
          Icon(Icons.location_on, color: color, size: 28),
        ],
      ),
    );
  }

  Widget _buildFilterBar() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          _buildFilterChip(_tr('All'), ResponsiveUtils.filterAll, Icons.tune),
          const SizedBox(width: 8),
          _buildFilterChip(
            _tr('Received (+)'),
            ResponsiveUtils.filterReceived,
            Icons.arrow_downward,
            color: const Color(0xFF10B981),
          ),
          const SizedBox(width: 8),
          _buildFilterChip(
            _tr('Spent (-)'),
            ResponsiveUtils.filterSpent,
            Icons.arrow_upward,
            color: const Color(0xFFEF4444),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterChip(
    String label,
    String value,
    IconData icon, {
    Color? color,
  }) {
    final colors = AppTheme.of(context);
    final isSelected = _selectedFilter == value;
    final activeColor = color ?? colors.primary;

    return FilterChip(
      selected: isSelected,
      showCheckmark: false,
      avatar: Icon(
        icon,
        size: 14,
        color: isSelected ? Colors.white : (color ?? colors.textMuted),
      ),
      label: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
          color: isSelected ? Colors.white : colors.textPrimary,
        ),
      ),
      selectedColor: activeColor,
      backgroundColor: colors.surfaceSubtle,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: isSelected ? activeColor : colors.border),
      ),
      onSelected: (_) {
        setState(() {
          _selectedFilter = value;
        });
      },
    );
  }

  void _showAllRecentActivitiesDialog(
    BuildContext context,
    DashboardModel data,
  ) {
    final colors = AppTheme.of(context);
    final dialogWidth = ResponsiveUtils.getDialogWidth(context, max: 550);
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) {
          final filtered = data.recentActivities.where((act) {
            final amt = act['amount'] as String? ?? '₹0';
            final type = act['type'] as String?;
            return ResponsiveUtils.matchesFilter(
              filter: _selectedFilter,
              amountText: amt,
              type: type,
            );
          }).toList();

          return AlertDialog(
            backgroundColor: colors.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.history_outlined,
                      color: colors.primary,
                      size: 26,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        _tr('Full Activity Log'),
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: colors.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      ChoiceChip(
                        label: Text(
                          _tr('All'),
                          style: const TextStyle(fontSize: 11),
                        ),
                        selected: _selectedFilter == ResponsiveUtils.filterAll,
                        onSelected: (sel) {
                          if (sel) {
                            setState(
                              () => _selectedFilter = ResponsiveUtils.filterAll,
                            );
                            setDialogState(() {});
                          }
                        },
                      ),
                      const SizedBox(width: 6),
                      ChoiceChip(
                        label: Text(
                          _tr('Received (+)'),
                          style: const TextStyle(
                            fontSize: 11,
                            color: Color(0xFF10B981),
                          ),
                        ),
                        selected:
                            _selectedFilter == ResponsiveUtils.filterReceived,
                        onSelected: (sel) {
                          if (sel) {
                            setState(
                              () => _selectedFilter =
                                  ResponsiveUtils.filterReceived,
                            );
                            setDialogState(() {});
                          }
                        },
                      ),
                      const SizedBox(width: 6),
                      ChoiceChip(
                        label: Text(
                          _tr('Spent (-)'),
                          style: const TextStyle(
                            fontSize: 11,
                            color: Color(0xFFEF4444),
                          ),
                        ),
                        selected:
                            _selectedFilter == ResponsiveUtils.filterSpent,
                        onSelected: (sel) {
                          if (sel) {
                            setState(
                              () =>
                                  _selectedFilter = ResponsiveUtils.filterSpent,
                            );
                            setDialogState(() {});
                          }
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
            content: SizedBox(
              width: dialogWidth,
              height: 400,
              child: filtered.isEmpty
                  ? Center(
                      child: Text(
                        _tr('No matching transactions found.'),
                        style: TextStyle(color: colors.textSecondary),
                      ),
                    )
                  : ListView.separated(
                      itemCount: filtered.length,
                      separatorBuilder: (_, __) =>
                          Divider(height: 1, color: colors.border),
                      itemBuilder: (context, i) {
                        final act = filtered[i];
                        final amt = act['amount'] as String? ?? '₹0';
                        final isPositive = amt.startsWith('+');
                        final memberName = act['memberName'] ?? 'Author';
                        final groupName = act['groupName'] ?? 'Project Group';
                        final timing = act['timing'] ?? '';
                        final title = act['title'] ?? 'Transaction';

                        return ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: CircleAvatar(
                            backgroundColor: isPositive
                                ? Colors.green.withValues(alpha: 0.12)
                                : Colors.red.withValues(alpha: 0.12),
                            child: Icon(
                              isPositive ? Icons.payments : Icons.construction,
                              color: isPositive
                                  ? Colors.green[600]
                                  : Colors.red[600],
                            ),
                          ),
                          title: Text(
                            title,
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                              color: colors.textPrimary,
                            ),
                          ),
                          subtitle: Text(
                            '$memberName • $groupName\n$timing',
                            style: TextStyle(
                              fontSize: 11,
                              color: colors.textSecondary,
                            ),
                          ),
                          trailing: Text(
                            amt,
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                              color: isPositive
                                  ? const Color(0xFF10B981)
                                  : const Color(0xFFBA1A1A),
                            ),
                          ),
                        );
                      },
                    ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text(
                  _tr('Close'),
                  style: TextStyle(color: colors.primary),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _GridPatternPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white
      ..strokeWidth = 1.0;

    for (double x = 0; x < size.width; x += 30) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (double y = 0; y < size.height; y += 30) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
