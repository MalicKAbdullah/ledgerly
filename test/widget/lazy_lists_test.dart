import 'package:flutter_test/flutter_test.dart';
import 'package:ledgerly/src/core/data/app_data.dart';
import 'package:ledgerly/src/features/estimates/models/estimate.dart';
import 'package:ledgerly/src/features/estimates/widgets/estimate_widgets.dart';
import 'package:ledgerly/src/features/invoices/widgets/invoice_tile.dart';
import 'package:core_ui/core_ui.dart';

import '../helpers/app_harness.dart';
import '../helpers/fakes.dart';

void main() {
  const count = 500;

  for (final (location, row) in [
    ('/invoices', find.byType(InvoiceTile)),
    ('/invoices/estimates', find.byType(EstimateTile)),
    ('/clients', find.byType(AppListRow)),
  ]) {
    testWidgets('$location builds only the rows in view', (tester) async {
      final app = AppHarness();
      await app.seed(
        AppData(
          clients: [
            for (var i = 0; i < count; i++)
              makeClient(id: 'c$i', name: 'Client $i'),
          ],
          invoices: [
            for (var i = 0; i < count; i++)
              makeInvoice(id: 'i$i', clientId: 'c$i'),
          ],
          estimates: [
            for (var i = 0; i < count; i++)
              Estimate(
                id: 'e$i',
                number: 'EST-2026-$i',
                clientId: 'c$i',
                currency: 'USD',
                issueDate: DateTime(2026, 6, 1),
                validUntil: DateTime(2099, 1, 1),
                createdAt: DateTime(2026, 6, 1),
              ),
          ],
        ),
      );
      await app.pump(tester, location);

      // The test view is 2400 high, so a few dozen rows fit.
      expect(row.evaluate().length, inInclusiveRange(1, 60));
    });
  }
}
