import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../core/constants/app_colors.dart';
import '../../core/constants/expense_categories.dart';
import '../../core/network/api_client.dart';
import '../../core/network/app_providers.dart';
import '../../core/utils/clock.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/sw_ui.dart';
import '../home/admin_user_picker.dart';
import 'expense_details_sheet.dart';

const _upiPlatforms = <(String, String)>[
  ('GOOGLE_PAY', 'Google Pay'),
  ('PHONEPE', 'PhonePe'),
  ('PAYTM', 'Paytm'),
  ('BHIM', 'BHIM'),
  ('AMAZON_PAY', 'Amazon Pay'),
  ('OTHER', 'Other UPI app'),
];

const _upiPlatformFilters = <(String, String)>[
  ('*', 'All UPI apps'),
  ..._upiPlatforms,
];

const _paymentMethods = <(String, String)>[
  ('*', 'All methods'),
  ('CASH', 'Cash'),
  ('CARD', 'Card'),
  ('UPI', 'UPI'),
  ('BANK_TRANSFER', 'Bank transfer'),
];

/// Accent colours cycled by category position, so each category keeps its colour.
const _tints = AppColors.chart;

Color _categoryColor(String category) {
  final index = expenseCategories.indexOf(category);
  return _tints[(index < 0 ? _tints.length - 1 : index) % _tints.length];
}

String _paymentPlatformLabel(String value) {
  for (final platform in _upiPlatforms) {
    if (platform.$1 == value) return platform.$2;
  }
  return value.replaceAll('_', ' ');
}

String _labelFor(List<(String, String)> options, String value) => options
    .firstWhere((option) => option.$1 == value, orElse: () => options.first)
    .$2;

const _titleStyle = TextStyle(
  color: AppColors.ink,
  fontSize: 24,
  fontWeight: FontWeight.w800,
  letterSpacing: -0.4,
);

