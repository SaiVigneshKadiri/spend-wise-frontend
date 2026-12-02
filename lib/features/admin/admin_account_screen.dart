import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/constants/app_colors.dart';
import '../../core/network/app_providers.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/sw_ui.dart';
import '../analytics/analytics_screen.dart';
import '../expenses/expense_screen.dart';

/// Opens one account's overview (spend, budgets, latest expenses) in a full-screen page.
Future<void> openAdminAccount(
    BuildContext context, Map<String, dynamic> user) async {
  await Navigator.of(context).push(MaterialPageRoute<void>(
    builder: (_) => AdminAccountScreen(user: user),
  ));
}

class AdminAccountScreen extends ConsumerWidget {
  const AdminAccountScreen({super.key, required this.user});

  final Map<String, dynamic> user;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final userId = '${user['id']}';
    final provider = adminAccountOverviewProvider(userId);
    final overview = ref.watch(provider);
    return Scaffold(
      backgroundColor: AppColors.canvas,
      appBar: AppBar(title: Text('${user['fullName'] ?? 'Account'}')),
      body: overview.when(
        loading: () => ListView(
          padding: const EdgeInsets.all(16),
          children: const [SwSkeletonList(count: 5)],
        ),
        error: (_, __) => SwLoadError(
          message: 'Could not load this account.',
          onRetry: () => ref.invalidate(provider),
        ),
        data: (data) {
          final account = data['user'] is Map
              ? Map<String, dynamic>.from(data['user'] as Map)
              : user;
          final spend = parseNumber(data['monthSpend']);
          final budget = parseNumber(data['monthlyBudget']);
          final budgets = parseMaps(data['budgets']);
          final expenses = parseMaps(data['recentExpenses']).take(20).toList();
          return RefreshIndicator(
            onRefresh: () async {
              ref.invalidate(provider);
              try {
                await ref.read(provider.future);
              } catch (_) {
                // The error state offers a retry.
              }
            },
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              children: [
                SwFadeIn(child: _ProfileCard(account: account)),
                const SizedBox(height: 14),
                SwFadeIn(
                  index: 1,
                  child: _SpendHero(
                    spend: spend,
                    budget: budget,
                    month: data['month'],
                  ),
                ),
                const SizedBox(height: 14),
                SwFadeIn(
                  index: 2,
                  child: Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => _openPage(
                            context,
                            'Expenses',
                            ExpenseScreen(adminMode: true, adminUser: user),
                          ),
                          icon: const Icon(Icons.receipt_long_rounded),
                          label: const Text('All expenses'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: FilledButton.tonalIcon(
                          onPressed: () => _openPage(
                            context,
                            'Insights',
                            AnalyticsScreen(adminMode: true, adminUser: user),
                          ),
                          icon: const Icon(Icons.insights_rounded),
                          label: const Text('Insights'),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
                const SwSectionHeader(title: 'Budgets'),
                const SizedBox(height: 10),
                if (budgets.isEmpty)
                  const SwEmptyCard(
                    message: 'No budgets are set for this month.',
                    icon: Icons.savings_rounded,
                  ),
                for (var i = 0; i < budgets.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: SwFadeIn(
                      index: i + 3,
                      child: _BudgetRow(budget: budgets[i]),
                    ),
                  ),
                const SizedBox(height: 14),
                const SwSectionHeader(title: 'Recent expenses'),
                const SizedBox(height: 10),
                if (expenses.isEmpty)
                  const SwEmptyCard(
                    message: 'No expenses recorded yet.',
                    icon: Icons.receipt_long_rounded,
                  )
                else
                  SwCard(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Column(
                      children: [
                        for (var i = 0; i < expenses.length; i++) ...[
                          if (i > 0) const Divider(height: 1),
                          _ExpenseRow(expense: expenses[i]),
                        ],
                      ],
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

void _openPage(BuildContext context, String title, Widget child) {
  Navigator.of(context).push(MaterialPageRoute<void>(
    builder: (_) => Scaffold(
      appBar: AppBar(title: Text(title)),
      body: child,
    ),
  ));
}

class _ProfileCard extends StatelessWidget {
  const _ProfileCard({required this.account});

  final Map<String, dynamic> account;

  @override
  Widget build(BuildContext context) {
    final name = '${account['fullName'] ?? 'VEKIVO user'}';
    final initial =
        name.trim().isEmpty ? 'U' : name.trim().substring(0, 1).toUpperCase();
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.primary,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 56,
                height: 56,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppColors.primarySoft,
                  shape: BoxShape.circle,
                  border: Border.all(
                      color: AppColors.surface.withValues(alpha: 0.4), width: 2),
                ),
                child: Text(initial,
                    style: const TextStyle(
                        color: AppColors.primary,
                        fontSize: 20,
                        fontWeight: FontWeight.w800)),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            color: AppColors.surface,
                            fontSize: 18,
                            fontWeight: FontWeight.w800)),
                    const SizedBox(height: 3),
                    Text('${account['email'] ?? ''}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            color: AppColors.surface.withValues(alpha: 0.78))),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _HeaderChip(
                  icon: Icons.verified_user_rounded,
                  label: '${account['status'] ?? 'ACTIVE'}'),
              _HeaderChip(
                  icon: Icons.badge_rounded,
                  label: '${account['role'] ?? 'USER'}'),
              if (account['createdAt'] != null)
                _HeaderChip(
                    icon: Icons.calendar_month_rounded,
                    label: 'Joined ${formatDate(account['createdAt'])}'),
            ],
          ),
        ],
      ),
    );
  }
}

class _HeaderChip extends StatelessWidget {
  const _HeaderChip({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: AppColors.surface.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: AppColors.surface),
            const SizedBox(width: 6),
            Text(label,
                style: const TextStyle(
                    color: AppColors.surface,
                    fontSize: 12,
                    fontWeight: FontWeight.w600)),
          ],
        ),
      );
}

class _SpendHero extends StatelessWidget {
  const _SpendHero({
    required this.spend,
    required this.budget,
    required this.month,
  });

