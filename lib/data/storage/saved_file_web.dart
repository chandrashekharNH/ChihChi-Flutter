import 'dart:convert';
import 'dart:js_interop';
import 'dart:typed_data';

/// The browser's `localStorage`: small text values that stay after the app closes. Writes are
/// whole and immediate, so there is nothing to swap in.
@JS('localStorage')
external _Storage get _storage;

extension type _Storage(JSObject _) implements JSObject {
  external String? getItem(String key);
  external void setItem(String key, String value);
  external void removeItem(String key);
  external int get length;
  external String? key(int index);
}

const _bytesPrefix = 'base64:';

bool exists(String path) => _storage.getItem(path) != null;

String read(String path) {
  final value = _storage.getItem(path);
  if (value == null) throw StateError('No saved file at $path');
  return value;
}

void write(String path, String text) => _storage.setItem(path, text);

Uint8List readBytes(String path) {
  final value = read(path);
  return base64Decode(value.startsWith(_bytesPrefix) ? value.substring(_bytesPrefix.length) : value);
}

void writeBytes(String path, Uint8List bytes) => _storage.setItem(path, '$_bytesPrefix${base64Encode(bytes)}');

void delete(String path) => _storage.removeItem(path);

void deleteFolder(String folder, bool Function(String name) keep) {
  final prefix = folder.endsWith('/') ? folder : '$folder/';
  final doomed = <String>[];
  for (var i = 0; i < _storage.length; i++) {
    final key = _storage.key(i);
    if (key == null || !key.startsWith(prefix)) continue;
    if (!keep(key.substring(prefix.length).split('/').first)) doomed.add(key);
  }
  for (final key in doomed) {
    _storage.removeItem(key);
  }
}
