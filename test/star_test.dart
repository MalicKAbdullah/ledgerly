import 'package:core_crypto/core_crypto.dart';
import 'package:core_lock/core_lock.dart';
import 'package:core_star/core_star.dart';
import 'package:core_theme/core_theme.dart';
import 'package:core_update/core_update.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledgerly/src/core/data/app_data.dart';
import 'package:ledgerly/src/core/providers.dart';
import 'package:ledgerly/src/core/storage/data_key_store.dart';
import 'package:ledgerly/src/core/storage/ledger_store.dart';
import 'package:ledgerly/src/core/store_build.dart';
import 'package:ledgerly/src/features/dashboard/screens/dashboard_screen.dart';
import 'package:ledgerly/src/features/dashboard/star_ready_provider.dart';
import 'package:ledgerly/src/features/invoices/models/invoice.dart';
import 'package:ledgerly/src/features/settings/screens/settings_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers/fakes.dart';

const _title = 'Ledgerly is free, with no ads or tracking.';

final _now = DateTime(2026, 7, 1, 9);

class _Updates implements IUpdateService {
  _Updates(this.result);
  final UpdateCheck result;
  @override
  Future<UpdateCheck> check() async => result;
  @override
  Future<bool> openDownload(UpdateInfo info) async => true;
}

class _MemoryStarStore implements StarStore {
  String? value;
  @override
  Future<String?> read() async => value;
  @override
  Future<void> write(String value) async => this.value = value;
}

const _update = UpdateAvailable(
  UpdateInfo(
    version: '9.9.9',
    notes: '',
    downloadUrl: 'https://example.test/app.apk',
    releaseUrl: 'https://example.test/release',
  ),
);

Invoice _invoice(InvoiceStatus status, {DateTime? dueDate}) => makeInvoice(
  status: status,
  dueDate: dueDate ?? _now.add(const Duration(days: 10)),
  paidAt: status == InvoiceStatus.paid ? _now : null,
);

void main() {
  late List<Uri> opened;
  late UpdateCheck update;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    opened = [];
    update = const UpToDate();
  });

  Future<ProviderContainer> start(
    WidgetTester tester, {
    required List<Invoice> invoices,
    Widget home = const DashboardScreen(),
  }) async {
    tester.view.devicePixelRatio = 1;
    // Wide because the test font draws every glyph a full em wide, and tall so
    // that every row is built.
    tester.view.physicalSize = const Size(800, 4000);
    addTearDown(tester.view.reset);
    final storage = FakeSecureStorage();
    final file = FakeVaultFile();
    await LedgerStore(
      cipher: const CipherService(),
      keyStore: DataKeyStore(storage),
      file: file,
    ).save(AppData(clients: [makeClient()], invoices: invoices));
    final appearance = await AppearanceController.load();
    final container = ProviderContainer(
      overrides: [
        secureStorageProvider.overrideWithValue(storage),
        vaultFileProvider.overrideWithValue(file),
        clockProvider.overrideWithValue(FakeClock(_now)),
        updateServiceProvider.overrideWithValue(_Updates(update)),
        appearanceProvider.overrideWithValue(appearance),
        deviceAuthProvider.overrideWithValue(const UnavailableDeviceAuth()),
        starPromptProvider.overrideWith(
          (ref) => StarPrompt(
            const StarProject(
              appName: 'Ledgerly',
              owner: 'MalicKAbdullah',
              repo: 'ledgerly',
            ),
            store: _MemoryStarStore(),
            installTime: () async => DateTime(2000),
            launch: (link) async {
              opened.add(link);
              return true;
            },
          ),
        ),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(home: home),
      ),
    );
    await tester.pumpAndSettle();
    return container;
  }

  group('ready for the star card', () {
    for (final status in [InvoiceStatus.sent, InvoiceStatus.paid]) {
      testWidgets('with a ${status.name} invoice', (tester) async {
        final container = await start(tester, invoices: [_invoice(status)]);
        expect(container.read(starReadyProvider), isTrue);
        expect(find.text(_title), findsOneWidget);
      });
    }

    testWidgets('not before the first invoice', (tester) async {
      final container = await start(tester, invoices: []);
      expect(container.read(starReadyProvider), isFalse);
      expect(find.text(_title), findsNothing);
    });

    testWidgets('not with drafts alone', (tester) async {
      final container = await start(
        tester,
        invoices: [_invoice(InvoiceStatus.draft)],
      );
      expect(container.read(starReadyProvider), isFalse);
      expect(find.text(_title), findsNothing);
    });

    testWidgets('not while an invoice is overdue', (tester) async {
      final container = await start(
        tester,
        invoices: [
          _invoice(
            InvoiceStatus.sent,
            dueDate: _now.subtract(const Duration(days: 1)),
          ),
        ],
      );
      expect(container.read(starReadyProvider), isFalse);
      expect(find.text(_title), findsNothing);
    });

    testWidgets('not beside the update banner', (tester) async {
      update = _update;
      await start(tester, invoices: [_invoice(InvoiceStatus.sent)]);
      // The test font draws every glyph a full em wide, which overflows the
      // shared banner's button row.
      tester.takeException();
      // A store build has no banner to yield to.
      expect(find.text(_title), kStoreBuild ? findsOneWidget : findsNothing);
      if (!kStoreBuild) {
        await tester.tap(find.text('Remind later'));
        await tester.pumpAndSettle();
        expect(find.text(_title), findsOneWidget);
      }
    });
  });

  testWidgets('Settings has the row, opening this repository', (tester) async {
    await start(tester, invoices: [], home: const SettingsScreen());
    await tester.tap(find.text('Star on GitHub'));
    await tester.pumpAndSettle();
    expect(opened, [Uri.parse('https://github.com/MalicKAbdullah/ledgerly')]);
  });
}
