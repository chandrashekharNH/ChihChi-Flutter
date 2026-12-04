import 'dart:js_interop';
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';

@JS('Blob')
extension type _Blob._(JSObject _) implements JSObject {
  external factory _Blob(JSArray<JSAny> parts, _BlobOptions options);
}

extension type _BlobOptions._(JSObject _) implements JSObject {
  external factory _BlobOptions({String type});
}

@JS('URL.createObjectURL')
external String _createObjectURL(_Blob blob);

/// A web browser has no files: the WAV is kept in memory and played from a `blob:` address.
Future<String> store(String name, Uint8List wav) async =>
    _createObjectURL(_Blob([wav.toJS].toJS, _BlobOptions(type: 'audio/wav')));

Source source(String stored) => UrlSource(stored);
