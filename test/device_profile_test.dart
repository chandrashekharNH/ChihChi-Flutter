import 'package:chihchi/core/device_profile.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a phone or tablet offers the camera and microphone features', () {
    const profile = DeviceProfile.handheld;
    expect(profile.isTv, isFalse);
    expect(profile.supportsCamera, isTrue);
    expect(profile.supportsMicrophone, isTrue);
  });

  test('a TV hides the camera and microphone features', () {
    const profile = DeviceProfile(isTv: true);
    expect(profile.supportsCamera, isFalse);
    expect(profile.supportsMicrophone, isFalse);
  });
}