class ExpenseScreen extends ConsumerWidget {
  const ExpenseScreen({
    super.key,
    this.adminMode = false,
    this.adminUser,
    this.onUserSelected,
    this.onChangeUser,
  });
  final bool adminMode;
  final Map<String, dynamic>? adminUser;
  final ValueChanged<Map<String, dynamic>>? onUserSelected;
  final VoidCallback? onChangeUser;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (adminMode && adminUser == null) {
      return ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Text('Select a user', style: _titleStyle),
          const SizedBox(height: 6),
          const Text('Choose an account to view and manage its expenses.',
              style: TextStyle(color: AppColors.textMuted)),
          const SizedBox(height: 16),
          AdminUserPicker(onSelected: onUserSelected ?? (_) {}),
        ],
      );
    }

    final userId = '${adminUser?['id'] ?? ''}';
    final userName = '${adminUser?['fullName'] ?? ''}';
    final expenses = adminMode
        ? ref.watch(adminUserExpensesProvider(userId))
        : ref.watch(expensesProvider);
    return expenses.when(
      // Keep the current list (and the date filter) visible while a new date range loads.
      skipLoadingOnReload: true,
      loading: () => ListView(
        padding: const EdgeInsets.all(20),
        children: const [SwSkeletonList()],
      ),
      error: (_, __) => SwLoadError(
        message: 'Could not load expenses.',
        onRetry: () => adminMode
            ? ref.invalidate(adminUserExpensesProvider(userId))
            : ref.invalidate(expensesProvider),
      ),
      data: (rows) => Scaffold(
        // Floating button sits at the thumb's reach, unlike a header button.
        floatingActionButton: FloatingActionButton.extended(
          onPressed: () => _openExpenseForm(
            context,
            adminMode: adminMode,
            adminUserId: adminMode ? userId : null,
            adminUserName: adminMode ? userName : null,
          ),
          icon: const Icon(Icons.add_rounded),
          label: const Text('Add expense'),
        ),
        body: RefreshIndicator(
          onRefresh: () => adminMode
              ? ref.refresh(adminUserExpensesProvider(userId).future)
              : ref.refresh(expensesProvider.future),
          child: _ExpenseList(
            rows: rows,
            adminMode: adminMode,
            adminUserId: adminMode ? userId : null,
            adminUserName: adminMode ? userName : null,
            header: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (adminMode) ...[
                  SwCard(
                    child: Row(
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: AppColors.primarySoft,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: const Icon(Icons.person_outline_rounded,
                              color: AppColors.primary),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(userName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      color: AppColors.ink,
                                      fontWeight: FontWeight.w700)),
                              Text('${adminUser?['email'] ?? ''}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      color: AppColors.textMuted,
                                      fontSize: 12.5)),
                            ],
                          ),
                        ),
                        TextButton(
                          onPressed: onChangeUser,
                          child: const Text('Change'),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                SwSectionHeader(
                    title: adminMode ? 'Recent expenses' : 'Expenses'),
                const SizedBox(height: 12),
                _DateRangeFilter(adminMode: adminMode),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Opens the add/edit form as a bottom sheet. The form draws its own rounded surface.
Future<void> _openExpenseForm(
  BuildContext context, {
  Map<String, dynamic>? expense,
  required bool adminMode,
  String? adminUserId,
  String? adminUserName,
}) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => ExpenseForm(
        expense: expense,
        adminMode: adminMode,
        adminUserId: adminUserId,
        adminUserName: adminUserName,
      ),
    );

/// Date filter: quick presets plus a custom calendar range. Changing it refetches from the server.
class _DateRangeFilter extends ConsumerWidget {
  const _DateRangeFilter({required this.adminMode});

  final bool adminMode;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider =
        adminMode ? adminExpenseDateRangeProvider : expenseDateRangeProvider;
    final range = ref.watch(provider);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final presets = <(String, ExpenseDateRange?)>[
      ('All dates', null),
      ('Last 7 days', ExpenseDateRange(today.subtract(const Duration(days: 6)), today)),
      ('This month', ExpenseDateRange(DateTime(today.year, today.month), today)),
      ('Last 30 days', ExpenseDateRange(today.subtract(const Duration(days: 29)), today)),
    ];
    final isPreset = presets.any((preset) => preset.$2 == range);
    final isCustom = range != null && !isPreset;
    final customLabel = isCustom
        ? '${DateFormat('d MMM yy').format(range.first)} – ${DateFormat('d MMM yy').format(range.last)}'
        : 'Pick dates';

    return SizedBox(
      height: 40,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          for (final (label, value) in presets)
            _dateChip(
              label,
              selected: range == value,
              onTap: () => ref.read(provider.notifier).state = value,
            ),
          _dateChip(
            customLabel,
            selected: isCustom,
            icon: Icons.date_range_rounded,
            onTap: () async {
              final picked = await showDateRangePicker(
                context: context,
                firstDate: DateTime(2000),
                lastDate: today.add(const Duration(days: 366)),
                initialDateRange: range == null
                    ? null
                    : DateTimeRange(start: range.first, end: range.last),
              );
              if (picked != null) {
                ref.read(provider.notifier).state =
                    ExpenseDateRange(picked.start, picked.end);
              }
            },
          ),
        ],
      ),
    );
  }

  Widget _dateChip(
    String label, {
    required bool selected,
    IconData? icon,
    required VoidCallback onTap,
  }) {
    final color = selected ? AppColors.primary : AppColors.textSecondary;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        avatar: icon == null ? null : Icon(icon, size: 16, color: color),
        label: Text(label),
        selected: selected,
        showCheckmark: false,
        selectedColor: AppColors.primarySoft,
        side: BorderSide(color: selected ? AppColors.primary : AppColors.border),
        labelStyle: TextStyle(color: color, fontWeight: FontWeight.w600),
        onSelected: (_) => onTap(),
      ),
    );
  }
}

class _ExpenseList extends ConsumerStatefulWidget {
  const _ExpenseList({
    required this.rows,
    required this.header,
    required this.adminMode,
    this.adminUserId,
    this.adminUserName,
  });
  final List<dynamic> rows;
  final Widget header;
  final bool adminMode;
  final String? adminUserId;
  final String? adminUserName;

