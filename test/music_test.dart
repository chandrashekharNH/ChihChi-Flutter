import 'package:chihchi/services/audio/fun_sound_synth.dart';
import 'package:chihchi/services/audio/music_synthesizer.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final tunes = [for (final t in GameMusicTrack.values) t.tune, MusicTune.race];
  for (final tune in tunes) {
    test('${tune.id}: a long, clean loop', () {
      final watch = Stopwatch()..start();
      final samples = MusicSynthesizer.generate(tune);
      final seconds = samples.length / MusicSynthesizer.sampleRate;
      // ignore: avoid_print
      print('${tune.id}: ${seconds.toStringAsFixed(1)} s, made in ${watch.elapsedMilliseconds} ms');
      expect(seconds, inInclusiveRange(15, 70));
      var peak = 0.0, loud = 0.0;
      for (final v in samples) {
        expect(v.isFinite, isTrue);
        if (v.abs() > peak) peak = v.abs();
        loud += v * v;
      }
      expect(peak, lessThanOrEqualTo(0.9001));
      // Not silent anywhere near: a real tune.
      expect(loud / samples.length, greaterThan(0.001));
    });
  }

  test('the finish jingle is short and clean', () {
    final s = FunSoundSynth.render(FunSound.victory);
    expect(s.length / FunSoundSynth.sampleRate, inInclusiveRange(2, 3));
    expect(s.every((v) => v.isFinite && v.abs() <= 0.9001), isTrue);
  });
}
