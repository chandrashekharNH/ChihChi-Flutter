import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';

const isWeb = false;
bool get isAndroid => Platform.isAndroid;
bool get isIOS => Platform.isIOS;
/// Flutter's target platform rather than `Platform.isWindows`, so tests run on a Windows computer
/// still behave like the phone they describe (and can ask for Windows explicitly).
bool get isWindows => defaultTargetPlatform == TargetPlatform.windows;

/// Apple TV, built with the flutter-tvos tool (its Dart VM reports "tvos"; `Platform.isIOS` is also
/// true there).
bool get isAppleTv => Platform.operatingSystem == 'tvos';

/// Only the web app runs in a TV browser; Android TV is detected by Android itself.
const isTvBrowser = false;

/// Phones and Android TV leave the app through the system's own Back.
void exitApp() {}
