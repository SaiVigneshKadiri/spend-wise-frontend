import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../core/constants/app_colors.dart';
import '../../core/network/app_providers.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/sw_ui.dart';
import '../admin/admin_account_screen.dart';

class AdminOverview extends ConsumerWidget {
  const AdminOverview({
    super.key,
    required this.onNavigate,
    required this.onUserSelected,
    required this.onOpenInsights,
  });

  final ValueChanged<int> onNavigate;
  final ValueChanged<Map<String, dynamic>> onUserSelected;
  final VoidCallback onOpenInsights;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dashboard = ref.watch(adminDashboardProvider);
    return dashboard.when(
      loading: () => ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: const [SwSkeletonList(count: 4)],
      ),
      error: (_, __) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: OutlinedButton.icon(
            onPressed: () => ref.invalidate(adminDashboardProvider),
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('Could not load overview · Retry'),
          ),
        ),
      ),
      data: (data) {
        final trend = parseMaps(data['spendingTrend']);
        final categories = parseMaps(data['categoryBreakdown']);
        final topSpenders = parseMaps(data['topSpenders']);
        final activity = parseMaps(data['recentActivity']);
        return RefreshIndicator(
          onRefresh: () => ref.refresh(adminDashboardProvider.future),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              SwFadeIn(
                child: _OverviewHero(
                  onNavigate: onNavigate,
                  onOpenInsights: onOpenInsights,
                ),
              ),
              const SizedBox(height: 16),
              SwFadeIn(
                index: 1,
                child: _MetricsRow(
                  activeAccounts: _integer(data['activeAccountsLast30Days']),
                  newAccounts: _integer(data['newAccountsThisMonth']),
                  budgetsAtRisk: _integer(data['budgetsAtRisk']),
                  budgetsOverLimit: _integer(data['budgetsOverLimit']),
                ),
              ),
              const SizedBox(height: 16),
              SwFadeIn(
                index: 2,
                child: _BudgetHealthCard(
                  tracked: _integer(data['monthlyBudgetsTracked']),
                  utilization: parseNumber(data['averageBudgetUtilization']),
                ),
              ),
              const SizedBox(height: 24),
              SwFadeIn(
                index: 3,
                child: _TwoUp(
                  left: _SpendingTrendCard(months: trend),
                  right: _CategoryBreakdownCard(categories: categories),
                  leftFlex: 3,
                  rightFlex: 2,
                ),
              ),
              const SizedBox(height: 24),
              SwFadeIn(
                index: 4,
                child: _TwoUp(
                  left: _TopAccountsCard(
                    accounts: topSpenders,
                    onViewAll: () => onNavigate(1),
                  ),
                  right: _RecentActivityCard(expenses: activity),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Side-by-side on wide screens, stacked on phones.
class _TwoUp extends StatelessWidget {
  const _TwoUp({
    required this.left,
    required this.right,
    this.leftFlex = 1,
    this.rightFlex = 1,
  });
  final Widget left;
  final Widget right;
  final int leftFlex;
  final int rightFlex;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= 900) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(flex: leftFlex, child: left),
              const SizedBox(width: 16),
              Expanded(flex: rightFlex, child: right),
            ],
          );
        }
        return Column(
          children: [left, const SizedBox(height: 24), right],
        );
      },
    );
  }
}

