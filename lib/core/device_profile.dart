import 'dart:io' show Platform;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

/// What kind of device ChihChi runs on, and so which features it can offer.
/// Read once at start-up; screens ask `supportsCamera` / `supportsMicrophone`, not `isTv`,
/// so the rules for what a TV can do live here only.
class DeviceProfile {
  const DeviceProfile({required this.isTv});

  /// A phone or tablet: every feature.
  static const handheld = DeviceProfile(isTv: false);

  static const _channel = MethodChannel('chihchi/device');

  /// Android TV / Google TV (and later other TVs).
  final bool isTv;

  /// AR Explorer, My Photo Puzzle and "From my photo" need a camera the child can point.
  bool get supportsCamera => !isTv;

  /// Recording the child's name needs a microphone.
  bool get supportsMicrophone => !isTv;

  /// The profile provided at the top of the app; a handheld where none is provided (tests, previews).
  static DeviceProfile of(BuildContext context) {
    try {
      return Provider.of<DeviceProfile>(context, listen: false);
    } on ProviderNotFoundException {
      return handheld;
    }
  }

  /// Asks Android whether this is a TV. Any other platform, or any failure, is a handheld.
  static Future<DeviceProfile> load() async {
    if (!Platform.isAndroid) return handheld;
    try {
      final isTv = await _channel.invokeMethod<bool>('isTv') ?? false;
      return DeviceProfile(isTv: isTv);
    } on PlatformException {
      return handheld;
    } on MissingPluginException {
      return handheld;
    }
  }
}
