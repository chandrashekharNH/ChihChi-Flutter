# Amazon (Fire TV + Fire tablets) and Apple TV

User decisions (2026-12-04/05): bring ChihChi to Amazon and Apple TV next. Free levels only on both
(10 per game, no Full Adventure screen), like Samsung/LG. No Fire device or Apple TV to test on:
test on simulators/emulators, then the stores' reviews. Never play sound on the Mac while testing.

## Amazon
- Same Android app and package (`com.cyes.chihchi`). `DeviceProfile.isAmazon` (Amazon build flag
  `CHIHCHI_STORE=amazon`, Amazon maker / Fire TV feature, or Amazon Appstore installer) turns off
  the purchase: `supportsPurchase` false, `StoreManager(hasStore: false)` never contacts a store.
- Fire TV = Android TV work (focus, remote, gamepad, low-power look). Fire TV feature added to the
  TV detection. Menu / Play-Pause already pause games.
- Fire tablets keep the camera features: ML Kit models are bundled (no Google Play needed).
- Parent texts on Amazon: no "Google Play", "device" instead of "phone".
- `tool/build_amazon.sh` builds the APK; `docs/store/amazon/README.md` covers test and submission.
- Not covered: Vega OS Fire TV sticks (not Android).

## Apple TV
- Flutter has no official tvOS support. Use the community **flutter-tvos** tool
  (github.com/fluttertv/flutter-tvos), pinned to the release built on our Flutter version
  (`v3.47.8-tvos.1.11.4`). It adds a `tvos/` Xcode project next to `ios/`; the Siri Remote's
  swipes, Select, Menu and Play/Pause arrive as the same arrow / select / back / play-pause keys the
  Android TV work already handles.
- Same bundle id as iOS (`com.cyes.chihchi`, universal purchase), but no purchase on Apple TV:
  `in_app_purchase` has no tvOS version, so Apple TV is free levels only.
- Plugins without tvOS versions (camera, ML Kit, image_picker, record, geolocator,
  in_app_purchase, flutter_secure_storage) must never be called there; TV already hides those
  features. tvOS versions exist for shared_preferences, path_provider, audioplayers, flutter_tts,
  package_info_plus, url_launcher.
- `DeviceProfile` reports Apple TV as a TV (`Platform.operatingSystem == 'tvos'`); the App Store
  update check is skipped there (Apple TV updates apps itself).
- Needs from the user: permission to run the flutter-tvos tool (it downloads its prebuilt tvOS
  engine from GitHub), an Apple TV simulator runtime in Xcode, then App Store Connect: add tvOS to
  the ChihChi app record, tvOS icons/top shelf, TestFlight on a real Apple TV.
