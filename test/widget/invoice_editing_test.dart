import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledgerly/src/core/data/app_data.dart';
import 'package:ledgerly/src/features/invoices/models/invoice.dart';
import 'package:ledgerly/src/features/settings/models/business_profile.dart';

import '../helpers/app_harness.dart';
import '../helpers/fakes.dart';

void main() {
  late AppHarness app;

  setUp(() => app = AppHarness());

  testWidgets('saving an edit keeps the number, status, payments, dates and '
      'estimate link', (tester) async {
    final original = Invoice(
      id: 'inv-1',
      number: 'INV-2025-0042',
      clientId: 'client-1',
      currency: 'USD',
      issueDate: DateTime(2025, 3, 1),
      dueDate: DateTime(2025, 3, 20),
      items: const [
        LineItem(
          id: 'i1',
          description: 'Build',
          quantityMilli: 1000,
          unitPriceMinor: 90000,
        ),
      ],
      taxRateBp: 750,
      discountType: DiscountType.fixed,
      discountValue: 1250,
      status: InvoiceStatus.sent,
      payments: [makePayment(amountMinor: 30000)],
      createdAt: DateTime(2025, 3, 1),
      sentAt: DateTime(2025, 3, 2),
      estimateId: 'est-9',
    );
    await app.seed(AppData(clients: [makeClient()], invoices: [original]));
    await app.pump(tester, '/invoices/inv-1/edit');

    await tapAndSettle(tester, find.text('Build'));
    await tester.enterText(fieldByKey('item-price'), '1000');
    await tapAndSettle(tester, find.byKey(const Key('item-submit')));
    // 1000.00 less 12.50 = 987.50; 7.5% = 74.06; total 1061.56.
    expect(find.text(r'$1,061.56'), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const Key('save-invoice')));

    final saved = (await app.stored()).invoices.single;
    expect(saved.number, 'INV-2025-0042');
    expect(saved.status, InvoiceStatus.sent);
    expect(saved.payments.single.amountMinor, 30000);
    expect(saved.issueDate, DateTime(2025, 3, 1));
    expect(saved.dueDate, DateTime(2025, 3, 20));
    expect(saved.sentAt, DateTime(2025, 3, 2));
    expect(saved.estimateId, 'est-9');
    expect(saved.discountValue, 1250);
    expect(saved.taxRateBp, 750);
    expect(saved.items.single.unitPriceMinor, 100000);
  });

  for (final (currency, price, minor) in [
    ('JPY', '1500', 1500),
    ('KWD', '1.5', 1500),
  ]) {
    testWidgets('a $currency price is stored in that currency\'s minor units', (
      tester,
    ) async {
      await app.seed(
        AppData(
          profile: BusinessProfile(defaultCurrency: currency),
          clients: [makeClient()],
        ),
      );
      await app.pump(tester, '/invoices/new?clientId=client-1');

      await addLineItem(
        tester,
        description: 'Work',
        quantity: '1',
        price: price,
      );
      await tapAndSettle(tester, find.byKey(const Key('save-invoice')));

      final saved = (await app.stored()).invoices.single;
      expect(saved.currency, currency);
      expect(saved.items.single.unitPriceMinor, minor);
    });
  }

  testWidgets('currency is locked while there are lines and unlocks when the '
      'last one is removed', (tester) async {
    await app.seed(AppData(clients: [makeClient()]));
    await app.pump(tester, '/invoices/new');
    const locked = 'Remove line items to change currency.';

    await addLineItem(tester, description: 'Work', quantity: '1', price: '5');
    expect(find.text(locked), findsOneWidget);

    await tapAndSettle(tester, find.byTooltip('Remove item'));
    expect(find.text(locked), findsNothing);
    expect(find.text('Work'), findsNothing);
  });

  testWidgets('new invoices start with the default tax rate and continue the '
      'number sequence under the chosen prefix', (tester) async {
    final year = DateTime.now().year;
    await app.seed(
      AppData(
        profile: const BusinessProfile(
          invoicePrefix: 'AL',
          defaultTaxRateBp: 1900,
        ),
        clients: [makeClient()],
        invoices: [makeInvoice(number: 'AL-$year-0007')],
      ),
    );
    await app.pump(tester, '/invoices/new?clientId=client-1');

    await addLineItem(tester, description: 'Work', quantity: '1', price: '10');
    await tapAndSettle(tester, find.byKey(const Key('save-invoice')));

    final saved = (await app.stored()).invoices.last;
    expect(saved.number, 'AL-$year-0008');
    expect(saved.taxRateBp, 1900);
  });

  testWidgets('a part payment is stored and lowers the balance', (
    tester,
  ) async {
    await app.seed(
      AppData(
        clients: [makeClient()],
        invoices: [makeInvoice(status: InvoiceStatus.sent)],
      ),
    );
    await app.pump(tester, '/invoices/inv-1');

    await tapAndSettle(tester, find.text('Payment'));
    await tester.enterText(fieldByKey('payment-amount'), '33.45');
    await tapAndSettle(tester, find.byKey(const Key('payment-submit')));

    final saved = (await app.stored()).invoices.single;
    expect(saved.payments.single.amountMinor, 3345);
    expect(saved.status, InvoiceStatus.sent);
    expect(find.text(r'$66.55'), findsOneWidget);
    expect(find.text('Payment recorded'), findsOneWidget);
  });

  testWidgets('removing a payment asks first, then reopens a settled invoice', (
    tester,
  ) async {
    await app.seed(
      AppData(
        clients: [makeClient()],
        invoices: [
          makeInvoice(
            status: InvoiceStatus.paid,
            paidAt: DateTime(2026, 6, 10),
            payments: [makePayment(amountMinor: 10000)],
          ),
        ],
      ),
    );
    await app.pump(tester, '/invoices/inv-1');
    final row = find.text('Bank transfer');

    await tester.longPress(row);
    await tester.pumpAndSettle();
    await tapAndSettle(tester, find.text('Cancel'));
    expect((await app.stored()).invoices.single.payments, hasLength(1));

    await tester.longPress(row);
    await tester.pumpAndSettle();
    await tapAndSettle(tester, find.text('Remove'));

    final saved = (await app.stored()).invoices.single;
    expect(saved.payments, isEmpty);
    expect(saved.status, InvoiceStatus.sent);
    expect(saved.paidAt, isNull);
  });

  Future<Invoice> editPrice(
    WidgetTester tester,
    Invoice invoice,
    String price,
  ) async {
    await app.seed(AppData(clients: [makeClient()], invoices: [invoice]));
    await app.pump(tester, '/invoices/inv-1/edit');
    await tapAndSettle(tester, find.text('Design work'));
    await tester.enterText(fieldByKey('item-price'), price);
    await tapAndSettle(tester, find.byKey(const Key('item-submit')));
    await tapAndSettle(tester, find.byKey(const Key('save-invoice')));
    return (await app.stored()).invoices.single;
  }

  testWidgets('a sent invoice edited below what was paid is paid', (
    tester,
  ) async {
    final saved = await editPrice(
      tester,
      makeInvoice(
        status: InvoiceStatus.sent,
        payments: [makePayment(amountMinor: 5000)],
      ),
      '40',
    );

    expect(saved.status, InvoiceStatus.paid);
    expect(saved.paidAt, DateTime(2026, 6, 10));
  });

  testWidgets('a paid invoice edited upward is sent again', (tester) async {
    final saved = await editPrice(
      tester,
      makeInvoice(
        status: InvoiceStatus.paid,
        paidAt: DateTime(2026, 6, 10),
        payments: [makePayment(amountMinor: 10000)],
      ),
      '150',
    );

    expect(saved.status, InvoiceStatus.sent);
    expect(saved.paidAt, isNull);
  });

  testWidgets('an invoice marked paid by hand stays paid when its total does '
      'not grow', (tester) async {
    final saved = await editPrice(
      tester,
      makeInvoice(status: InvoiceStatus.paid),
      '90',
    );

    expect(saved.status, InvoiceStatus.paid);
  });

  testWidgets('a malformed tax is not saved as zero', (tester) async {
    await app.seed(
      AppData(clients: [makeClient()], invoices: [makeInvoice(taxRateBp: 750)]),
    );
    await app.pump(tester, '/invoices/inv-1/edit');

    await tester.enterText(fieldByLabel('Tax rate (%)'), '7.5.');
    await tapAndSettle(tester, find.byKey(const Key('save-invoice')));

    expect(find.text('Enter a tax rate like 7.5'), findsOneWidget);
    expect((await app.stored()).invoices.single.taxRateBp, 750);
  });

  testWidgets('an invoice of a deleted client can be edited and keeps its '
      'client id', (tester) async {
    await app.seed(
      AppData(
        clients: [makeClient(id: 'other')],
        invoices: [makeInvoice()],
      ),
    );
    await app.pump(tester, '/invoices/inv-1/edit');

    expect(find.text('Deleted client'), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const Key('save-invoice')));

    expect((await app.stored()).invoices.single.clientId, 'client-1');
  });
}
