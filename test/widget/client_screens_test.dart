import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledgerly/src/core/data/app_data.dart';
import 'package:ledgerly/src/features/invoices/models/invoice.dart';
import 'package:ledgerly/src/features/recurring/models/recurring_template.dart';

import '../helpers/app_harness.dart';
import '../helpers/fakes.dart';

void main() {
  late AppHarness app;

  setUp(() => app = AppHarness());

  testWidgets('a new client needs a name and is stored trimmed', (
    tester,
  ) async {
    await app.pump(tester, '/clients/new');

    await tapAndSettle(tester, find.text('Add Client'));
    expect(find.text('Name is required'), findsOneWidget);

    await tester.enterText(fieldByLabel('Name'), '  Grace Hopper ');
    await tester.enterText(fieldByLabel('Email'), 'grace@example.com');
    await tapAndSettle(tester, find.text('Add Client'));

    final client = (await app.stored()).clients.single;
    expect(client.name, 'Grace Hopper');
    expect(client.email, 'grace@example.com');
    expect(find.text('Grace Hopper'), findsOneWidget);
  });

  testWidgets('editing a client keeps their invoices attached', (tester) async {
    await app.seed(AppData(clients: [makeClient()], invoices: [makeInvoice()]));
    await app.pump(tester, '/clients/client-1');
    await tapAndSettle(tester, find.byTooltip('Edit'));

    await tester.enterText(fieldByLabel('Company'), 'Difference Ltd');
    await tapAndSettle(tester, find.text('Save Changes'));

    final data = await app.stored();
    expect(data.clients.single.id, 'client-1');
    expect(data.clients.single.company, 'Difference Ltd');
    expect(data.clients.single.name, 'Ada Lovelace');
    expect(data.invoices.single.clientId, 'client-1');
  });

  testWidgets('billed and outstanding totals stay separate per currency, and '
      'drafts and paid invoices are not outstanding', (tester) async {
    await app.seed(
      AppData(
        clients: [makeClient()],
        invoices: [
          makeInvoice(
            id: 'a',
            status: InvoiceStatus.sent,
            payments: [makePayment(amountMinor: 2500)],
          ),
          makeInvoice(id: 'b', status: InvoiceStatus.paid),
          makeInvoice(id: 'c'),
          makeInvoice(id: 'd', currency: 'EUR', status: InvoiceStatus.sent),
        ],
      ),
    );
    await app.pump(tester, '/clients/client-1');

    // USD billed 3 × 100.00; outstanding 100.00 − 25.00. EUR 100.00 each.
    expect(amount(r'$ 300.00'), findsOneWidget);
    expect(amount(r'$ 75.00'), findsOneWidget);
    // The euro figure appears as billed, as outstanding and on its own row.
    expect(amount('€ 100.00'), findsNWidgets(3));
  });

  testWidgets('deleting a client asks first and takes only their invoices', (
    tester,
  ) async {
    await app.seed(
      AppData(
        clients: [
          makeClient(),
          makeClient(id: 'client-2', name: 'Grace Hopper'),
        ],
        invoices: [
          makeInvoice(id: 'a'),
          makeInvoice(id: 'b', clientId: 'client-2'),
        ],
      ),
    );
    await app.pump(tester, '/clients/client-1');

    await tapAndSettle(tester, find.byTooltip('Delete'));
    expect(
      find.text(
        'This will remove Ada Lovelace and their 1 invoice(s). '
        'This cannot be undone.',
      ),
      findsOneWidget,
    );
    await tapAndSettle(tester, find.text('Cancel'));
    expect((await app.stored()).clients, hasLength(2));

    await tapAndSettle(tester, find.byTooltip('Delete'));
    await tapAndSettle(tester, find.text('Delete'));

    final data = await app.stored();
    expect(data.clients.single.id, 'client-2');
    expect(data.invoices.single.id, 'b');
    expect(find.text('Grace Hopper'), findsOneWidget);
  });

  testWidgets('the list searches by company', (tester) async {
    await app.seed(
      AppData(
        clients: [
          makeClient(),
          makeClient(id: 'client-2', name: 'Grace', company: 'Navy'),
        ],
      ),
    );
    await app.pump(tester, '/clients');

    await tester.enterText(find.byType(TextField), 'navy');
    await tester.pumpAndSettle();

    expect(find.text('Grace'), findsOneWidget);
    expect(find.text('Ada Lovelace'), findsNothing);
  });

  testWidgets('deleting a client says it takes their schedules, and does', (
    tester,
  ) async {
    RecurringTemplate schedule(String id, String clientId) => RecurringTemplate(
      id: id,
      clientId: clientId,
      currency: 'USD',
      frequency: RecurrenceFrequency.monthly,
      startDate: DateTime(2099, 1, 1),
      nextRunDate: DateTime(2099, 1, 1),
      createdAt: DateTime(2026, 1, 1),
    );
    await app.seed(
      AppData(
        clients: [
          makeClient(),
          makeClient(id: 'client-2'),
        ],
        invoices: [makeInvoice()],
        recurringTemplates: [
          schedule('a', 'client-1'),
          schedule('b', 'client-2'),
        ],
      ),
    );
    await app.pump(tester, '/clients/client-1');

    await tapAndSettle(tester, find.byTooltip('Delete'));
    expect(
      find.text(
        'This will remove Ada Lovelace and their 1 invoice(s) and '
        '1 recurring schedule(s). This cannot be undone.',
      ),
      findsOneWidget,
    );
    await tapAndSettle(tester, find.text('Delete'));

    expect((await app.stored()).recurringTemplates.single.id, 'b');
  });
}
