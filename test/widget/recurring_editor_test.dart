import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledgerly/src/core/data/app_data.dart';
import 'package:ledgerly/src/core/providers.dart';
import 'package:ledgerly/src/features/invoices/models/invoice.dart';
import 'package:ledgerly/src/features/invoices/services/invoice_calculator.dart';
import 'package:ledgerly/src/features/recurring/models/recurring_template.dart';

import '../helpers/app_harness.dart';
import '../helpers/fakes.dart';

DateTime _today() {
  final now = DateTime.now();
  return DateTime(now.year, now.month, now.day);
}

RecurringTemplate _template({
  DateTime? nextRunDate,
  int dayOfMonth = 1,
  DateTime? endDate,
}) => RecurringTemplate(
  id: 'rec-1',
  clientId: 'client-1',
  currency: 'USD',
  items: const [
    LineItem(
      id: 'i1',
      description: 'Retainer',
      quantityMilli: 1000,
      unitPriceMinor: 50000,
    ),
  ],
  frequency: RecurrenceFrequency.monthly,
  dayOfMonth: dayOfMonth,
  startDate: DateTime(2026, 1, 1),
  endDate: endDate,
  nextRunDate: nextRunDate ?? DateTime(2099, 1, 1),
  createdAt: DateTime(2026, 1, 1),
);

