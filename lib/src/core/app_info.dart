import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ledgerly/src/core/store_build.dart';
import 'package:package_info_plus/package_info_plus.dart';

/// Static app identity constants.
abstract final class AppInfo {
  static const String name = 'Ledgerly';

  /// The GitHub repository: releases to update from, and the page to star.
  static const String owner = 'MalicKAbdullah';
  static const String repo = 'ledgerly';

  /// The history of what changed, shipped in the app.
  static const String whatsNewAsset = 'assets/whats_new.md';

  static const String privacyBlurb =
      'Your business data stays on this device and is encrypted. '
      '$_networkUse';

  static const String _networkUse = kStoreBuild
      ? 'This build has no update check and makes no network requests.'
      : 'It uses the network only to check GitHub for a new version and to '
            'download it.';
}

/// Installed app version from the platform (pubspec `version`), read once.
final appVersionProvider = FutureProvider<String>(
  (ref) async => (await PackageInfo.fromPlatform()).version,
);
