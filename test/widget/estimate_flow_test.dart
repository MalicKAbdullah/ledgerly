import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledgerly/src/core/data/app_data.dart';
import 'package:ledgerly/src/features/estimates/models/estimate.dart';
import 'package:ledgerly/src/features/invoices/models/invoice.dart';

import '../helpers/app_harness.dart';
import '../helpers/fakes.dart';

Estimate _estimate({
  String id = 'est-1',
  String number = 'EST-2026-0001',
  EstimateStatus status = EstimateStatus.draft,
  DateTime? validUntil,
  DiscountType discountType = DiscountType.none,
  int discountValue = 0,
  int taxRateBp = 0,
}) => Estimate(
  id: id,
  number: number,
  clientId: 'client-1',
  currency: 'USD',
  issueDate: DateTime(2026, 6, 1),
  validUntil: validUntil ?? DateTime(2099, 1, 1),
  items: const [
    LineItem(
      id: 'i1',
      description: 'Discovery',
      quantityMilli: 3000,
      unitPriceMinor: 3333,
    ),
  ],
  status: status,
  discountType: discountType,
  discountValue: discountValue,
  taxRateBp: taxRateBp,
  createdAt: DateTime(2026, 6, 1),
);

void main() {
  late AppHarness app;

  setUp(() => app = AppHarness());

  Future<void> seed(List<Estimate> estimates) =>
      app.seed(AppData(clients: [makeClient()], estimates: estimates));

  testWidgets('a new estimate is refused until it has a client and an item, '
      'then previews and saves the worked totals', (tester) async {
    await seed(const []);
    await app.pump(tester, '/invoices/estimates/new');

    final save = find.byKey(const Key('save-estimate'));
    await tapAndSettle(tester, save);
    expect(find.text('Select a client before saving.'), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const Key('client-dropdown')));
    await tapAndSettle(
      tester,
      find.text('Ada Lovelace — Analytical Engines Ltd').last,
    );
    await tapAndSettle(tester, save);
    expect(find.text('Add at least one line item.'), findsOneWidget);

    await addLineItem(
      tester,
      description: 'Discovery',
      quantity: '3',
      price: '33.33',
    );
    await tapAndSettle(tester, find.text('Percent'));
    await tester.enterText(fieldByLabel('Discount (%)'), '10');
    await tester.enterText(fieldByLabel('Tax rate (%)'), '7.5');
    await tester.pumpAndSettle();
    // 99.99 less 10% (10.00) = 89.99; 7.5% of that = 6.75; total 96.74.
    expect(find.text(r'-$10.00'), findsOneWidget);
    expect(find.text(r'$6.75'), findsOneWidget);
    expect(find.text(r'$96.74'), findsOneWidget);

    await tapAndSettle(tester, save);

    final estimate = (await app.stored()).estimates.single;
    expect(estimate.number, 'EST-${DateTime.now().year}-0001');
    expect(estimate.status, EstimateStatus.draft);
    expect(estimate.discountValue, 1000);
    expect(estimate.taxRateBp, 750);
    expect(estimate.items.single.quantityMilli, 3000);
    expect(estimate.items.single.unitPriceMinor, 3333);
  });

  testWidgets('editing keeps the number, status and fixed discount', (
    tester,
  ) async {
    await seed([
      _estimate(
        number: 'EST-2026-0007',
        status: EstimateStatus.sent,
        discountType: DiscountType.fixed,
        discountValue: 999,
      ),
    ]);
    await app.pump(tester, '/invoices/estimates/est-1/edit');

    await tapAndSettle(tester, find.byKey(const Key('save-estimate')));

    final estimate = (await app.stored()).estimates.single;
    expect(estimate.number, 'EST-2026-0007');
    expect(estimate.status, EstimateStatus.sent);
    expect(estimate.discountType, DiscountType.fixed);
    expect(estimate.discountValue, 999);
  });

  testWidgets('a draft is marked sent and then accepted', (tester) async {
    await seed([_estimate()]);
    await app.pump(tester, '/invoices/estimates/est-1');

    await tapAndSettle(tester, find.text('Mark as Sent'));
    expect((await app.stored()).estimates.single.status, EstimateStatus.sent);

    await tapAndSettle(tester, find.byKey(const Key('accept-estimate')));
    final accepted = (await app.stored()).estimates.single;
    expect(accepted.status, EstimateStatus.accepted);
    expect(accepted.acceptedAt, isNotNull);
    expect(find.text('To invoice'), findsNothing);
  });

  testWidgets('a sent estimate can be declined', (tester) async {
    await seed([_estimate(status: EstimateStatus.sent)]);
    await app.pump(tester, '/invoices/estimates/est-1');

    await tapAndSettle(tester, find.byKey(const Key('decline-estimate')));

    expect(
      (await app.stored()).estimates.single.status,
      EstimateStatus.declined,
    );
  });

  testWidgets('"To invoice" creates one draft invoice with the same amounts '
      'and cannot be repeated', (tester) async {
    await seed([_estimate(taxRateBp: 1000)]);
    await app.pump(tester, '/invoices/estimates/est-1');

    await tapAndSettle(tester, find.text('To invoice'));

    final data = await app.stored();
    final invoice = data.invoices.single;
    expect(invoice.items.single.unitPriceMinor, 3333);
    expect(invoice.taxRateBp, 1000);
    expect(
      find.text('Draft invoice ${invoice.number} created'),
      findsOneWidget,
    );
    expect(find.text('Converted to invoice ${invoice.number}'), findsOneWidget);
    expect(find.text('To invoice'), findsNothing);
  });

  testWidgets('duplicating adds a draft with the next number', (tester) async {
    final year = DateTime.now().year;
    await seed([
      _estimate(number: 'EST-$year-0004', status: EstimateStatus.declined),
    ]);
    await app.pump(tester, '/invoices/estimates/est-1');

    await tapAndSettle(tester, find.text('Duplicate'));

    final estimates = (await app.stored()).estimates;
    expect(estimates, hasLength(2));
    expect(estimates.last.number, 'EST-$year-0005');
    expect(estimates.last.status, EstimateStatus.draft);
  });

  testWidgets('deleting asks first: cancel keeps it, delete removes it', (
    tester,
  ) async {
    await seed([_estimate()]);
    await app.pump(tester, '/invoices/estimates/est-1');

    await tapAndSettle(tester, find.byTooltip('Delete'));
    await tapAndSettle(tester, find.text('Cancel'));
    expect((await app.stored()).estimates, hasLength(1));

    await tapAndSettle(tester, find.byTooltip('Delete'));
    await tapAndSettle(tester, find.widgetWithText(FilledButton, 'Delete'));
    expect((await app.stored()).estimates, isEmpty);
    expect(find.text('No estimates yet'), findsOneWidget);
  });

  testWidgets('the list filters by status, with lapsed quotes under Expired', (
    tester,
  ) async {
    await seed([
      _estimate(id: 'a', number: 'EST-2026-0001'),
      _estimate(
        id: 'b',
        number: 'EST-2026-0002',
        status: EstimateStatus.sent,
        validUntil: DateTime(2020, 1, 1),
      ),
    ]);
    await app.pump(tester, '/invoices/estimates');
    Future<void> filter(String label) =>
        tapAndSettle(tester, find.widgetWithText(InkWell, label).first);

    await filter('Sent');
    expect(find.text('No sent estimates'), findsOneWidget);

    await filter('Draft');
    expect(find.text('EST-2026-0001'), findsOneWidget);
    expect(find.text('EST-2026-0002'), findsNothing);

    await filter('Expired');
    expect(find.text('EST-2026-0002'), findsOneWidget);
    expect(find.text('EST-2026-0001'), findsNothing);
  });

  testWidgets('a negative fixed discount is not saved', (tester) async {
    await seed([
      _estimate(discountType: DiscountType.fixed, discountValue: 500),
    ]);
    await app.pump(tester, '/invoices/estimates/est-1/edit');

    await tester.enterText(fieldByLabel('Discount (USD)'), '-5');
    await tapAndSettle(tester, find.byKey(const Key('save-estimate')));

    expect(find.text('Enter a discount like 50.00'), findsOneWidget);
    expect((await app.stored()).estimates.single.discountValue, 500);
  });
}