  @override
  ConsumerState<_ExpenseList> createState() => _ExpenseListState();
}

class _ExpenseListState extends ConsumerState<_ExpenseList> {
  final _search = TextEditingController();
  Timer? _debounce;
  String _category = '*';
  String _method = '*';
  String _platform = '*';

  @override
  void initState() {
    super.initState();
    // Keep the box in step with a search that is still applied (e.g. after an error rebuilt the list).
    if (!widget.adminMode) _search.text = ref.read(expenseSearchProvider);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  /// Pushes the trimmed search to the server query. Admin lists have no server search, so they skip it.
  void _updateSearch(String text, {bool immediate = false}) {
    _debounce?.cancel();
    if (widget.adminMode) return;
    void write() {
      ref.read(expenseSearchProvider.notifier).state = text.trim();
    }

    if (immediate) {
      write();
    } else {
      _debounce = Timer(const Duration(milliseconds: 350), write);
    }
  }

  @override
  Widget build(BuildContext context) {
    final normalizedQuery = _search.text.trim().toLowerCase();
    final categories = widget.rows
        .whereType<Map>()
        .map((row) => '${row['category'] ?? 'Other'}')
        .toSet()
        .toList()
      ..sort();
    final filtered = widget.rows.whereType<Map>().where((row) {
      final matchesCategory =
          _category == '*' || '${row['category'] ?? 'Other'}' == _category;
      final matchesMethod =
          _method == '*' || '${row['paymentMethod'] ?? ''}' == _method;
      final matchesPlatform =
          _platform == '*' || '${row['paymentPlatform'] ?? ''}' == _platform;
      final matchesText = normalizedQuery.isEmpty ||
          '${row['item'] ?? ''}'.toLowerCase().contains(normalizedQuery) ||
          '${row['category'] ?? ''}'.toLowerCase().contains(normalizedQuery) ||
          '${row['paymentPlatform'] ?? ''}'
              .toLowerCase()
              .contains(normalizedQuery);
      return matchesCategory && matchesMethod && matchesPlatform && matchesText;
    }).toList()
      ..sort((a, b) => _sortTime(b).compareTo(_sortTime(a)));
    final total = filtered.fold<double>(
      0,
      (sum, row) => sum + (double.tryParse('${row['amount']}') ?? 0),
    );
    final entries = _groupByDay(filtered, ref.read(clockProvider)());

    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                widget.header,
                const SizedBox(height: 14),
                TextField(
                  controller: _search,
                  onChanged: (value) {
                    setState(() {});
                    _updateSearch(value);
                  },
                  decoration: InputDecoration(
                    hintText: 'Search expenses',
                    prefixIcon: const Icon(Icons.search_rounded),
                    suffixIcon: _search.text.isEmpty
                        ? null
                        : IconButton(
                            tooltip: 'Clear search',
                            onPressed: () {
                              _search.clear();
                              setState(() {});
                              _updateSearch('', immediate: true);
                            },
                            icon: const Icon(Icons.close_rounded),
                          ),
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  height: 40,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    children: [
                      for (final category in ['*', ...categories])
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            label: Text(category == '*' ? 'All' : category),
                            selected: _category == category,
                            showCheckmark: false,
                            selectedColor: AppColors.primarySoft,
                            side: BorderSide(
                              color: _category == category
                                  ? AppColors.primary
                                  : AppColors.border,
                            ),
                            labelStyle: TextStyle(
                              color: _category == category
                                  ? AppColors.primary
                                  : AppColors.textSecondary,
                              fontWeight: FontWeight.w600,
                            ),
                            onSelected: (_) =>
                                setState(() => _category = category),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: _FilterPill(
                        tooltip: 'Payment method',
                        icon: Icons.payments_rounded,
                        label: _labelFor(_paymentMethods, _method),
                        active: _method != '*',
                        options: _paymentMethods,
                        onSelected: (value) => setState(() {
                          _method = value;
                          if (_method != 'UPI') _platform = '*';
                        }),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _FilterPill(
                        tooltip: 'UPI app',
                        icon: Icons.account_balance_wallet_rounded,
                        label: _labelFor(_upiPlatformFilters, _platform),
                        active: _platform != '*',
                        options: _upiPlatformFilters,
                        onSelected: (value) => setState(() {
                          _platform = value;
                          if (_platform != '*') _method = 'UPI';
                        }),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        SliverPersistentHeader(
          pinned: true,
          delegate: _SummaryDelegate(
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    '${filtered.length} of ${widget.rows.length} ${widget.adminMode ? 'records' : 'transactions'}',
                    style: const TextStyle(
                        color: AppColors.textMuted, fontSize: 13),
                  ),
                ),
                SwAnimatedMoney(
                  value: total,
                  style: const TextStyle(
                      color: AppColors.ink,
                      fontSize: 18,
                      fontWeight: FontWeight.w800),
                ),
              ],
            ),
          ),
        ),
        if (filtered.isEmpty)
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
            sliver: SliverToBoxAdapter(
              child: SwEmptyCard(
                icon: widget.rows.isEmpty
                    ? Icons.receipt_long_rounded
                    : Icons.filter_alt_off_rounded,
                message: widget.rows.isEmpty
                    ? 'No expenses yet. Add one to get started.'
                    : 'No expenses match these filters.',
              ),
            ),
          )
        else
          SliverPadding(
            // Bottom inset keeps the last row clear of the floating button.
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 96),
            sliver: SliverList.builder(
              itemCount: entries.length,
              itemBuilder: (context, index) {
                final entry = entries[index];
                final child = entry is String
                    ? _DayHeader(label: entry)
                    : _ExpenseTile(
                        expense: Map<String, dynamic>.from(entry as Map),
                        adminMode: widget.adminMode,
                        adminUserId: widget.adminUserId,
                        adminUserName: widget.adminUserName,
                      );
                // Only the first screenful animates in; later rows appear instantly.
                return index < 8 ? SwFadeIn(index: index, child: child) : child;
              },
            ),
          ),
      ],
    );
  }

  static DateTime _sortTime(Map row) =>
      DateTime.tryParse('${row['expenseDateTime']}') ?? DateTime(1970);

  /// Flattens sorted rows into day-header strings and rows, in display order.
  static List<Object> _groupByDay(List<Map> rows, DateTime now) {
    final out = <Object>[];
    String? current;
    for (final row in rows) {
      final label = _dayLabel(row['expenseDateTime'], now);
      if (label != current) {
        out.add(label);
        current = label;
      }
      out.add(row);
    }
    return out;
  }

  static String _dayLabel(Object? value, DateTime now) {
    final date = DateTime.tryParse('$value')?.toLocal();
    if (date == null) return formatDate(value);
    final day = DateTime(date.year, date.month, date.day);
    final today = DateTime(now.year, now.month, now.day);
    if (day == today) return 'Today';
    if (day == DateTime(today.year, today.month, today.day - 1)) {
      return 'Yesterday';
    }
    return formatDate(value);
  }
}

