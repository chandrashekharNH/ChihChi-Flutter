import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import 'platform/app_platform.dart';

/// What kind of device ChihChi runs on, and so which features it can offer.
/// Read once at start-up; screens ask `supportsCamera` / `supportsMicrophone`, not `isTv`,
/// so the rules for what a TV can do live here only.
class DeviceProfile {
  const DeviceProfile({required this.isTv, this.isLowPower = false});

  /// A phone or tablet: every feature.
  static const handheld = DeviceProfile(isTv: false);

  static const _channel = MethodChannel('chihchi/device');

  /// Android TV / Google TV, or the web app on a Samsung or LG TV.
  final bool isTv;

  /// An older or smaller TV: the app uses its lighter look (no moving backgrounds or live blur).
  /// Only ever true on a TV.
  final bool isLowPower;

  /// AR Explorer, My Photo Puzzle and "From my photo" need a camera the child can point.
  /// Never in the web app (Samsung/LG TVs).
  bool get supportsCamera => !isTv && !AppPlatform.isWeb;

  /// Recording the child's name needs a microphone.
  bool get supportsMicrophone => !isTv && !AppPlatform.isWeb;

  /// The Full Adventure purchase. Not in the web app (Samsung/LG TVs): those get the free levels only.
  bool get supportsPurchase => !AppPlatform.isWeb;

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
    if (!AppPlatform.isAndroid) return handheld;
    try {
      final isTv = await _channel.invokeMethod<bool>('isTv') ?? false;
      if (!isTv) return handheld;
      final lowPower = await _channel.invokeMethod<bool>('isLowPower') ?? false;
      return DeviceProfile(isTv: true, isLowPower: lowPower);
    } on PlatformException {
      return handheld;
    } on MissingPluginException {
      return handheld;
    }
  }
}
