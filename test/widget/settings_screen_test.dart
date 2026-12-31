import 'package:core_theme/core_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledgerly/src/core/data/app_data.dart';
import 'package:ledgerly/src/core/providers.dart';
import 'package:ledgerly/src/features/settings/models/business_profile.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/app_harness.dart';
import '../helpers/fakes.dart';

void main() {
  late AppHarness app;

  setUp(() {
    app = AppHarness();
    SharedPreferences.setMockInitialValues(const {});
  });

  Future<void> open(WidgetTester tester) async {
    await app.seed(
      AppData(
        profile: const BusinessProfile(
          businessName: 'Ada Studio',
          defaultTaxRateBp: 500,
        ),
        clients: [makeClient()],
      ),
    );
    await app.pump(
      tester,
      '/settings',
      overrides: [
        appearanceProvider.overrideWithValue(await AppearanceController.load()),
      ],
    );
  }

  Future<void> save(WidgetTester tester) =>
      tapAndSettle(tester, find.text('Save settings'));

  testWidgets('saved tax rate, currency and prefix apply to the next invoice', (
    tester,
  ) async {
    await open(tester);

    await tester.enterText(fieldByLabel('Default tax rate (%)'), '7.25');
    await tester.enterText(fieldByLabel('Invoice prefix'), ' ADA ');
    await tapAndSettle(tester, find.byKey(const Key('default-currency')));
    await tapAndSettle(tester, find.text('GBP (£)').last);
    await save(tester);

    final profile = (await app.stored()).profile;
    expect(profile.defaultTaxRateBp, 725);
    expect(profile.invoicePrefix, 'ADA');
    expect(profile.defaultCurrency, 'GBP');
    expect(profile.businessName, 'Ada Studio');

    await app.go(tester, '/invoices/new?clientId=client-1');
    await addLineItem(tester, description: 'Work', quantity: '1', price: '100');
    await tapAndSettle(tester, find.byKey(const Key('save-invoice')));

    final invoice = (await app.stored()).invoices.single;
    expect(invoice.number, 'ADA-${DateTime.now().year}-0001');
    expect(invoice.currency, 'GBP');
    expect(invoice.taxRateBp, 725);
  });

  testWidgets('a negative tax rate is refused and nothing is saved', (
    tester,
  ) async {
    await open(tester);

    await tester.enterText(fieldByLabel('Default tax rate (%)'), '-3');
    await save(tester);

    expect(find.text('Enter a rate like 7.5'), findsOneWidget);
    expect((await app.stored()).profile.defaultTaxRateBp, 500);
  });

  testWidgets('a blank prefix is saved as INV', (tester) async {
    await open(tester);

    await tester.enterText(fieldByLabel('Invoice prefix'), '  ');
    await save(tester);

    expect((await app.stored()).profile.invoicePrefix, 'INV');
  });
}