class _FilterPill extends StatelessWidget {
  const _FilterPill({
    required this.tooltip,
    required this.icon,
    required this.label,
    required this.active,
    required this.options,
    required this.onSelected,
  });

  final String tooltip;
  final IconData icon;
  final String label;
  final bool active;
  final List<(String, String)> options;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) => PopupMenuButton<String>(
        tooltip: tooltip,
        onSelected: onSelected,
        itemBuilder: (_) => [
          for (final option in options)
            PopupMenuItem(value: option.$1, child: Text(option.$2)),
        ],
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          height: 42,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: active ? AppColors.primarySoft : AppColors.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: active ? AppColors.primary : AppColors.border,
            ),
          ),
          child: Row(
            children: [
              Icon(icon,
                  size: 16,
                  color: active ? AppColors.primary : AppColors.textMuted),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: active ? AppColors.primary : AppColors.textSecondary,
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                  ),
                ),
              ),
              const Icon(Icons.expand_more_rounded,
                  size: 18, color: AppColors.textMuted),
            ],
          ),
        ),
      );
}

class _SummaryDelegate extends SliverPersistentHeaderDelegate {
  _SummaryDelegate({required this.child});
  final Widget child;

  static const _height = 52.0;

  @override
  double get minExtent => _height;

  @override
  double get maxExtent => _height;

