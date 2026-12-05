import 'package:chihchi/core/device_profile.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a phone or tablet offers the camera and microphone features', () {
    const profile = DeviceProfile.handheld;
    expect(profile.isTv, isFalse);
    expect(profile.supportsCamera, isTrue);
    expect(profile.supportsMicrophone, isTrue);
  });

  test('Windows has no camera, microphone or purchase: free levels only', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    const computer = DeviceProfile.handheld;
    expect(computer.supportsCamera, isFalse);
    expect(computer.supportsMicrophone, isFalse);
    expect(computer.supportsPurchase, isFalse);
  });

  test('a TV hides the camera and microphone features', () {
    const profile = DeviceProfile(isTv: true);
    expect(profile.supportsCamera, isFalse);
    expect(profile.supportsMicrophone, isFalse);
  });

  test('phones, tablets and Android TV offer the purchase', () {
    expect(DeviceProfile.handheld.supportsPurchase, isTrue);
    expect(const DeviceProfile(isTv: true).supportsPurchase, isTrue);
  });

  test('Amazon devices (no Google Play) keep the free levels only', () {
    const fireTablet = DeviceProfile(isTv: false, isAmazon: true);
    expect(fireTablet.supportsPurchase, isFalse);
    expect(fireTablet.supportsCamera, isTrue, reason: 'Fire tablets have cameras; ML Kit is bundled');
    expect(fireTablet.supportsMicrophone, isTrue);
    const fireTv = DeviceProfile(isTv: true, isAmazon: true);
    expect(fireTv.supportsPurchase, isFalse);
    expect(fireTv.supportsCamera, isFalse);
  });

  test('Apple TV is a TV with the free levels only', () {
    const appleTv = DeviceProfile(isTv: true, isAppleTv: true);
    expect(appleTv.supportsPurchase, isFalse);
    expect(appleTv.supportsCamera, isFalse);
    expect(appleTv.supportsMicrophone, isFalse);
  });
}
