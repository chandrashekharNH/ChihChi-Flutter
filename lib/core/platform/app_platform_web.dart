import 'dart:js_interop';

const isWeb = true;
const isAndroid = false;
const isIOS = false;
const isAppleTv = false;
const isWindows = false;

@JS('navigator.userAgent')
external String get _userAgent;

@JS('chihchiExitApp')
external void _exitApp();

/// A Samsung (Tizen) or LG (webOS) TV's browser, or a test page opened with `?tv=1`.
bool get isTvBrowser {
  if (Uri.base.queryParameters['tv'] == '1') return true;
  final agent = _userAgent;
  return agent.contains('Tizen') || agent.contains('Web0S') || agent.contains('webOS') || agent.contains('SMART-TV');
}

/// Closes the TV app (see `chihchiExitApp` in web/index.html).
void exitApp() {
  try {
    _exitApp();
  } catch (_) {}
}