class _OverviewHero extends StatelessWidget {
  const _OverviewHero({
    required this.onNavigate,
    required this.onOpenInsights,
  });
  final ValueChanged<int> onNavigate;
  final VoidCallback onOpenInsights;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: AppColors.primary,
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: AppColors.ink.withValues(alpha: 0.06),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: AppColors.surface.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(24),
            ),
            child: const Text(
              'ADMIN CONTROL CENTER',
              style: TextStyle(
                color: AppColors.surface,
                fontSize: 10,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.1,
              ),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            'Your platform, at a glance',
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  color: AppColors.surface,
                  fontWeight: FontWeight.w800,
                ),
          ),
          const SizedBox(height: 6),
          Text(
            'Monitor account activity, budget health and spending patterns.',
            style: TextStyle(color: AppColors.surface.withValues(alpha: 0.78)),
          ),
          const SizedBox(height: 18),
          Wrap(
            spacing: 9,
            runSpacing: 9,
            children: [
              _HeroAction(
                icon: Icons.person_add_alt_1_rounded,
                label: 'Manage users',
                onPressed: () => onNavigate(1),
              ),
              _HeroAction(
                icon: Icons.receipt_long_rounded,
                label: 'Review expenses',
                onPressed: () => onNavigate(2),
              ),
              _HeroAction(
                icon: Icons.insights_rounded,
                label: 'User insights',
                onPressed: onOpenInsights,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _HeroAction extends StatelessWidget {
  const _HeroAction({
    required this.icon,
    required this.label,
    required this.onPressed,
  });
  final IconData icon;
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      onPressed: onPressed,
      icon: Icon(icon, size: 17),
      label: Text(label),
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.surface,
        side: BorderSide(color: AppColors.surface.withValues(alpha: 0.35)),
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
      ),
    );
  }
}

class _MetricsRow extends StatelessWidget {
  const _MetricsRow({
    required this.activeAccounts,
    required this.newAccounts,
    required this.budgetsAtRisk,
    required this.budgetsOverLimit,
  });
  final int activeAccounts;
  final int newAccounts;
  final int budgetsAtRisk;
  final int budgetsOverLimit;

  static const _valueStyle = TextStyle(
    color: AppColors.ink,
    fontSize: 26,
    fontWeight: FontWeight.w800,
  );

  @override
  Widget build(BuildContext context) {
    final tiles = [
      SwStatTile(
        label: 'Active accounts',
        value: _CountUp(value: activeAccounts, style: _valueStyle),
        detail: 'With expenses in the last 30 days',
        icon: Icons.bolt_rounded,
        color: AppColors.success,
      ),
      SwStatTile(
        label: 'New this month',
        value: _CountUp(value: newAccounts, style: _valueStyle),
        detail: 'Recently joined accounts',
        icon: Icons.person_add_alt_1_rounded,
        color: AppColors.primary,
      ),
      SwStatTile(
        label: 'Budgets need attention',
        value: _CountUp(value: budgetsAtRisk, style: _valueStyle),
        detail: '$budgetsOverLimit already over limit',
        icon: Icons.warning_amber_rounded,
        color: budgetsAtRisk == 0 ? AppColors.success : AppColors.warning,
      ),
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= 640) {
          return IntrinsicHeight(
            child: Row(
              children: [
                for (var i = 0; i < tiles.length; i++) ...[
                  if (i > 0) const SizedBox(width: 12),
                  Expanded(child: tiles[i]),
                ],
              ],
            ),
          );
        }
        return Column(
          children: [
            for (var i = 0; i < tiles.length; i++) ...[
              if (i > 0) const SizedBox(height: 12),
              tiles[i],
            ],
          ],
        );
      },
    );
  }
}

/// Counts from zero to [value] once when it first appears or changes.
class _CountUp extends StatelessWidget {
  const _CountUp({required this.value, this.style});
  final int value;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: value.toDouble()),
        duration: const Duration(milliseconds: 500),
        curve: Curves.easeOutCubic,
        builder: (context, animated, _) =>
            Text('${animated.round()}', style: style),
      );
}

class _BudgetHealthCard extends StatelessWidget {
  const _BudgetHealthCard({required this.tracked, required this.utilization});
  final int tracked;
  final double utilization;

