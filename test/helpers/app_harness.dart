import 'package:core_crypto/core_crypto.dart';
import 'package:core_lock/core_lock.dart';
import 'package:core_ui/core_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:ledgerly/src/core/clock.dart';
import 'package:ledgerly/src/core/data/app_data.dart';
import 'package:ledgerly/src/core/providers.dart';
import 'package:ledgerly/src/core/router.dart';
import 'package:ledgerly/src/core/storage/data_key_store.dart';
import 'package:ledgerly/src/core/storage/ledger_store.dart';

import 'fakes.dart';

/// The app's real router and providers over an in-memory encrypted vault.
final class AppHarness {
  final FakeSecureStorage secureStorage = FakeSecureStorage();
  final FakeVaultFile file = FakeVaultFile();
  late final GoRouter router;

  LedgerStore get _store => LedgerStore(
    cipher: const CipherService(),
    keyStore: DataKeyStore(secureStorage),
    file: file,
  );

  Future<void> seed(AppData data) => _store.save(data);

  /// What a fresh launch would read back from the vault.
  Future<AppData> stored() => _store.load();

  /// The app's providers over this vault without a UI, on [clock].
  ProviderContainer container(Clock clock) => ProviderContainer(
    overrides: [
      secureStorageProvider.overrideWithValue(secureStorage),
      vaultFileProvider.overrideWithValue(file),
      clockProvider.overrideWithValue(clock),
    ],
  );

  Future<void> pump(
    WidgetTester tester,
    String location, {
    List<Override> overrides = const [],
  }) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final container = ProviderContainer(
      overrides: [
        secureStorageProvider.overrideWithValue(secureStorage),
        vaultFileProvider.overrideWithValue(file),
        // No biometrics, as on the Settings screen of a device without any.
        deviceAuthProvider.overrideWithValue(const UnavailableDeviceAuth()),
        ...overrides,
      ],
    );
    addTearDown(container.dispose);
    router = container.read(routerProvider);
    router.go(location);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> go(WidgetTester tester, String location) async {
    router.go(location);
    await tester.pumpAndSettle();
  }
}

/// The editable field inside a keyed or labelled form widget.
Finder fieldByKey(String key) =>
    find.descendant(of: find.byKey(Key(key)), matching: find.byType(TextField));

Finder fieldByLabel(String label) => find.descendant(
  of: find.ancestor(
    of: find.text(label),
    matching: find.byWidgetPredicate(
      (w) => w is VaultTextField || w is AppTextField,
    ),
  ),
  matching: find.byType(TextField),
);

Future<void> tapAndSettle(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> addLineItem(
  WidgetTester tester, {
  required String description,
  required String quantity,
  required String price,
}) async {
  await tapAndSettle(tester, find.byKey(const Key('add-line-item')));
  await tester.enterText(fieldByKey('item-description'), description);
  await tester.enterText(fieldByKey('item-quantity'), quantity);
  await tester.enterText(fieldByKey('item-price'), price);
  await tapAndSettle(tester, find.byKey(const Key('item-submit')));
}

/// A figure drawn by `AmountText`, written here as `$ 1,234.56`. The widget
/// splits it into spans, with a thin space after the symbol.
Finder amount(String text) =>
    find.text(text.replaceFirst(' ', '\u2009'), findRichText: true);
