import 'dart:typed_data';

import 'saved_file_io.dart' if (dart.library.js_interop) 'saved_file_web.dart' as host;

/// One small saved file, by path. On phones and Android TV it is a real file, written safely
/// (temporary file swapped in, see `writeStringSafelySync`). In a web browser (Samsung and LG TVs)
/// there are no files: the same path is a key in the browser's local storage.
class SavedFile {
  const SavedFile(this.path);

  final String path;

  bool existsSync() => host.exists(path);

  /// Throws if missing; check [existsSync] first.
  String readSync() => host.read(path);

  /// If the app stops part-way, the previous complete save is kept.
  void writeSafelySync(String text) => host.write(path, text);

  Uint8List readBytesSync() => host.readBytes(path);
  void writeBytesSync(Uint8List bytes) => host.writeBytes(path, bytes);

  void deleteSync() => host.delete(path);

  /// Deletes every saved file under `folder`, except those [keep] names (by first path segment
  /// inside the folder).
  static void deleteFolder(String folder, {bool Function(String name)? keep}) =>
      host.deleteFolder(folder, keep ?? (_) => false);
}
