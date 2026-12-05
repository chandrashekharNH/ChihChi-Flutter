import 'app_platform_io.dart'
    if (dart.library.js_interop) 'app_platform_web.dart'
    as host;

/// Which system the app runs on, safe everywhere. `dart:io`'s `Platform` throws in a web browser
/// (Samsung and LG TVs run ChihChi as a web app); on phones and Android TV these are exactly
/// `Platform.isAndroid` / `Platform.isIOS`.
abstract final class AppPlatform {
  static bool get isWeb => host.isWeb;
  static bool get isAndroid => host.isAndroid;
  static bool get isIOS => host.isIOS;

  /// Apple TV (tvOS). `isIOS` is true there as well.
  static bool get isAppleTv => host.isAppleTv;

  /// The Windows desktop app.
  static bool get isWindows => host.isWindows;

  /// The web app running on a Samsung or LG TV (or opened with `?tv=1` to test on a computer).
  static bool get isTvBrowser => host.isTvBrowser;

  /// Leaves the web app on a TV, back to the TV's home. Does nothing elsewhere.
  static void exitApp() => host.exitApp();
}
