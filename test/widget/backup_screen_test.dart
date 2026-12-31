import 'dart:io';

import 'package:core_crypto/core_crypto.dart';
import 'package:core_theme/core_theme.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledgerly/src/core/data/app_data.dart';
import 'package:ledgerly/src/core/providers.dart';
import 'package:ledgerly/src/features/backup/services/backup_service.dart';
import 'package:ledgerly/src/features/invoices/models/invoice.dart';
import 'package:ledgerly/src/features/settings/models/business_profile.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/app_harness.dart';
import '../helpers/fakes.dart';

const _pickedPath = '/picked/ledger.lybackup';

/// Files held in memory, so reads and writes finish inside the test's fake
/// clock.
final class _Disk extends IOOverrides {
  final Map<String, String> files = <String, String>{};

  @override
  File createFile(String path) => _MemoryFile(this, path);
}

final class _MemoryFile implements File {
  _MemoryFile(this.disk, this.path);

  final _Disk disk;

  @override
  final String path;

  @override
  Future<String> readAsString({Object? encoding}) async => disk.files[path]!;

  @override
  dynamic noSuchMethod(Invocation invocation) {
    if (invocation.memberName == #writeAsString) {
      disk.files[path] = invocation.positionalArguments.first as String;
      return Future<File>.value(this);
    }
    if (invocation.memberName == #delete) {
      disk.files.remove(path);
      return Future<FileSystemEntity>.value(this);
    }
    return super.noSuchMethod(invocation);
  }
}

final class _Picker extends FilePicker {
  @override
  Future<FilePickerResult?> pickFiles({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    bool allowCompression = false,
    int compressionQuality = 0,
    bool allowMultiple = false,
    bool withData = false,
    bool withReadStream = false,
    bool lockParentWindow = false,
    bool readSequential = false,
  }) async => FilePickerResult([
    PlatformFile(path: _pickedPath, name: 'ledger.lybackup', size: 1),
  ]);
}

