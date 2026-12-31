import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledgerly/src/core/data/app_data.dart';
import 'package:ledgerly/src/features/expenses/models/expense.dart';

import '../helpers/app_harness.dart';
import '../helpers/fakes.dart';

Expense _expense(
  String id, {
  required DateTime date,
  required int amountMinor,
  String currency = 'USD',
  String description = 'Cost',
  ExpenseCategory category = ExpenseCategory.other,
}) => Expense(
  id: id,
  date: date,
  category: category,
  description: description,
  amountMinor: amountMinor,
  currency: currency,
  createdAt: DateTime(2026, 1, 1),
);

void main() {
  late AppHarness app;

  setUp(() => app = AppHarness());

  Future<void> open(
    WidgetTester tester, [
    List<Expense> expenses = const [],
  ]) async {
    await app.seed(AppData(clients: [makeClient()], expenses: expenses));
    await app.pump(tester, '/expenses');
  }

  Future<void> submit(WidgetTester tester) =>
      tapAndSettle(tester, find.byKey(const Key('expense-submit')));

  testWidgets('a new expense is stored with its category, amount and client', (
    tester,
  ) async {
    await open(tester);
    await tapAndSettle(tester, find.byKey(const Key('add-expense')));

    await tapAndSettle(tester, find.byKey(const Key('category-software')));
    await tester.enterText(fieldByKey('expense-description'), ' Editor ');
    await tester.enterText(fieldByKey('expense-amount'), '1,234.56');
    await tapAndSettle(tester, find.byKey(const Key('expense-client')));
    await tapAndSettle(tester, find.text('Ada Lovelace').last);
    await submit(tester);

    final expense = (await app.stored()).expenses.single;
    expect(expense.description, 'Editor');
    expect(expense.category, ExpenseCategory.software);
    expect(expense.amountMinor, 123456);
    expect(expense.currency, 'USD');
    expect(expense.clientId, 'client-1');
  });

  testWidgets('a missing description or a zero amount is not saved', (
    tester,
  ) async {
    await open(tester);
    await tapAndSettle(tester, find.byKey(const Key('add-expense')));

    await tester.enterText(fieldByKey('expense-amount'), '0');
    await submit(tester);

    expect(find.text('Description is required'), findsOneWidget);
    expect(find.text('Enter an amount like 25.00'), findsOneWidget);
    expect((await app.stored()).expenses, isEmpty);
  });

  testWidgets('editing changes the amount of the same expense', (tester) async {
    await open(tester, [
      _expense(
        'e1',
        date: DateTime(2026, 3, 4),
        amountMinor: 500,
        description: 'Train',
        category: ExpenseCategory.travel,
      ),
    ]);
    await tapAndSettle(tester, find.text('Train'));
    await tester.enterText(fieldByKey('expense-amount'), '7.25');
    await submit(tester);

    final expense = (await app.stored()).expenses.single;
    expect(expense.id, 'e1');
    expect(expense.amountMinor, 725);
    expect(expense.date, DateTime(2026, 3, 4));
    expect(expense.category, ExpenseCategory.travel);
  });

  testWidgets('month totals add only the default currency', (tester) async {
    await open(tester, [
      _expense('a', date: DateTime(2026, 3, 1), amountMinor: 1050),
      _expense('b', date: DateTime(2026, 3, 31), amountMinor: 2025),
      _expense(
        'c',
        date: DateTime(2026, 3, 15),
        amountMinor: 9999,
        currency: 'EUR',
      ),
      _expense('d', date: DateTime(2026, 4, 1), amountMinor: 700),
    ]);

    expect(find.text('March 2026'), findsOneWidget);
    expect(find.text('April 2026'), findsOneWidget);
    // 10.50 + 20.25, the euro expense left out.
    expect(amount(r'$ 30.75'), findsWidgets);
  });

  testWidgets('category chip and search narrow the list', (tester) async {
    await open(tester, [
      _expense(
        'a',
        date: DateTime(2026, 3, 1),
        amountMinor: 100,
        description: 'Flight',
        category: ExpenseCategory.travel,
      ),
      _expense(
        'b',
        date: DateTime(2026, 3, 2),
        amountMinor: 200,
        description: 'Paper',
        category: ExpenseCategory.supplies,
      ),
    ]);

    await tapAndSettle(tester, find.widgetWithText(InkWell, 'Travel').first);
    expect(find.text('Flight'), findsOneWidget);
    expect(find.text('Paper'), findsNothing);

    await tester.enterText(find.byType(TextField), 'paper');
    await tester.pumpAndSettle();
    expect(find.text('No expenses match "paper".'), findsOneWidget);
  });

  testWidgets('deleting removes only that expense', (tester) async {
    await open(tester, [
      _expense('a', date: DateTime(2026, 3, 2), amountMinor: 100),
      _expense('b', date: DateTime(2026, 3, 1), amountMinor: 200),
    ]);

    await tapAndSettle(tester, find.byIcon(Icons.more_vert).first);
    await tapAndSettle(tester, find.text('Delete'));

    expect((await app.stored()).expenses.single.id, 'b');
  });

  testWidgets('an expense of a deleted client can be edited and stays '
      'linked', (tester) async {
    await open(tester, [
      _expense(
        'e1',
        date: DateTime.now(),
        amountMinor: 500,
        description: 'Train',
      ).copyWith(clientId: () => 'gone'),
    ]);

    await tapAndSettle(tester, find.text('Train'));
    expect(find.text('Deleted client'), findsOneWidget);
    await submit(tester);

    expect((await app.stored()).expenses.single.clientId, 'gone');
  });
}