  final double spend;
  final double budget;
  final Object? month;

  @override
  Widget build(BuildContext context) {
    final ratio = budget > 0 ? spend / budget : 0.0;
    final color = _budgetColor(ratio);
    return SwCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Spent this month · from ${formatDate(month)}',
              style: const TextStyle(color: AppColors.textMuted, fontSize: 13)),
          const SizedBox(height: 6),
          SwAnimatedMoney(
            value: spend,
            style: const TextStyle(
                color: AppColors.ink, fontSize: 34, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 16),
          _AnimatedBar(value: ratio, color: color),
          const SizedBox(height: 8),
          Text(
            budget > 0
                ? '${(ratio * 100).round()}% of ${formatMoney(budget)} monthly budget'
                : 'No monthly budget set',
            style: const TextStyle(color: AppColors.textMuted, fontSize: 12),
          ),
        ],
      ),
    );
  }
}

class _BudgetRow extends StatelessWidget {
  const _BudgetRow({required this.budget});

  final Map<String, dynamic> budget;

  @override
  Widget build(BuildContext context) {
    final percentage = parseNumber(budget['percentage']);
    final ratio = percentage / 100;
    final color = _budgetColor(ratio);
    final category = budget['category'] == null ? 'Overall' : '${budget['category']}';
    return SwCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${budget['name'] ?? 'Budget'}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            color: AppColors.ink, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 2),
                    Text(category,
                        style: const TextStyle(
                            color: AppColors.textMuted, fontSize: 12)),
                  ],
                ),
              ),
              Text('${percentage.round()}%',
                  style: TextStyle(color: color, fontWeight: FontWeight.w800)),
            ],
          ),
          const SizedBox(height: 12),
          _AnimatedBar(value: ratio, color: color),
          const SizedBox(height: 8),
          Text(
            '${formatMoney(budget['spent'])} of ${formatMoney(budget['amount'])}',
            style: const TextStyle(color: AppColors.textMuted, fontSize: 12),
          ),
        ],
      ),
    );
  }
}

class _ExpenseRow extends StatelessWidget {
  const _ExpenseRow({required this.expense});

  final Map<String, dynamic> expense;

  @override
  Widget build(BuildContext context) {
    final meta = [
      expense['category']?.toString(),
      formatDate(expense['expenseDateTime']),
      (expense['paymentMethod'] ?? expense['paymentPlatform'])?.toString(),
    ].where((part) => part != null && part.isNotEmpty && part != '—').join(' · ');
    return ListTile(
      title: Text('${expense['item'] ?? 'Expense'}',
          maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(meta, maxLines: 1, overflow: TextOverflow.ellipsis),
      trailing: Text(formatMoney(expense['amount']),
          style: const TextStyle(
              color: AppColors.ink, fontWeight: FontWeight.w800)),
    );
  }
}

/// Animated progress bar: teal under 80%, amber 80-99%, red at 100% and above.
class _AnimatedBar extends StatelessWidget {
  const _AnimatedBar({required this.value, required this.color});

  final double value;
  final Color color;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween<double>(begin: 0, end: value.clamp(0.0, 1.0).toDouble()),
        duration: const Duration(milliseconds: 700),
        curve: Curves.easeOutCubic,
        builder: (context, animated, _) => ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: LinearProgressIndicator(
            value: animated,
            minHeight: 10,
            backgroundColor: AppColors.canvasAlt,
            color: color,
          ),
        ),
      );
}

Color _budgetColor(double ratio) {
  if (ratio >= 1) return AppColors.danger;
  if (ratio >= 0.8) return AppColors.warning;
  return AppColors.success;
}
