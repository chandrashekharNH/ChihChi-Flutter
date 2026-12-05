# Amazon Appstore (Fire TV + Fire tablets): build, test, submit

ChihChi on Amazon is the same Android app (package `com.cyes.chihchi`). Fire devices have no
Google Play, so there is no Full Adventure purchase on Amazon: the 10 free levels per game, like
Samsung/LG TVs. Everything else matches the Play version:
- **Fire TV**: the Android TV version (remote, gamepad, low-power look on 1-2 GB sticks), no
  camera/photo/microphone features. The Fire remote's **Menu** and **Play/Pause** pause a game;
  **Back** goes back, pauses a game, and leaves the app on Home.
- **Fire tablets**: the phone/tablet version with AR Explorer, My Photo Puzzle, "From my photo"
  and name recording. Google ML Kit's models are inside the app, so they work without Google Play.

## How the app knows it is on Amazon
`DeviceProfile.isAmazon` is true when any of these holds:
- the app was built with `--dart-define=CHIHCHI_STORE=amazon` (the Amazon build below),
- the device is made by Amazon or has the Fire TV feature (`amazon.hardware.fire_tv`),
- the app was installed by the Amazon Appstore (`com.amazon.venezia`).

Then the Full Adventure row, purchase screen and "Ask a grown-up" button are hidden, the store is
never contacted, and the parent texts drop "Google Play" and "phone".

## Build
```sh
tool/build_amazon.sh        # → build/amazon/ChihChi-<version>-amazon.apk (about 130 MB)
```
Signed with the Play upload key from `android/key.properties` when it is there. Amazon can also
sign the app for you (the Appstore asks at the first upload). Keep the same choice for all updates.
If the APK is too big for a device group, add `--split-per-abi` and upload the 32-bit (`armeabi-v7a`)
and 64-bit (`arm64-v8a`) APKs as two files of the same app.

## Test
On the Mac (no sound):
- **Fire TV-like**: AVD `Fire_TV_Test` (Android 12 TV image, Google Play services turned off with
  `adb root; adb shell pm disable-user com.google.android.gms`).
- **Fire tablet-like**: AVD `Fire_Tablet_Test` (Android 11 image with no Google services,
  1920×1200 like a Fire HD 10).
```sh
emulator -avd Fire_TV_Test -port 5590 -no-audio &
emulator -avd Fire_Tablet_Test -port 5592 -no-audio &
adb -s emulator-5590 install -r build/amazon/ChihChi-*-amazon.apk
```
Checked 2026-12-05: first launch, name, character, home, Settings, Parent gate and Parent Settings
(no Full Adventure row), Privacy text, Turbo Race with the remote (Menu and Play/Pause pause and
resume), Back exits on Home; tablet: camera and face detection ("From my photo"), AR Explorer
object detection models load and run, photo picker opens (Android's own picker) and cancelling is
safe, the no-voice message when the device has no speech engine, Catch Letter starts.

On a real Fire device (recommended before release; any Fire TV Stick on Fire OS, or a Fire HD
tablet): Settings → My Fire TV → Developer options → ADB debugging on, then
`adb connect <device IP>` and `adb install -r build/amazon/ChihChi-*-amazon.apk`.
Or use Amazon's **Live App Testing** in the developer console to send it to testers.

## Submit (developer.amazon.com → Apps & Services → Add a New App → Android)
1. **App information**: title ChihChi, category Education → Kids, contact email
   Support@theCyes.com, privacy policy URL (the public privacy page).
2. **Target your app**: Fire TV (Fire OS 6/7/8 devices) and Fire tablets (Fire OS 7/8). Leave out
   the Vega OS Fire TV sticks (Fire TV Stick 4K Select 2025, Fire TV Stick HD 2026): Vega OS does not
   run Android apps. Upload `ChihChi-<version>-amazon.apk`; Amazon lists the devices it supports.
3. **Availability and pricing**: free, no in-app items.
4. **Description and images**: Fire TV screenshots 1920×1080 (the ones in `docs/store/android-tv/`
   show the same screens, but the Parent Settings one shows the Full Adventure row; retake that one
   on `Fire_TV_Test`), tablet screenshots, 512×512 and 114×114 icons, Fire TV 1280×720 background
   (the TV banner in `docs/store/android-tv/` works).
5. **Content rating**: for children (no ads, no purchases, no data collection, no location).
   COPPA: the app is directed at children under 13.
6. Submit. Amazon tests on real devices (remote navigation, Back behaviour, crashes).

## Known limits
- Vega OS Fire TV sticks are not supported (a Vega version would be a separate React Native app).
- ML Kit fetches a small settings file from Google the first time the camera features are used (as
  on Google Play); no pictures or personal data are sent. ML Kit's usage and diagnostics logs are
  switched off in AndroidManifest.xml (its upload backend is removed), so they never leave the device.
- No Amazon In-App Purchasing yet: adding Full Adventure on Amazon would need Amazon's IAP SDK.
