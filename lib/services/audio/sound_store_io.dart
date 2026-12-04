import 'dart:io';
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:path_provider/path_provider.dart';

Directory? _folder;

/// Writes the WAV once in the app's temporary folder and returns its path.
Future<String> store(String name, Uint8List wav) async {
  _folder ??= await Directory('${(await getTemporaryDirectory()).path}/chihchi_sounds').create(recursive: true);
  final file = File('${_folder!.path}/$name.wav');
  await file.writeAsBytes(wav, flush: true);
  return file.path;
}

Source source(String stored) => DeviceFileSource(stored);
