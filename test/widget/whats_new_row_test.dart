import 'package:core_lock/core_lock.dart';
import 'package:core_theme/core_theme.dart';
import 'package:core_update/core_update.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledgerly/src/core/providers.dart';
import 'package:ledgerly/src/core/store_build.dart';
import 'package:ledgerly/src/features/settings/screens/settings_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/fakes.dart';

/// Run plain, and with `--dart-define=OFFLYNE_STORE=fdroid`.
void main() {
  testWidgets("Settings opens What's new, above the update check", (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(800, 4000);
    addTearDown(tester.view.reset);
    final appearance = await AppearanceController.load();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          secureStorageProvider.overrideWithValue(FakeSecureStorage()),
          vaultFileProvider.overrideWithValue(FakeVaultFile()),
          appearanceProvider.overrideWithValue(appearance),
          deviceAuthProvider.overrideWithValue(const UnavailableDeviceAuth()),
        ],
        child: const MaterialApp(home: SettingsScreen()),
      ),
    );
    await tester.pumpAndSettle();

    final row = find.text("What's new");
    expect(find.text('Changes in each version'), findsOneWidget);
    if (!kStoreBuild) {
      expect(
        tester.getTopLeft(row).dy,
        lessThan(tester.getTopLeft(find.text('Check on open')).dy),
      );
    }

    await tester.tap(row);
    await tester.pumpAndSettle();
    expect(find.byType(WhatsNewScreen), findsOneWidget);
    expect(find.text('Version 1.14.1'), findsOneWidget);
    expect(find.text('Long lists scroll more smoothly.'), findsOneWidget);
  });
}
