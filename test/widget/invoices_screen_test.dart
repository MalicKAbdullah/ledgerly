import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledgerly/src/core/data/app_data.dart';
import 'package:ledgerly/src/features/invoices/models/invoice.dart';

import '../helpers/app_harness.dart';
import '../helpers/fakes.dart';

void main() {
  late AppHarness app;
  final year = DateTime.now().year;

  setUp(() => app = AppHarness());

  Future<void> open(WidgetTester tester, List<Invoice> invoices) async {
    await app.seed(
      AppData(
        clients: [
          makeClient(),
          makeClient(id: 'client-2', name: 'Grace Hopper'),
        ],
        invoices: invoices,
      ),
    );
    await app.pump(tester, '/invoices');
  }

  Invoice draft() => makeInvoice(id: 'd', number: 'INV-$year-0001');
  Invoice sent() => makeInvoice(
    id: 's',
    number: 'INV-$year-0002',
    clientId: 'client-2',
    status: InvoiceStatus.sent,
    dueDate: DateTime(2099, 1, 1),
  );
  Invoice late() => makeInvoice(
    id: 'o',
    number: 'INV-$year-0003',
    status: InvoiceStatus.sent,
    dueDate: DateTime(2020, 1, 1),
  );
  Invoice paid() => makeInvoice(
    id: 'p',
    number: 'INV-$year-0004',
    status: InvoiceStatus.paid,
  );

  testWidgets('each filter lists only its own invoices', (tester) async {
    await open(tester, [draft(), sent(), late(), paid()]);

    for (final (label, sequence) in [
      ('Draft', 1),
      ('Sent', 2),
      ('Overdue', 3),
      ('Paid', 4),
    ]) {
      await tapAndSettle(tester, find.widgetWithText(InkWell, label).first);
      for (var i = 1; i <= 4; i++) {
        expect(
          find.text('INV-$year-000$i'),
          i == sequence ? findsOneWidget : findsNothing,
          reason: '$label filter, invoice $i',
        );
      }
    }
  });

  testWidgets('search matches the client name or the number', (tester) async {
    await open(tester, [draft(), sent()]);
    final search = find.byType(TextField);

    await tester.enterText(search, 'grace');
    await tester.pumpAndSettle();
    expect(find.text('INV-$year-0002'), findsOneWidget);
    expect(find.text('INV-$year-0001'), findsNothing);

    await tester.enterText(search, '0001');
    await tester.pumpAndSettle();
    expect(find.text('INV-$year-0001'), findsOneWidget);
    expect(find.text('INV-$year-0002'), findsNothing);

    await tester.enterText(search, 'nobody');
    await tester.pumpAndSettle();
    expect(find.text('No invoices match "nobody".'), findsOneWidget);
  });

  testWidgets('swiping an unpaid invoice marks it paid', (tester) async {
    await open(tester, [sent()]);

    await tester.drag(find.text('INV-$year-0002'), const Offset(600, 0));
    await tester.pumpAndSettle();

    final invoice = (await app.stored()).invoices.single;
    expect(invoice.status, InvoiceStatus.paid);
    expect(invoice.paidAt, isNotNull);
    expect(find.text('INV-$year-0002 marked as paid'), findsOneWidget);
  });

  Future<void> menu(WidgetTester tester, String action) async {
    await tapAndSettle(tester, find.byIcon(Icons.more_vert));
    await tapAndSettle(tester, find.text(action));
  }

  testWidgets('the row menu marks a draft as sent', (tester) async {
    await open(tester, [draft()]);
    await menu(tester, 'Mark as sent');

    final invoice = (await app.stored()).invoices.single;
    expect(invoice.status, InvoiceStatus.sent);
    expect(invoice.sentAt, isNotNull);
  });

  testWidgets('duplicating gives an unpaid draft with the next number, issued '
      'today with the same payment term', (tester) async {
    await open(tester, [
      makeInvoice(
        id: 'p',
        number: 'INV-$year-0009',
        status: InvoiceStatus.paid,
        issueDate: DateTime(2026, 1, 5),
        dueDate: DateTime(2026, 1, 12),
        payments: [makePayment(amountMinor: 10000)],
      ),
    ]);
    await menu(tester, 'Duplicate');

    final copy = (await app.stored()).invoices.last;
    final now = DateTime.now();
    expect(copy.number, 'INV-$year-0010');
    expect(copy.status, InvoiceStatus.draft);
    expect(copy.payments, isEmpty);
    expect(copy.issueDate, DateTime(now.year, now.month, now.day));
    expect(copy.dueDate, DateTime(now.year, now.month, now.day + 7));
    expect(copy.items.single.unitPriceMinor, 10000);
  });

  testWidgets('deleting from the row menu removes only that invoice', (
    tester,
  ) async {
    await open(tester, [draft(), paid()]);

    await tapAndSettle(tester, find.byIcon(Icons.more_vert).first);
    await tapAndSettle(tester, find.text('Delete'));

    expect((await app.stored()).invoices, hasLength(1));
  });
}