  @override
  Widget build(BuildContext context) {
    final ratio = utilization / 100;
    return SwCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.donut_large_rounded, color: AppColors.primary),
              const SizedBox(width: 10),
              const Expanded(
                child: Text('Monthly budget health',
                    style: TextStyle(
                        color: AppColors.ink,
                        fontSize: 16,
                        fontWeight: FontWeight.w800)),
              ),
              Text('$tracked tracked',
                  style: const TextStyle(color: AppColors.textMuted)),
            ],
          ),
          const SizedBox(height: 15),
          _AnimatedBar(
            value: ratio.clamp(0.0, 1.0).toDouble(),
            color: _budgetColor(ratio),
            height: 10,
          ),
          const SizedBox(height: 8),
          Text(
            tracked == 0
                ? 'No budgets are set for this month yet.'
                : '${utilization.toStringAsFixed(0)}% average budget utilization across tracked budgets',
            style: const TextStyle(color: AppColors.textMuted, fontSize: 12),
          ),
        ],
      ),
    );
  }
}

class _SpendingTrendCard extends StatelessWidget {
  const _SpendingTrendCard({required this.months});
  final List<Map<String, dynamic>> months;

  @override
  Widget build(BuildContext context) {
    return SwCard(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SwSectionHeader(title: 'Spending trend'),
          const SizedBox(height: 2),
          const Text('Platform activity · last 6 months',
              style: TextStyle(color: AppColors.textMuted, fontSize: 12)),
          const SizedBox(height: 18),
          SizedBox(
            height: 220,
            child: months.isEmpty
                ? const Center(child: Text('Trend data will appear here.'))
                : LineChart(
                    _lineData(months),
                    duration: const Duration(milliseconds: 450),
                    curve: Curves.easeOutCubic,
                  ),
          ),
        ],
      ),
    );
  }

  LineChartData _lineData(List<Map<String, dynamic>> months) {
    final values = months.map((month) => parseNumber(month['amount'])).toList();
    final maximum = values.fold<double>(0, (a, b) => a > b ? a : b);
    final interval = maximum > 0 ? maximum / 4 : 1.0;
    const axisStyle = TextStyle(fontSize: 10, color: AppColors.textMuted);
    return LineChartData(
      minX: 0,
      maxX: (months.length - 1).toDouble().clamp(1, 100).toDouble(),
      minY: 0,
      maxY: maximum == 0 ? 1 : maximum * 1.2,
      gridData: FlGridData(
        show: true,
        drawVerticalLine: false,
        horizontalInterval: interval,
        getDrawingHorizontalLine: (_) =>
            const FlLine(color: AppColors.border, strokeWidth: 0.8),
      ),
      borderData: FlBorderData(show: false),
      titlesData: FlTitlesData(
        topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
        rightTitles:
            const AxisTitles(sideTitles: SideTitles(showTitles: false)),
        leftTitles: AxisTitles(
          sideTitles: SideTitles(
            showTitles: true,
            reservedSize: 46,
            interval: interval,
            getTitlesWidget: (value, _) =>
                Text(_compactMoney(value), style: axisStyle),
          ),
        ),
        bottomTitles: AxisTitles(
          sideTitles: SideTitles(
            showTitles: true,
            interval: 1,
            getTitlesWidget: (value, _) {
              final index = value.round();
              if (index < 0 || index >= months.length) {
                return const SizedBox.shrink();
              }
              final month = DateTime.tryParse('${months[index]['month']}-01');
              return Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  month == null ? '' : DateFormat('MMM').format(month),
                  style: axisStyle,
                ),
              );
            },
          ),
        ),
      ),
      lineTouchData: LineTouchData(
        touchTooltipData: LineTouchTooltipData(
          getTooltipColor: (_) => AppColors.ink,
          getTooltipItems: (spots) => spots
              .map((spot) => LineTooltipItem(
                    formatMoney(spot.y),
                    const TextStyle(
                        color: AppColors.surface, fontWeight: FontWeight.w700),
                  ))
              .toList(),
        ),
      ),
      lineBarsData: [
        LineChartBarData(
          spots: [
            for (var index = 0; index < values.length; index++)
              FlSpot(index.toDouble(), values[index]),
          ],
          isCurved: true,
          color: AppColors.chart[0],
          barWidth: 3,
          belowBarData: BarAreaData(
            show: true,
            color: AppColors.chart[0].withValues(alpha: 0.1),
          ),
          dotData: const FlDotData(show: true),
        ),
      ],
    );
  }
}

