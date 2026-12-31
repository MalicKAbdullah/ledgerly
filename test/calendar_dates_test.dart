import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledgerly/src/core/calendar.dart';
import 'package:ledgerly/src/core/data/app_data.dart';
import 'package:ledgerly/src/core/providers.dart';
import 'package:ledgerly/src/features/estimates/models/estimate.dart';

import 'helpers/app_harness.dart';
import 'helpers/fakes.dart';

/// The day before this zone's next 25-hour day, or null when it has none.
DateTime? _beforeClocksGoBack() {
  for (var i = 0; i < 366; i++) {
    final day = DateTime(2026, 1, 1 + i);
    final next = DateTime(2026, 1, 2 + i);
    if (next.difference(day) > const Duration(hours: 24)) return day;
  }
  return null;
}

void main() {
  final eve = _beforeClocksGoBack();
  // Run with a zone that changes its clocks, e.g. TZ=Europe/London.
  final skip = eve == null ? 'this time zone has no clock change' : false;

  Estimate estimate(DateTime issued, DateTime validUntil) => Estimate(
    id: 'est-1',
    number: 'EST-2026-0001',
    clientId: 'client-1',
    currency: 'USD',
    issueDate: issued,
    validUntil: validUntil,
    createdAt: issued,
  );

  testWidgets('new, duplicated and converted documents count calendar days '
      'across a clock change', (tester) async {
    final today = eve!;
    DateTime inDays(int days) =>
        DateTime(today.year, today.month, today.day + days);
    final app = AppHarness();
    await app.seed(
      AppData(
        clients: [makeClient()],
        invoices: [makeInvoice(issueDate: inDays(0), dueDate: inDays(14))],
        estimates: [estimate(inDays(0), inDays(30))],
      ),
    );
    final clock = clockProvider.overrideWithValue(FakeClock(today));
    await app.pump(
      tester,
      '/invoices/new?clientId=client-1',
      overrides: [clock],
    );
    await addLineItem(tester, description: 'Work', quantity: '1', price: '1');
    await tapAndSettle(tester, find.byKey(const Key('save-invoice')));
    expect((await app.stored()).invoices.last.dueDate, inDays(14));

    await app.go(tester, '/invoices/estimates/new?clientId=client-1');
    await addLineItem(tester, description: 'Work', quantity: '1', price: '1');
    await tapAndSettle(tester, find.byKey(const Key('save-estimate')));
    expect((await app.stored()).estimates.last.validUntil, inDays(30));
  }, skip: eve == null);

  test('duplicate and convert count calendar days', () async {
    final today = eve!;
    DateTime inDays(int days) =>
        DateTime(today.year, today.month, today.day + days);
    final app = AppHarness();
    await app.seed(
      AppData(
        clients: [makeClient()],
        invoices: [makeInvoice(issueDate: inDays(0), dueDate: inDays(14))],
        estimates: [estimate(inDays(0), inDays(30))],
      ),
    );
    final container = app.container(FakeClock(today));
    addTearDown(container.dispose);
    await container.read(appDataProvider.future);
    final notifier = container.read(appDataProvider.notifier);

    expect((await notifier.duplicateInvoice('inv-1')).dueDate, inDays(14));
    expect((await notifier.duplicateEstimate('est-1')).validUntil, inDays(30));
    expect(
      (await notifier.convertEstimateToInvoice('est-1')).dueDate,
      inDays(14),
    );
  }, skip: skip);

  test('days between dates ignores the clock change', () {
    final today = eve!;
    final next = addDays(today, 1);
    expect(daysBetween(today, next), 1);
    expect(next, DateTime(today.year, today.month, today.day + 1));
  }, skip: skip);
}