void main() {
  late AppHarness app;
  late _Disk disk;

  final backups = BackupService(
    keyDerivation: FakeKeyDerivation(),
    cipher: const CipherService(),
    appVersion: () async => '1.0.0',
    clock: FakeClock(),
  );

  final onDevice = AppData(
    profile: const BusinessProfile(businessName: 'This phone'),
    clients: [makeClient(id: 'here', name: 'Here')],
    invoices: [makeInvoice(id: 'mine', clientId: 'here')],
  );
  final inBackup = AppData(
    profile: const BusinessProfile(businessName: 'Old phone'),
    clients: [makeClient(id: 'there', name: 'There')],
    invoices: [
      makeInvoice(
        id: 'theirs',
        number: 'INV-2026-0002',
        clientId: 'there',
        status: InvoiceStatus.sent,
        payments: [makePayment(amountMinor: 1234)],
      ),
    ],
  );

  setUp(() {
    app = AppHarness();
    disk = _Disk();
    IOOverrides.global = disk;
    FilePicker.platform = _Picker();
  });

  tearDown(() => IOOverrides.global = null);

  Future<void> open(WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(const {});
    final appearance = await AppearanceController.load();
    await app.seed(onDevice);
    await app.pump(
      tester,
      '/settings/backup',
      overrides: [
        keyDerivationProvider.overrideWithValue(FakeKeyDerivation()),
        // Settings is the page underneath Backup, so it is built too.
        appearanceProvider.overrideWithValue(appearance),
      ],
    );
  }

  Future<void> import(
    WidgetTester tester, {
    String passphrase = 'open sesame',
  }) async {
    await tester.tap(find.text('Import backup file'));
    // The button spins while the dialog is up, so the tree never settles.
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.enterText(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      ),
      passphrase,
    );
    await tester.tap(find.text('Open'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }

  Future<void> choose(WidgetTester tester, String choice) async {
    await tester.tap(find.text(choice));
    await tester.pumpAndSettle();
  }

  Future<void> writeBackup() async {
    disk.files[_pickedPath] = await backups.export(
      data: inBackup,
      passphrase: 'open sesame',
    );
  }

  testWidgets('Replace swaps in the backup\'s ledger and profile', (
    tester,
  ) async {
    await writeBackup();
    await open(tester);
    await import(tester);
    expect(
      find.textContaining('contains 1 client and 1 invoice.'),
      findsOneWidget,
    );
    await choose(tester, 'Replace');

    final data = await app.stored();
    expect(data.profile.businessName, 'Old phone');
    expect(data.clients.single.id, 'there');
    expect(data.invoices.single.id, 'theirs');
    expect(data.invoices.single.payments.single.amountMinor, 1234);
    expect(find.text('Ledger replaced from backup'), findsOneWidget);
  });

  testWidgets('Merge adds the backup and keeps this device\'s profile', (
    tester,
  ) async {
    await writeBackup();
    await open(tester);
    await import(tester);
    await choose(tester, 'Merge');

    final data = await app.stored();
    expect(data.profile.businessName, 'This phone');
    expect(data.clients.map((c) => c.id), ['here', 'there']);
    expect(data.invoices.map((i) => i.id), ['mine', 'theirs']);
  });

  testWidgets('cancelling at the preview changes nothing', (tester) async {
    await writeBackup();
    await open(tester);
    await import(tester);
    await choose(tester, 'Cancel');

    expect((await app.stored()).invoices.single.id, 'mine');
  });

  testWidgets('a wrong passphrase says so and changes nothing', (tester) async {
    await writeBackup();
    await open(tester);
    await import(tester, passphrase: 'not this one');
    await tester.pumpAndSettle();

    expect(find.text('Wrong passphrase for this backup'), findsOneWidget);
    expect((await app.stored()).invoices.single.id, 'mine');
  });

  testWidgets('a file that is not a backup says so and changes nothing', (
    tester,
  ) async {
    disk.files[_pickedPath] = 'number,total';
    await open(tester);
    await import(tester);
    await tester.pumpAndSettle();

    expect(find.text('Not a Ledgerly backup file'), findsOneWidget);
    expect((await app.stored()).invoices.single.id, 'mine');
  });

  testWidgets('export refuses a short or mistyped passphrase', (tester) async {
    await open(tester);
    final export = find.text('Export encrypted backup');

    await tester.enterText(fieldByLabel('Backup passphrase'), 'short');
    await tapAndSettle(tester, export);
    expect(find.text('Use at least 8 characters'), findsOneWidget);

    await tester.enterText(fieldByLabel('Backup passphrase'), 'long enough');
    await tester.enterText(fieldByLabel('Confirm passphrase'), 'long enougH');
    await tapAndSettle(tester, export);
    expect(find.text('Passphrases do not match'), findsOneWidget);
    expect(disk.files, isEmpty);
  });

  testWidgets('export shares a dated file that restores the whole ledger', (
    tester,
  ) async {
    PackageInfo.setMockInitialValues(
      appName: 'Ledgerly',
      packageName: 'ledgerly',
      version: '1.0.0',
      buildNumber: '1',
      buildSignature: '',
    );
    String? sharedPath;
    String? shared;
    final messenger = tester.binding.defaultBinaryMessenger;
    const paths = MethodChannel('plugins.flutter.io/path_provider');
    const share = MethodChannel('dev.fluttercommunity.plus/share');
    messenger.setMockMethodCallHandler(paths, (_) async => '/tmp');
    messenger.setMockMethodCallHandler(share, (call) async {
      final args = call.arguments as Map<Object?, Object?>;
      sharedPath = (args['paths']! as List<Object?>).single! as String;
      shared = disk.files[sharedPath];
      return 'ok';
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(paths, null);
      messenger.setMockMethodCallHandler(share, null);
    });
    await open(tester);

    await tester.enterText(fieldByLabel('Backup passphrase'), 'long enough');
    await tester.enterText(fieldByLabel('Confirm passphrase'), 'long enough');
    await tapAndSettle(tester, find.text('Export encrypted backup'));

    final today = DateTime.now().toIso8601String().substring(0, 10);
    expect(sharedPath, endsWith('ledgerly-$today.lybackup'));
    final restored = await backups.decode(
      raw: shared!,
      passphrase: 'long enough',
    );
    expect(restored.toJson(), onDevice.toJson());
    expect(disk.files, isEmpty, reason: 'the temporary copy is removed');
  });
}
