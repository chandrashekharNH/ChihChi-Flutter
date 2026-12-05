import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// The bundled colour emoji font, for devices whose own emoji are too old.
///
/// Android before 13 (including most TVs) is missing newer emoji such as 🧩, which then show as
/// empty boxes — and the games draw their pictures with emoji. There the app uses the bundled
/// Noto Color Emoji (the same design as Android's own). iPhone, iPad and newer Android keep their
/// built-in emoji, so they look exactly as before. The web app always uses the bundled font.
abstract final class EmojiFont {
  static const family = 'NotoColorEmoji';

  static bool _bundled = false;

  /// Whether the bundled font is used. Set once at start-up from the Android version.
  static bool get isBundled => _bundled;

  /// Font fallbacks to add after the text fonts: the bundled emoji font when it is in use.
  /// Android's default text font comes first, so letters keep the system font and weight (once a
  /// listed font is found, the system's own default is no longer used for the rest).
  static List<String> get fallback =>
      _bundled ? (kIsWeb || _windows ? const [family] : const ['sans-serif', family]) : const [];

  static bool _windows = false;

  static void configure({required bool isAndroid, required int androidSdk, bool isWindows = false}) {
    // Windows too: Windows 10's own emoji are older and look different from the rest of ChihChi's.
    _windows = isWindows;
    // The web app (Samsung/LG TVs) too: the browser engine would otherwise download emoji from
    // the internet while the screen is already showing, leaving boxes until it arrives.
    _bundled = kIsWeb || isWindows || (isAndroid && androidSdk > 0 && androidSdk < 33);
    if (_bundled) {
      LicenseRegistry.addLicense(() async* {
        final text = await rootBundle.loadString('assets/fonts/NotoColorEmoji-LICENSE.txt');
        yield LicenseEntryWithLineBreaks(const ['Noto Color Emoji'], text);
      });
    }
  }
}
