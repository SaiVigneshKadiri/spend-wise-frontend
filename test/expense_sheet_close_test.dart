import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vekivo/core/network/api_client.dart';
import 'package:vekivo/core/network/app_providers.dart';
import 'package:vekivo/features/expenses/expense_screen.dart';

void main() {
  testWidgets('saving a new expense closes the sheet', (tester) async {
    final api = _SavingApiClient();
    await _openSheet(tester, api, const ExpenseForm());

    await tester.enterText(
        find.widgetWithText(TextFormField, 'What did you spend on?'), 'Coffee');
    await tester.enterText(find.widgetWithText(TextFormField, 'Amount'), '250');
    await tester.tap(find.widgetWithText(FilledButton, 'Save expense'));
    await tester.pumpAndSettle();

    expect(api.postCount, 1);
    expect(find.byType(ExpenseForm), findsNothing);
    expect(api.lastQuery?.keys, containsAll(['from', 'to']));
    expect(api.lastQuery?.containsKey('q'), isFalse);
  });

  testWidgets('saving an edited expense closes the sheet', (tester) async {
    final api = _SavingApiClient();
    await _openSheet(tester, api, ExpenseForm(expense: _expense));

    await tester.enterText(find.widgetWithText(TextFormField, 'Amount'), '300');
    await tester.tap(find.widgetWithText(FilledButton, 'Update expense'));
    await tester.pumpAndSettle();

    expect(api.putCount, 1);
    expect(find.byType(ExpenseForm), findsNothing);
  });
}

Future<void> _openSheet(
    WidgetTester tester, ApiClient api, Widget form) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        apiClientProvider.overrideWithValue(api),
        expensesProvider.overrideWith((ref) async => <dynamic>[]),
      ],
      child: MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: ElevatedButton(
              onPressed: () => showModalBottomSheet<void>(
                context: context,
                isScrollControlled: true,
                useSafeArea: true,
                builder: (_) => form,
              ),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Open'));
  await tester.pumpAndSettle();
}

const _expense = <String, dynamic>{
  'id': 'e1',
  'item': 'Coffee',
  'amount': 250,
  'category': 'Food',
  'paymentMethod': 'CASH',
  'expenseDateTime': '2026-11-30T10:00:00Z',
};

class _SavingApiClient extends ApiClient {
  int postCount = 0;
  int putCount = 0;
  Map<String, dynamic>? lastQuery;

  @override
  Future<Map<String, dynamic>> post(String path,
      {Object? data, Options? options}) async {
    postCount++;
    return <String, dynamic>{};
  }

  @override
  Future<Map<String, dynamic>> put(String path, {Object? data}) async {
    putCount++;
    return <String, dynamic>{};
  }

  @override
  Future<List<dynamic>> getList(String path,
      {Map<String, dynamic>? queryParameters}) async {
    lastQuery = queryParameters;
    return <dynamic>[];
  }
}
