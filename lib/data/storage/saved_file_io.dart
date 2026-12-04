import 'dart:io';
import 'dart:typed_data';

import 'safe_write.dart';

bool exists(String path) => File(path).existsSync();
String read(String path) => File(path).readAsStringSync();
void write(String path, String text) => writeStringSafelySync(File(path), text);
Uint8List readBytes(String path) => File(path).readAsBytesSync();

void writeBytes(String path, Uint8List bytes) {
  final file = File(path);
  file.parent.createSync(recursive: true);
  file.writeAsBytesSync(bytes, flush: true);
}

void delete(String path) {
  final file = File(path);
  if (file.existsSync()) file.deleteSync();
}

void deleteFolder(String folder, bool Function(String name) keep) {
  final directory = Directory(folder);
  if (!directory.existsSync()) return;
  for (final item in directory.listSync()) {
    if (!keep(item.path.split('/').last)) item.deleteSync(recursive: true);
  }
}
