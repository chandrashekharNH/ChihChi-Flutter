import 'dart:io' show Platform;

const isWeb = false;
bool get isAndroid => Platform.isAndroid;
bool get isIOS => Platform.isIOS;