  @override
  Widget build(
          BuildContext context, double shrinkOffset, bool overlapsContent) =>
      Container(
        color: AppColors.canvas,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        alignment: Alignment.center,
        child: child,
      );

  @override
  bool shouldRebuild(covariant _SummaryDelegate oldDelegate) => true;
}

class _DayHeader extends StatelessWidget {
  const _DayHeader({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 14, 4, 8),
        child: Text(
          label,
          style: const TextStyle(
            color: AppColors.textMuted,
            fontSize: 13,
            fontWeight: FontWeight.w700,
          ),
        ),
      );
}

class _ExpenseTile extends ConsumerWidget {
  const _ExpenseTile({
    required this.expense,
    required this.adminMode,
    this.adminUserId,
    this.adminUserName,
  });
  final Map<String, dynamic> expense;
  final bool adminMode;
  final String? adminUserId;
  final String? adminUserName;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final category = '${expense['category'] ?? 'Other'}';
    final tint = _categoryColor(category);
    final platform = expense['paymentPlatform'];
    final method = '${expense['paymentMethod'] ?? ''}'.replaceAll('_', ' ');
    final payment = platform == null
        ? method
        : '$method · ${_paymentPlatformLabel('$platform')}';

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: SwCard(
        padding: const EdgeInsets.fromLTRB(12, 12, 4, 12),
        onTap: () => showExpenseDetailsSheet(
          context,
          expense: expense,
          onEdit: () => _edit(context),
        ),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: tint.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(Icons.receipt_long_rounded, color: tint),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${expense['item'] ?? 'Expense'}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        color: AppColors.ink,
                        fontSize: 15,
                        fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '$category · ${formatDate(expense['expenseDateTime'])}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        color: AppColors.textMuted, fontSize: 12.5),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    payment,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        color: AppColors.textMuted, fontSize: 12.5),
                  ),
                  if (adminMode)
                    Text(
                      'For ${expense['userFullName'] ?? 'Unknown user'}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          color: AppColors.textMuted, fontSize: 12),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              formatMoney(expense['amount']),
              style: const TextStyle(
                  color: AppColors.ink,
                  fontSize: 15,
                  fontWeight: FontWeight.w800),
            ),
            PopupMenuButton<String>(
              tooltip: 'Expense actions',
              icon: const Icon(Icons.more_vert_rounded,
                  color: AppColors.textMuted),
              onSelected: (action) {
                if (action == 'edit') _edit(context);
                if (action == 'delete') _delete(context, ref);
              },
              itemBuilder: (context) => const [
                PopupMenuItem(value: 'edit', child: Text('Edit')),
                PopupMenuItem(value: 'delete', child: Text('Delete')),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _edit(BuildContext context) => _openExpenseForm(
        context,
        expense: expense,
        adminMode: adminMode,
        adminUserId: adminUserId,
        adminUserName: adminUserName,
      );

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete expense?'),
        content: Text('Remove "${expense['item']}" from this account?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      final expenseId = '${expense['id']}';
      if (!context.mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      try {
        if (adminMode) {
          await ref.read(apiClientProvider).delete(
                '/admin/users/$adminUserId/expenses/$expenseId',
              );
          ref.invalidate(adminUserExpensesProvider(adminUserId!));
          ref.invalidate(adminAnalyticsProvider);
          ref.invalidate(adminDashboardProvider);
        } else {
          await ref.read(apiClientProvider).delete(
                '/users/me/expenses/$expenseId',
              );
          ref.invalidate(expensesProvider);
          ref.invalidate(dashboardProvider);
          ref.invalidate(analyticsProvider);
          ref.invalidate(budgetsProvider);
          ref.invalidate(budgetAlertsProvider);
        }
      } on DioException catch (error) {
        messenger.showSnackBar(
          SnackBar(content: Text(apiError(error))),
        );
      }
    }
  }
}

class ExpenseForm extends ConsumerStatefulWidget {
  const ExpenseForm({
    super.key,
    this.expense,
    this.adminMode = false,
    this.adminUserId,
    this.adminUserName,
  });
  final Map<String, dynamic>? expense;
  final bool adminMode;
  final String? adminUserId;
  final String? adminUserName;

  @override
  ConsumerState<ExpenseForm> createState() => _ExpenseFormState();
}

class _ExpenseFormState extends ConsumerState<ExpenseForm> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _item;
  late final TextEditingController _amount;
  late final TextEditingController _transactionId;
  late final TextEditingController _notes;
  late String _category;
  late String _paymentMethod;
  String? _paymentPlatform;
  late DateTime _date;
  bool _saving = false;

  static const _methods = ['CASH', 'CARD', 'UPI', 'BANK_TRANSFER'];

  @override
  void initState() {
    super.initState();
    final expense = widget.expense;
    _item = TextEditingController(text: '${expense?['item'] ?? ''}');
    _amount = TextEditingController(text: '${expense?['amount'] ?? ''}');
    _transactionId =
        TextEditingController(text: '${expense?['transactionId'] ?? ''}');
    _notes = TextEditingController(text: '${expense?['notes'] ?? ''}');
    final category = expense?['category'] as String?;
    _category = expenseCategories.contains(category) ? category! : 'Other';
    final payment = expense?['paymentMethod'] as String?;
    _paymentMethod = _methods.contains(payment) ? payment! : 'CASH';
    final platform = expense?['paymentPlatform'] as String?;
    _paymentPlatform =
        _upiPlatforms.any((option) => option.$1 == platform) ? platform : null;
    _date =
        DateTime.tryParse('${expense?['expenseDateTime'] ?? ''}')?.toLocal() ??
            DateTime.now();
  }

  @override
  void dispose() {
    _item.dispose();
    _amount.dispose();
    _transactionId.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _save({bool confirmedDuplicate = false}) async {
    // Ignores taps while a save or the duplicate dialog is open; the confirmed re-entry is allowed.
    if (_saving && !confirmedDuplicate) return;
    setState(() => _saving = true);
    try {
      await _submit(confirmedDuplicate: confirmedDuplicate);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not save the expense. Please try again.')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _submit({bool confirmedDuplicate = false}) async {
    if (!_formKey.currentState!.validate()) return;
    final amount = parseMoneyInput(_amount.text)!;
    if (!confirmedDuplicate && widget.expense == null) {
      late final List<dynamic> existing;
      try {
        // Only that day's expenses: fast on slow links, and ignores the list's search and date filters.
        existing = await ref.read(apiClientProvider).getList(
              widget.adminMode
                  ? '/admin/users/${widget.adminUserId}/expenses'
                  : '/users/me/expenses',
              queryParameters: expenseQuery(ExpenseDateRange(_date, _date), ''),
            );
      } on DioException catch (error) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(apiError(error))),
          );
        }
        return;
      }
      final duplicate = existing.whereType<Map>().any((row) => ((row[
                      'transactionId'] !=
                  null &&
              _transactionId.text.trim().isNotEmpty &&
              '${row['transactionId']}'.toLowerCase() ==
                  _transactionId.text.trim().toLowerCase()) ||
          ('${row['item']}'.trim().toLowerCase() ==
                  _item.text.trim().toLowerCase() &&
              tryParseDecimal('${row['amount']}')?.compareTo(amount) == 0 &&
              DateTime.tryParse('${row['expenseDateTime']}')?.toLocal().year ==
                  _date.year &&
              DateTime.tryParse('${row['expenseDateTime']}')?.toLocal().day ==
                  _date.day &&
              DateTime.tryParse('${row['expenseDateTime']}')?.toLocal().month ==
                  _date.month)));
      if (duplicate && mounted) {
        final proceed = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Possible duplicate'),
            content: const Text(
                'A similar expense is already recorded. Save this one anyway?'),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text('Review')),
              FilledButton(
                  onPressed: () => Navigator.pop(context, true),
                  child: const Text('Save anyway')),
            ],
          ),
        );
        if (proceed == true) return _submit(confirmedDuplicate: true);
        return;
      }
    }

    final body = <String, dynamic>{
      'item': _item.text.trim(),
      'amount': amount.toString(),
      'category': _category,
      'paymentMethod': _paymentMethod,
      'paymentPlatform': _paymentMethod == 'UPI' ? _paymentPlatform : null,
      'transactionId': _transactionId.text.trim().isEmpty
          ? null
          : _transactionId.text.trim(),
      'expenseDateTime': _date.toUtc().toIso8601String(),
      'notes': _notes.text.trim().isEmpty ? null : _notes.text.trim(),
    };
    try {
      final api = ref.read(apiClientProvider);
      final current = widget.expense;
      if (current == null) {
        if (widget.adminMode) {
          await api.post('/admin/users/${widget.adminUserId}/expenses',
              data: body);
        } else {
          await api.post('/users/me/expenses', data: body);
        }
      } else {
        if (widget.adminMode) {
          await api.put(
            '/admin/users/${widget.adminUserId}/expenses/${current['id']}',
            data: body,
          );
        } else {
          await api.put('/users/me/expenses/${current['id']}', data: body);
        }
      }
      // Close first: the expense is already saved, so nothing after this may keep the sheet open.
      if (mounted) Navigator.pop(context);
      if (widget.adminMode) {
        ref.invalidate(adminUserExpensesProvider(widget.adminUserId!));
        ref.invalidate(adminAnalyticsProvider);
      } else {
        ref.invalidate(expensesProvider);
        ref.invalidate(dashboardProvider);
        ref.invalidate(budgetsProvider);
        ref.invalidate(budgetAlertsProvider);
        ref.invalidate(analyticsProvider);
      }
      ref.invalidate(adminDashboardProvider);
    } on DioException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(apiError(error))),
      );
    }
  }

  Future<void> _chooseDate() async {
    final selected = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (selected != null) {
      setState(() => _date = DateTime(
            selected.year,
            selected.month,
            selected.day,
            _date.hour,
            _date.minute,
          ));
    }
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.expense != null;
    return Padding(
      // Lifts the whole sheet above the keyboard so the save button stays reachable.
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Container(
        decoration: const BoxDecoration(
          color: AppColors.canvas,
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: SafeArea(
          top: false,
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 10),
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppColors.border,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(22, 14, 8, 0),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(isEdit ? 'Edit expense' : 'Add expense',
                                style: _titleStyle),
                            if (widget.adminMode &&
                                widget.adminUserName != null)
                              Text('For ${widget.adminUserName}',
                                  style: const TextStyle(
                                      color: AppColors.textMuted,
                                      fontSize: 13)),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Close',
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ],
                  ),
                ),
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(22, 16, 22, 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SwCard(
                          padding: const EdgeInsets.fromLTRB(18, 12, 18, 6),
                          child: TextFormField(
                            controller: _amount,
                            keyboardType: const TextInputType.numberWithOptions(
                                decimal: true),
                            style: const TextStyle(
                                color: AppColors.ink,
                                fontSize: 34,
                                fontWeight: FontWeight.w800),
                            decoration: const InputDecoration(
                              labelText: 'Amount',
                              prefixText: '₹ ',
                              prefixStyle: TextStyle(
                                  color: AppColors.ink,
                                  fontSize: 34,
                                  fontWeight: FontWeight.w800),
                              border: InputBorder.none,
                            ),
                            validator: (value) => validateMoney(value),
                          ),
                        ),
                        const SizedBox(height: 12),
                        SwCard(
                          padding: const EdgeInsets.all(16),
                          child: TextFormField(
                            controller: _item,
                            textCapitalization: TextCapitalization.sentences,
                            decoration: const InputDecoration(
                              labelText: 'What did you spend on?',
                              border: InputBorder.none,
                            ),
                            validator: (value) =>
                                value == null || value.trim().isEmpty
                                    ? 'Enter a description'
                                    : null,
                          ),
                        ),
                        const SizedBox(height: 22),
                        const _SectionLabel('Category'),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final category in expenseCategories)
                              _pill(
                                label: category,
                                selected: _category == category,
                                color: _categoryColor(category),
                                onTap: () =>
                                    setState(() => _category = category),
                              ),
                          ],
                        ),
                        const SizedBox(height: 22),
                        const _SectionLabel('Payment method'),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final method in _methods)
                              _pill(
                                label: method.replaceAll('_', ' '),
                                selected: _paymentMethod == method,
                                color: AppColors.primary,
                                onTap: () => setState(() {
                                  _paymentMethod = method;
                                  if (_paymentMethod != 'UPI') {
                                    _paymentPlatform = null;
                                  }
                                }),
                              ),
                          ],
                        ),
                        if (_paymentMethod == 'UPI') ...[
                          const SizedBox(height: 22),
                          const _SectionLabel('UPI app'),
                          FormField<String>(
                            initialValue: _paymentPlatform,
                            validator: (value) => value == null
                                ? 'Select the UPI app used for payment'
                                : null,
                            builder: (field) => Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: [
                                    for (final option in _upiPlatforms)
                                      _pill(
                                        label: option.$2,
                                        selected: field.value == option.$1,
                                        color: AppColors.primary,
                                        onTap: () {
                                          field.didChange(option.$1);
                                          setState(() =>
                                              _paymentPlatform = option.$1);
                                        },
                                      ),
                                  ],
                                ),
                                if (field.hasError)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 8),
                                    child: Text(field.errorText!,
                                        style: const TextStyle(
                                            color: AppColors.danger,
                                            fontSize: 12)),
                                  ),
                              ],
                            ),
                          ),
                        ],
                        if (_paymentMethod != 'CASH') ...[
                          const SizedBox(height: 12),
                          TextFormField(
                            controller: _transactionId,
                            decoration: const InputDecoration(
                                labelText: 'Transaction reference (optional)'),
                          ),
                        ],
                        const SizedBox(height: 16),
                        SwCard(
                          onTap: _chooseDate,
                          padding: const EdgeInsets.symmetric(
                              horizontal: 16, vertical: 14),
                          child: Row(
                            children: [
                              const Icon(Icons.calendar_today_rounded,
                                  size: 20, color: AppColors.primary),
                              const SizedBox(width: 12),
                              const Text('Date',
                                  style: TextStyle(color: AppColors.textMuted)),
                              const Spacer(),
                              Text(formatDate(_date.toIso8601String()),
                                  style: const TextStyle(
                                      color: AppColors.ink,
                                      fontWeight: FontWeight.w700)),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: _notes,
                          maxLines: 2,
                          decoration: const InputDecoration(
                              labelText: 'Notes (optional)'),
                        ),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(22, 10, 22, 16),
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(56),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(18)),
                      textStyle: const TextStyle(fontFamily: 'Roboto', 
                          fontSize: 16, fontWeight: FontWeight.w700),
                    ),
                    onPressed: _saving ? null : _save,
                    child: _saving
                        ? const SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(strokeWidth: 2))
                        : Text(isEdit ? 'Update expense' : 'Save expense'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _pill({
    required String label,
    required bool selected,
    required Color color,
    required VoidCallback onTap,
  }) =>
      ChoiceChip(
        label: Text(label),
        selected: selected,
        showCheckmark: false,
        onSelected: (_) => onTap(),
        selectedColor: AppColors.primarySoft,
        backgroundColor: AppColors.surface,
        side: BorderSide(color: selected ? color : AppColors.border),
        labelStyle: TextStyle(
          color: selected ? color : AppColors.textSecondary,
          fontWeight: FontWeight.w600,
        ),
      );
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(left: 2, bottom: 8),
        child: Text(
          text.toUpperCase(),
          style: const TextStyle(
            color: AppColors.textMuted,
            fontSize: 12,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.6,
          ),
        ),
      );
}
