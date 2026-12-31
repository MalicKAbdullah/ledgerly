import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledgerly/src/core/data/app_data.dart';
import 'package:ledgerly/src/core/providers.dart';
import 'package:ledgerly/src/features/invoices/models/invoice.dart';
import 'package:ledgerly/src/features/recurring/models/recurring_template.dart';

import '../helpers/app_harness.dart';
import '../helpers/fakes.dart';

RecurringTemplate _template({bool active = true}) => RecurringTemplate(
  id: 'rec-1',
  clientId: 'client-1',
  currency: 'USD',
  items: const [
    LineItem(
      id: 'i1',
      description: 'Retainer',
      quantityMilli: 1500,
      unitPriceMinor: 10000,
    ),
  ],
  frequency: RecurrenceFrequency.monthly,
  dayOfMonth: 31,
  startDate: DateTime(2026, 1, 31),
  active: active,
  nextRunDate: DateTime(2026, 8, 31),
  createdAt: DateTime(2026, 1, 1),
);

void main() {
  late AppHarness app;

  setUp(() => app = AppHarness());

  Future<void> open(WidgetTester tester, {bool active = true}) async {
    await app.seed(
      AppData(
        clients: [makeClient()],
        recurringTemplates: [_template(active: active)],
      ),
    );
    await app.pump(
      tester,
      '/invoices/recurring',
      overrides: [
        clockProvider.overrideWithValue(FakeClock(DateTime(2026, 8, 1))),
      ],
    );
  }

  Future<void> menu(WidgetTester tester, String action) async {
    await tapAndSettle(tester, find.byKey(const Key('recurring-menu-rec-1')));
    await tapAndSettle(tester, find.text(action));
  }

  testWidgets('a schedule row shows who, how often, how much and when next', (
    tester,
  ) async {
    await open(tester);

    expect(find.text('Ada Lovelace'), findsOneWidget);
    expect(find.text('Monthly on day 31'), findsOneWidget);
    // 1.5 × 100.00
    expect(amount(r'$ 150.00'), findsWidgets);
    expect(find.text('Next Aug 31'), findsOneWidget);
  });

  testWidgets('pausing from the menu stores the schedule as paused', (
    tester,
  ) async {
    await open(tester);
    await menu(tester, 'Pause');

    expect(find.text('Paused'), findsOneWidget);
    expect((await app.stored()).recurringTemplates.single.active, isFalse);
  });

  testWidgets('resuming from the menu keeps a next run that is still ahead', (
    tester,
  ) async {
    await open(tester, active: false);
    await menu(tester, 'Resume');

    final data = await app.stored();
    expect(data.recurringTemplates.single.active, isTrue);
    expect(data.recurringTemplates.single.nextRunDate, DateTime(2026, 8, 31));
    expect(data.invoices, isEmpty);
  });

  testWidgets('deleting a schedule removes it and keeps the client', (
    tester,
  ) async {
    await open(tester);
    await menu(tester, 'Delete');

    expect(find.text('No recurring schedules'), findsOneWidget);
    final data = await app.stored();
    expect(data.recurringTemplates, isEmpty);
    expect(data.clients, hasLength(1));
  });

  testWidgets('the amount per run includes discount and tax', (tester) async {
    await app.seed(
      AppData(
        clients: [makeClient()],
        recurringTemplates: [
          _template().copyWith(
            taxRateBp: 1000,
            discountType: DiscountType.fixed,
            discountValue: 5000,
          ),
        ],
      ),
    );
    await app.pump(
      tester,
      '/invoices/recurring',
      overrides: [
        clockProvider.overrideWithValue(FakeClock(DateTime(2026, 8, 1))),
      ],
    );

    // (150.00 − 50.00) × 1.10
    expect(amount(r'$ 110.00'), findsWidgets);
  });
}