void main() {
  late AppHarness app;

  setUp(() => app = AppHarness());

  Future<void> pickClient(WidgetTester tester) async {
    await tapAndSettle(tester, find.byKey(const Key('client-dropdown')));
    await tapAndSettle(
      tester,
      find.text('Ada Lovelace — Analytical Engines Ltd').last,
    );
  }

  Future<void> save(WidgetTester tester) =>
      tapAndSettle(tester, find.byKey(const Key('save-recurring')));

  testWidgets('saving is refused without a client, then without an item', (
    tester,
  ) async {
    await app.seed(AppData(clients: [makeClient()]));
    await app.pump(tester, '/invoices/recurring/new');

    await save(tester);
    expect(find.text('Select a client before saving.'), findsOneWidget);

    await pickClient(tester);
    await save(tester);
    expect(find.text('Add at least one line item.'), findsOneWidget);
    expect((await app.stored()).recurringTemplates, isEmpty);
  });

  testWidgets('a new weekly schedule bills today with the entered discount, '
      'tax and due term, and next runs in a week', (tester) async {
    await app.seed(AppData(clients: [makeClient()]));
    await app.pump(tester, '/invoices/recurring/new');

    await pickClient(tester);
    await tapAndSettle(tester, find.text('Weekly'));
    await addLineItem(
      tester,
      description: 'Support',
      quantity: '2.5',
      price: '80',
    );
    await tapAndSettle(tester, find.text('Fixed'));
    await tester.enterText(fieldByLabel('Tax rate (%)'), '7.5');
    await tester.enterText(fieldByLabel('Discount (USD)'), '20');
    await tester.enterText(fieldByKey('recurring-due-days'), '30');
    await save(tester);

    final data = await app.stored();
    final today = _today();
    final invoice = data.invoices.single;
    final totals = InvoiceCalculator.calculate(invoice);
    // 2.5 × 80.00 = 200.00; less 20.00 = 180.00; 7.5% = 13.50.
    expect(totals.subtotal.minorUnits, 20000);
    expect(totals.discount.minorUnits, 2000);
    expect(totals.tax.minorUnits, 1350);
    expect(totals.total.minorUnits, 19350);
    expect(invoice.status, InvoiceStatus.draft);
    expect(invoice.number, 'INV-${today.year}-0001');
    expect(invoice.issueDate, today);
    expect(invoice.dueDate, DateTime(today.year, today.month, today.day + 30));

    final template = data.recurringTemplates.single;
    expect(template.frequency, RecurrenceFrequency.weekly);
    expect(
      template.nextRunDate,
      DateTime(today.year, today.month, today.day + 7),
    );
  });

  testWidgets('"Make recurring" carries the invoice\'s client, lines, tax, '
      'percent discount and notes into the schedule', (tester) async {
    final today = _today();
    // The schedule takes the invoice's day; one other than today's keeps its
    // first run from being due at once.
    final day = today.day == 28 ? 27 : 28;
    await app.seed(
      AppData(
        clients: [makeClient()],
        invoices: [
          makeInvoice(
            currency: 'EUR',
            issueDate: DateTime(2026, 1, day),
            taxRateBp: 2000,
            discountType: DiscountType.percent,
            discountValue: 1000,
            notes: 'As agreed.',
          ),
        ],
      ),
    );
    await app.pump(tester, '/invoices/recurring/new?fromInvoice=inv-1');
    await save(tester);

    final template = (await app.stored()).recurringTemplates.single;
    expect(template.clientId, 'client-1');
    expect(template.currency, 'EUR');
    expect(template.taxRateBp, 2000);
    expect(template.discountType, DiscountType.percent);
    expect(template.discountValue, 1000);
    expect(template.notes, 'As agreed.');
    expect(template.dayOfMonth, day);
    expect(template.items.single.unitPriceMinor, 10000);
    expect((await app.stored()).invoices, hasLength(1));
  });

  testWidgets('changing only the price keeps the next run date and bills '
      'nothing extra', (tester) async {
    await app.seed(
      AppData(
        clients: [makeClient()],
        recurringTemplates: [_template(endDate: DateTime(2099, 12, 31))],
      ),
    );
    await app.pump(tester, '/invoices/recurring/rec-1/edit');

    await tapAndSettle(tester, find.text('Retainer'));
    await tester.enterText(fieldByKey('item-price'), '650.50');
    await tapAndSettle(tester, find.byKey(const Key('item-submit')));
    await save(tester);

    final data = await app.stored();
    final template = data.recurringTemplates.single;
    expect(template.id, 'rec-1');
    expect(template.items.single.unitPriceMinor, 65050);
    expect(template.nextRunDate, DateTime(2099, 1, 1));
    expect(template.endDate, DateTime(2099, 12, 31));
    expect(data.invoices, isEmpty);
  });

  testWidgets('clearing the end date lets the schedule run forever', (
    tester,
  ) async {
    await app.seed(
      AppData(
        clients: [makeClient()],
        recurringTemplates: [_template(endDate: DateTime(2099, 12, 31))],
      ),
    );
    await app.pump(tester, '/invoices/recurring/rec-1/edit');

    await tapAndSettle(tester, find.text('Clear end date'));
    await save(tester);

    expect((await app.stored()).recurringTemplates.single.endDate, isNull);
  });

  testWidgets('switching a schedule off in the editor stores it paused', (
    tester,
  ) async {
    await app.seed(
      AppData(clients: [makeClient()], recurringTemplates: [_template()]),
    );
    await app.pump(tester, '/invoices/recurring/rec-1/edit');

    await tapAndSettle(tester, find.byKey(const Key('recurring-active')));
    await save(tester);

    expect((await app.stored()).recurringTemplates.single.active, isFalse);
  });

  Future<void> editOn20December(
    WidgetTester tester,
    RecurringTemplate template,
  ) async {
    await app.seed(
      AppData(clients: [makeClient()], recurringTemplates: [template]),
    );
    await app.pump(
      tester,
      '/invoices/recurring/rec-1/edit',
      overrides: [
        clockProvider.overrideWithValue(FakeClock(DateTime(2026, 12, 20))),
      ],
    );
  }

  testWidgets('changing the day of a running schedule bills no past month', (
    tester,
  ) async {
    await editOn20December(
      tester,
      _template(nextRunDate: DateTime(2027, 1, 1)),
    );

    await tester.enterText(fieldByKey('recurring-day'), '2');
    await save(tester);

    final data = await app.stored();
    expect(data.invoices, isEmpty);
    expect(data.recurringTemplates.single.nextRunDate, DateTime(2027, 1, 2));
  });

  testWidgets('switching a schedule back on skips the paused months', (
    tester,
  ) async {
    await editOn20December(
      tester,
      _template(nextRunDate: DateTime(2026, 3, 1)).copyWith(active: false),
    );

    await tapAndSettle(tester, find.byKey(const Key('recurring-active')));
    await save(tester);

    final data = await app.stored();
    expect(data.invoices, isEmpty);
    expect(data.recurringTemplates.single.active, isTrue);
    expect(data.recurringTemplates.single.nextRunDate, DateTime(2027, 1, 1));
  });

  testWidgets('a malformed or negative tax or discount is not saved', (
    tester,
  ) async {
    await app.seed(
      AppData(clients: [makeClient()], recurringTemplates: [_template()]),
    );
    await app.pump(tester, '/invoices/recurring/rec-1/edit');

    await tester.enterText(fieldByLabel('Tax rate (%)'), '-5');
    await save(tester);
    expect(find.text('Enter a tax rate like 7.5'), findsOneWidget);

    await tester.enterText(fieldByLabel('Tax rate (%)'), '5');
    await tapAndSettle(tester, find.text('Percent'));
    await tester.enterText(fieldByLabel('Discount (%)'), 'ten');
    await save(tester);
    expect(find.text('Enter a discount like 10'), findsOneWidget);
    expect((await app.stored()).recurringTemplates.single.taxRateBp, 0);
  });

  testWidgets('"Make recurring" on an invoice of a deleted client asks for a '
      'client', (tester) async {
    await app.seed(
      AppData(
        clients: [makeClient(id: 'other')],
        invoices: [makeInvoice()],
      ),
    );
    await app.pump(tester, '/invoices/recurring/new?fromInvoice=inv-1');

    await save(tester);

    expect(find.text('Select a client before saving.'), findsOneWidget);
  });
}
