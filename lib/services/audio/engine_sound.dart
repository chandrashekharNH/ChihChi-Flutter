import 'package:audioplayers/audioplayers.dart';

import 'fun_sound_synth.dart';
import 'sound_files.dart';

/// The race car's engine: a quiet hum that goes up a note as the car speeds up, like changing
/// gear. Players can't reliably change pitch, so a few notes are made up front and the hum moves
/// between them, on two players so there is no gap.
class EngineSound {
  EngineSound() {
    _prepare();
  }

  static const _notes = [46, 58, 72, 88, 104, 122];
  static final List<String?> _paths = List.filled(_notes.length, null);
  static Future<void>? _preparing;

  // Game-sound mode: the hum is held in memory and looped there, instead of the media player
  // rebuilding its stream every time round (a stall each second on older TVs).
  final _players = [
    AudioPlayer()..setPlayerMode(PlayerMode.lowLatency),
    AudioPlayer()..setPlayerMode(PlayerMode.lowLatency),
  ];
  int _current = 0;
  int? _band;
  bool _disposed = false;

  Future<void> _prepare() => _preparing ??= () async {
        await SoundFiles.configureOnce();
        for (var i = 0; i < _notes.length; i++) {
          _paths[i] = await SoundFiles.write('engine_${_notes[i]}', FunSoundSynth.engineLoop(_notes[i]), FunSoundSynth.sampleRate);
        }
      }();

  /// `share` is the speed as a share of top speed (0 at a stand-still, above 1 when boosting).
  void update(double share) {
    if (_disposed) return;
    final exact = (share.clamp(0.0, 1.4) / 1.4) * (_notes.length - 1);
    // Only change note once clearly past the next one, so it doesn't flutter between two.
    var band = _band ?? exact.round();
    if (exact > band + 0.65) band = exact.floor();
    if (exact < band - 0.65) band = exact.ceil();
    band = band.clamp(0, _notes.length - 1);
    if (band == _band) return;
    final path = _paths[band];
    if (path == null) return; // still being made
    _band = band;
    final old = _players[_current];
    _current = 1 - _current;
    final next = _players[_current];
    next
        .setReleaseMode(ReleaseMode.loop)
        .then((_) => next.play(SoundFiles.source(path), volume: 0.35, mode: PlayerMode.lowLatency))
        .then((_) => old.stop())
        .catchError((_) {});
  }

  /// Quiet (paused, finished, sound off).
  void silence() {
    if (_disposed) return;
    _band = null;
    for (final p in _players) {
      p.stop().catchError((_) {});
    }
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    for (final p in _players) {
      p.stop().then((_) => p.dispose()).catchError((_) {});
    }
  }
}
