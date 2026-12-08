import 'package:core_crypto/core_crypto.dart';
import 'package:core_update/core_update.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledgerly/src/core/providers.dart';
import 'package:ledgerly/src/core/data/app_data.dart';
import 'package:ledgerly/src/core/storage/data_key_store.dart';
import 'package:ledgerly/src/core/storage/ledger_store.dart';
import 'package:ledgerly/src/features/dashboard/screens/dashboard_screen.dart';
import 'package:ledgerly/src/features/settings/models/business_profile.dart';
import 'package:ledgerly/src/features/settings/screens/settings_screen.dart';

import '../helpers/fakes.dart';

const _info = UpdateInfo(
  version: '9.9.9',
  notes: '',
  downloadUrl: 'https://example.com/ledgerly.apk',
  releaseUrl: 'https://example.com/release',
);

final class _FakeUpdates implements IUpdateService {
  _FakeUpdates(this.result);

  final UpdateCheck result;
  final opened = <UpdateInfo>[];

  @override
  Future<UpdateCheck> check() async => result;

  @override
  Future<bool> openDownload(UpdateInfo info) async {
    opened.add(info);
    return true;
  }
}

/// A vault holding one invoice, so the dashboard shows its stats.
Future<List<Override>> _seededVault(IUpdateService updates) async {
  final secureStorage = FakeSecureStorage();
  final file = FakeVaultFile();
  await LedgerStore(
    cipher: const CipherService(),
    keyStore: DataKeyStore(secureStorage),
    file: file,
  ).save(
    AppData(
      profile: const BusinessProfile(name: 'Ada', defaultCurrency: 'USD'),
      clients: [makeClient()],
      invoices: [makeInvoice(id: 'inv-1', number: 'INV-2026-0001')],
    ),
  );
  return [
    secureStorageProvider.overrideWithValue(secureStorage),
    vaultFileProvider.overrideWithValue(file),
    updateServiceProvider.overrideWithValue(updates),
  ];
}

Widget _app(Widget home, List<Override> overrides) => ProviderScope(
  overrides: overrides,
  child: MaterialApp(home: Scaffold(body: home)),
);

Future<List<Override>> _bare(IUpdateService updates) async => [
  secureStorageProvider.overrideWithValue(FakeSecureStorage()),
  vaultFileProvider.overrideWithValue(FakeVaultFile()),
  updateServiceProvider.overrideWithValue(updates),
];

void main() {
  group('automatic check on open', () {
    testWidgets('shows the banner only when an update is available', (
      tester,
    ) async {
      await tester.pumpWidget(
        _app(
          const DashboardScreen(),
          await _seededVault(_FakeUpdates(const UpdateAvailable(_info))),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(UpdateBanner), findsOneWidget);
      expect(find.text('Update v9.9.9 is here'), findsOneWidget);
    });

    testWidgets('shows the banner before the first invoice too', (
      tester,
    ) async {
      await tester.pumpWidget(
        _app(
          const DashboardScreen(),
          await _bare(_FakeUpdates(const UpdateAvailable(_info))),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Welcome to Ledgerly'), findsOneWidget);
      expect(find.byType(UpdateBanner), findsOneWidget);
    });

    for (final result in <UpdateCheck>[
      const UpToDate(),
      const UpdateCheckFailed('No internet connection.'),
    ]) {
      testWidgets('stays silent on ${result.runtimeType}', (tester) async {
        await tester.pumpWidget(
          _app(
            const DashboardScreen(),
            await _seededVault(_FakeUpdates(result)),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Outstanding'), findsOneWidget);
        expect(find.byType(UpdateBanner), findsNothing);
        expect(find.byType(SnackBar), findsNothing);
      });
    }

    test('provider maps only UpdateAvailable to an update', () async {
      Future<UpdateInfo?> run(UpdateCheck r) async {
        final c = ProviderContainer(
          overrides: [
            secureStorageProvider.overrideWithValue(FakeSecureStorage()),
            updateServiceProvider.overrideWithValue(_FakeUpdates(r)),
          ],
        );
        addTearDown(c.dispose);
        return c.read(updateCheckProvider.future);
      }

      expect(await run(const UpdateAvailable(_info)), _info);
      expect(await run(const UpToDate()), isNull);
      expect(await run(const UpdateCheckFailed('x')), isNull);
    });
  });

  group('Check now', () {
    Future<void> tapCheckNow(WidgetTester tester, UpdateCheck result) async {
      await tester.pumpWidget(
        _app(const UpdateCheckTile(), await _bare(_FakeUpdates(result))),
      );
      await tester.tap(find.text('Check now'));
      await tester.pump();
      await tester.pump();
    }

    testWidgets('says the app is up to date', (tester) async {
      await tapCheckNow(tester, const UpToDate());
      expect(find.text("You're on the latest version."), findsOneWidget);
    });

    testWidgets('shows why the check failed', (tester) async {
      await tapCheckNow(
        tester,
        const UpdateCheckFailed('No internet connection.'),
      );
      expect(
        find.text("Couldn't check for updates. No internet connection."),
        findsOneWidget,
      );
      expect(find.text('Update'), findsNothing);
    });

    testWidgets('offers to install an available update', (tester) async {
      final updates = _FakeUpdates(const UpdateAvailable(_info));
      await tester.pumpWidget(
        _app(const UpdateCheckTile(), await _bare(updates)),
      );
      await tester.tap(find.text('Check now'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Version 9.9.9 is available.'), findsOneWidget);
      await tester.tap(find.text('Update'));
      expect(updates.opened, [_info]);
    });
  });
}
