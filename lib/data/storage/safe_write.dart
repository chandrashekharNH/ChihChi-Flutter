import 'dart:io';

/// Saves `text` to `file` by writing a temporary file and swapping it in, so if the app is stopped
/// part-way the previous complete save is kept (writing in place could leave the file cut short).
void writeStringSafelySync(File file, String text) {
  file.parent.createSync(recursive: true);
  final temporary = File('${file.path}.saving');
  temporary.writeAsStringSync(text, flush: true);
  temporary.renameSync(file.path);
}
