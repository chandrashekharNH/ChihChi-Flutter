import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import 'platform/app_platform.dart';

/// What kind of device ChihChi runs on, and so which features it can offer.
/// Read once at start-up; screens ask `supportsCamera` / `supportsMicrophone`, not `isTv`,
/// so the rules for what a TV can do live here only.
class DeviceProfile {
  const DeviceProfile({required this.isTv, this.isLowPower = false, this.isAmazon = false, this.isAppleTv = false});

  /// A phone or tablet: every feature.
  static const handheld = DeviceProfile(isTv: false);

  static const _channel = MethodChannel('chihchi/device');

  /// Android TV / Google TV / Fire TV, Apple TV, or the web app on a Samsung or LG TV.
  final bool isTv;

  /// An older or smaller TV: the app uses its lighter look (no moving backgrounds or live blur).
  /// Only ever true on a TV.
  final bool isLowPower;

  /// An Amazon device (Fire TV or Fire tablet), or the Amazon Appstore build. These have no Google
  /// Play, so no Play purchase: free levels only, like the Samsung/LG TV app.
  final bool isAmazon;

  /// Apple TV. No purchase there (the store plugin has no Apple TV version): free levels only.
  final bool isAppleTv;

  /// Builds for the Amazon Appstore pass `--dart-define=CHIHCHI_STORE=amazon` (tool/build_amazon.sh),
  /// so the Amazon version behaves the same on any device it is installed on.
  static const _store = String.fromEnvironment('CHIHCHI_STORE');
  static bool get isAmazonBuild => _store == 'amazon';

  /// Like the web app, the Windows app has no camera or microphone features (Google ML Kit and the
  /// camera plugin have no Windows version) and no purchase (no store plugin): free levels only.
  static bool get _webOrWindows => AppPlatform.isWeb || AppPlatform.isWindows;

  /// AR Explorer, My Photo Puzzle and "From my photo" need a camera the child can point.
  /// Never in the web app (Samsung/LG TVs) or on Windows.
  bool get supportsCamera => !isTv && !_webOrWindows;

  /// Recording the child's name needs a microphone.
  bool get supportsMicrophone => !isTv && !_webOrWindows;

  /// The Full Adventure purchase (App Store / Google Play). Not in the web app (Samsung/LG TVs), on
  /// Windows, on Amazon devices or on Apple TV: those get the free levels only.
  bool get supportsPurchase => !_webOrWindows && !isAmazon && !isAppleTv;

  /// Turbo Race in real 3D (Flutter GPU): phones and tablets on Android and iOS. TVs, slow
  /// devices, the web app and Windows keep the 2.5D drawing. `--dart-define=TURBO_3D=false` turns it
  /// off everywhere.
  bool get supports3D => _allow3D && !isTv && !isLowPower && !_webOrWindows && !isAppleTv;
  static const _allow3D = bool.fromEnvironment('TURBO_3D', defaultValue: true);

  /// The profile provided at the top of the app; a handheld where none is provided (tests, previews).
  static DeviceProfile of(BuildContext context) {
    try {
      return Provider.of<DeviceProfile>(context, listen: false);
    } on ProviderNotFoundException {
      return handheld;
    }
  }

  /// The Android version (API level), or 0 elsewhere / when unknown.
  static Future<int> androidSdk() async {
    if (!AppPlatform.isAndroid) return 0;
    try {
      return await _channel.invokeMethod<int>('sdkInt') ?? 0;
    } on PlatformException {
      return 0;
    } on MissingPluginException {
      return 0;
    }
  }

  /// Asks Android (or the web browser) whether this is a TV. Anything else, or any failure, is a handheld.
  static Future<DeviceProfile> load() async {
    // The web app: a TV when the browser is a Samsung or LG TV's.
    if (AppPlatform.isWeb) return AppPlatform.isTvBrowser ? const DeviceProfile(isTv: true) : handheld;
    if (AppPlatform.isAppleTv) return const DeviceProfile(isTv: true, isAppleTv: true);
    if (!AppPlatform.isAndroid) return handheld;
    final fallback = isAmazonBuild ? const DeviceProfile(isTv: false, isAmazon: true) : handheld;
    try {
      final isAmazon = isAmazonBuild || (await _channel.invokeMethod<bool>('isAmazon') ?? false);
      final isTv = await _channel.invokeMethod<bool>('isTv') ?? false;
      if (!isTv) return DeviceProfile(isTv: false, isAmazon: isAmazon);
      final lowPower = await _channel.invokeMethod<bool>('isLowPower') ?? false;
      return DeviceProfile(isTv: true, isLowPower: lowPower, isAmazon: isAmazon);
    } on PlatformException {
      return fallback;
    } on MissingPluginException {
      return fallback;
    }
  }
}