class _CategoryBreakdownCard extends StatelessWidget {
  const _CategoryBreakdownCard({required this.categories});
  final List<Map<String, dynamic>> categories;

  @override
  Widget build(BuildContext context) {
    // Sorted and totalled once per build.
    final rankedCategories = [...categories]..sort((left, right) =>
        parseNumber(right['amount']).compareTo(parseNumber(left['amount'])));
    final total = categories.fold<double>(
      0,
      (sum, category) => sum + parseNumber(category['amount']),
    );
    final visible = rankedCategories.take(6).toList();
    return SwCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SwSectionHeader(title: 'Top categories'),
          const SizedBox(height: 2),
          const Text('This month across accounts',
              style: TextStyle(color: AppColors.textMuted, fontSize: 12)),
          if (categories.isEmpty)
            const SizedBox(
              height: 170,
              child: Center(child: Text('No category activity yet.')),
            )
          else ...[
            Padding(
              padding: const EdgeInsets.only(top: 14, bottom: 4),
              child: Text('Total · ${formatMoney(total)}',
                  style: const TextStyle(
                      color: AppColors.textMuted, fontSize: 12)),
            ),
            for (var index = 0; index < visible.length; index++)
              _CategoryRow(
                name: '${visible[index]['category'] ?? 'Other'}',
                amount: parseNumber(visible[index]['amount']),
                total: total,
                color: AppColors.chart[index % AppColors.chart.length],
              ),
          ],
        ],
      ),
    );
  }
}

class _CategoryRow extends StatelessWidget {
  const _CategoryRow({
    required this.name,
    required this.amount,
    required this.total,
    required this.color,
  });
  final String name;
  final double amount;
  final double total;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final share = total == 0 ? 0.0 : amount / total;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 9,
                height: 9,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
              Text(
                formatMoney(amount),
                style: const TextStyle(
                    color: AppColors.ink, fontWeight: FontWeight.w700),
              ),
              const SizedBox(width: 7),
              SizedBox(
                width: 34,
                child: Text(
                  '${(share * 100).round()}%',
                  textAlign: TextAlign.end,
                  style: const TextStyle(
                      color: AppColors.textMuted, fontSize: 11),
                ),
              ),
            ],
          ),
          const SizedBox(height: 7),
          _AnimatedBar(value: share.clamp(0.0, 1.0).toDouble(), color: color),
        ],
      ),
    );
  }
}

class _TopAccountsCard extends StatelessWidget {
  const _TopAccountsCard({
    required this.accounts,
    required this.onViewAll,
  });
  final List<Map<String, dynamic>> accounts;
  final VoidCallback onViewAll;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SwSectionHeader(
          title: 'Top spending accounts',
          action: TextButton(onPressed: onViewAll, child: const Text('Users')),
        ),
        const SizedBox(height: 2),
        const Text('This month · tap to inspect',
            style: TextStyle(color: AppColors.textMuted, fontSize: 12)),
        const SizedBox(height: 12),
        if (accounts.isEmpty)
          const SwEmptyCard(
            message: 'No spending activity this month.',
            icon: Icons.leaderboard_rounded,
          )
        else
          for (var index = 0; index < accounts.length; index++)
            _ActivityRow(
              onTap: () =>
                  openAdminAccount(context, _accountMap(accounts[index])),
              leading: Container(
                width: 40,
                height: 40,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: _avatarColor(index).withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: Text(
                  _initial(accounts[index]['fullName']),
                  style: TextStyle(
                      color: _avatarColor(index),
                      fontWeight: FontWeight.w800),
                ),
              ),
              title: '${accounts[index]['fullName'] ?? 'Account'}',
              subtitle: '${accounts[index]['email'] ?? ''}',
              trailing: formatMoney(accounts[index]['amount']),
            ),
      ],
    );
  }
}

