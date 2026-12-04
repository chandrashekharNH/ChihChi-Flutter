import 'dart:io' show Platform;

const isWeb = false;
bool get isAndroid => Platform.isAndroid;
bool get isIOS => Platform.isIOS;

/// Only the web app runs in a TV browser; Android TV is detected by Android itself.
const isTvBrowser = false;

/// Phones and Android TV leave the app through the system's own Back.
void exitApp() {}
