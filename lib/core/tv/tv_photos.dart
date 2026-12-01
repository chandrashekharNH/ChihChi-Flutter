import 'package:flutter/services.dart';

/// Where a TV gets photos for My Photo Puzzle (see `TvPhotos.kt`).
enum TvPhotoSource {
  /// ChihChi's own grid of the TV's pictures (TVs up to Android 12).
  browser,

  /// This TV can't choose photos with the remote (newer TVs: their photo picker ignores the
  /// remote, and reading pictures ourselves would need a photo permission Google Play restricts).
  none,
}

/// The TV's pictures, read on the TV. Nothing is saved or sent anywhere.
class TvPhotos {
  static const _channel = MethodChannel('chihchi/tv_photos');

  static Future<TvPhotoSource> source() async {
    try {
      return switch (await _channel.invokeMethod<String>('source')) {
        'browser' => TvPhotoSource.browser,
        _ => TvPhotoSource.none,
      };
    } catch (_) {
      return TvPhotoSource.none;
    }
  }

  static Future<bool> hasPermission() => _bool('hasPermission');

  /// Shows Android's "allow access to photos" question; true when allowed.
  static Future<bool> requestPermission() => _bool('requestPermission');

  /// The newest pictures first.
  static Future<List<int>> list() async {
    try {
      final ids = await _channel.invokeListMethod<num>('list');
      return [for (final id in ids ?? const <num>[]) id.toInt()];
    } catch (_) {
      return const [];
    }
  }

  static Future<Uint8List?> thumbnail(int id) => _bytes('thumbnail', id);

  /// The picture, upright, at most 2048 pixels on its longest side.
  static Future<Uint8List?> read(int id) => _bytes('read', id);

  static Future<bool> _bool(String method) async {
    try {
      return await _channel.invokeMethod<bool>(method) ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<Uint8List?> _bytes(String method, int id) async {
    try {
      return await _channel.invokeMethod<Uint8List>(method, {'id': id});
    } catch (_) {
      return null;
    }
  }
}
