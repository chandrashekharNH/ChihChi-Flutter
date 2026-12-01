import 'dart:convert';
import 'dart:io';

import 'package:chihchi/data/storage/safe_write.dart';
import 'package:chihchi/services/progress/progress_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('chihchi_save'));
  tearDown(() => dir.deleteSync(recursive: true));

  test('a safe save replaces the file and leaves no temporary file', () {
    final file = File('${dir.path}/a/data.json');
    writeStringSafelySync(file, '{"v":1}');
    writeStringSafelySync(file, '{"v":2}');
    expect(file.readAsStringSync(), '{"v":2}');
    expect(File('${file.path}.saving').existsSync(), isFalse);
  });

  test('an interrupted save keeps the last complete progress', () async {
    final file = File('${dir.path}/profiles.json');
    final first = ProgressService(file: file);
    await first.load();
    first.progress.childName = 'Mia';
    first.save();
    await Future<void>.delayed(const Duration(milliseconds: 50));
    // The app stopped part-way through the next save: only a cut-short temporary file exists.
    File('${file.path}.saving').writeAsStringSync('[{"childNa');

    final reloaded = ProgressService(file: file);
    await reloaded.load();
    expect(reloaded.progress.childName, 'Mia');
    expect(jsonDecode(file.readAsStringSync()), isList);
  });

  test('saves made quickly one after another all land, last one wins', () async {
    final file = File('${dir.path}/profiles.json');
    final service = ProgressService(file: file);
    await service.load();
    for (final name in ['A', 'B', 'C', 'D']) {
      service.progress.childName = name;
      service.save();
    }
    await Future<void>.delayed(const Duration(milliseconds: 100));
    final reloaded = ProgressService(file: file);
    await reloaded.load();
    expect(reloaded.progress.childName, 'D');
  });
}