class _RecentActivityCard extends StatelessWidget {
  const _RecentActivityCard({required this.expenses});
  final List<Map<String, dynamic>> expenses;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SwSectionHeader(title: 'Recent activity'),
        const SizedBox(height: 2),
        const Text('Latest recorded expenses',
            style: TextStyle(color: AppColors.textMuted, fontSize: 12)),
        const SizedBox(height: 12),
        if (expenses.isEmpty)
          const SwEmptyCard(
            message: 'New activity will appear here.',
            icon: Icons.history_rounded,
          )
        else
          for (final expense in expenses)
            _ActivityRow(
              onTap: () => openAdminAccount(context, _accountMap(expense)),
              leading: Container(
                width: 40,
                height: 40,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppColors.primarySoft,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.receipt_long_rounded,
                    size: 18, color: AppColors.primary),
              ),
              title: '${expense['item'] ?? 'Expense'}',
              subtitle:
                  '${expense['userFullName'] ?? 'Account'} · ${_shortMonthDay(expense['expenseDateTime'])}',
              trailing: formatMoney(expense['amount']),
            ),
      ],
    );
  }
}

/// One tappable SwCard row: leading widget, two-line text and a trailing amount.
class _ActivityRow extends StatelessWidget {
  const _ActivityRow({
    required this.leading,
    required this.title,
    required this.subtitle,
    required this.trailing,
    required this.onTap,
  });
  final Widget leading;
  final String title;
  final String subtitle;
  final String trailing;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: SwCard(
        onTap: onTap,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            leading,
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          color: AppColors.ink, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 2),
                  Text(subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          color: AppColors.textMuted, fontSize: 12)),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Text(
              trailing,
              style: const TextStyle(
                  color: AppColors.ink, fontWeight: FontWeight.w800),
            ),
          ],
        ),
      ),
    );
  }
}

/// Progress bar that grows to [value] once; colour is chosen by the caller.
class _AnimatedBar extends StatelessWidget {
  const _AnimatedBar({
    required this.value,
    required this.color,
    this.height = 6,
  });
  final double value;
  final Color color;
  final double height;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween<double>(begin: 0, end: value),
        duration: const Duration(milliseconds: 600),
        curve: Curves.easeOutCubic,
        builder: (context, animated, _) => ClipRRect(
          borderRadius: BorderRadius.circular(height),
          child: LinearProgressIndicator(
            value: animated,
            minHeight: height,
            backgroundColor: AppColors.canvasAlt,
            color: color,
          ),
        ),
      );
}

Map<String, dynamic> _accountMap(Map<String, dynamic> data) => {
      'id': data['userId'],
      'fullName': data['userFullName'] ?? data['fullName'],
      'email': data['userEmail'] ?? data['email'],
    };

int _integer(dynamic value) =>
    value is num ? value.toInt() : int.tryParse('$value') ?? 0;

String _compactMoney(double value) {
  if (value >= 10000000) return '₹${(value / 10000000).toStringAsFixed(1)}Cr';
  if (value >= 100000) return '₹${(value / 100000).toStringAsFixed(1)}L';
  if (value >= 1000) return '₹${(value / 1000).toStringAsFixed(0)}k';
  return '₹${value.toStringAsFixed(0)}';
}

/// Short 'Jan 5' label for the overview. Unlike formatDate() in formatters.dart this format
/// has no year and returns '' (not an em dash) for missing dates; keep them distinct.
String _shortMonthDay(dynamic value) {
  final date = DateTime.tryParse('$value');
  return date == null ? '' : DateFormat('MMM d').format(date.toLocal());
}

String _initial(Object? name) {
  final text = '${name ?? ''}'.trim();
  return text.isEmpty ? 'U' : text.characters.first.toUpperCase();
}

Color _budgetColor(double ratio) {
  if (ratio >= 1) return AppColors.danger;
  if (ratio >= 0.8) return AppColors.warning;
  return AppColors.success;
}

Color _avatarColor(int index) => AppColors.chart[index % AppColors.chart.length];
