import 'dart:math' as math;
import 'dart:typed_data';

import '../../core/localization/localized.dart';
import '../../domain/models/app_language.dart';

enum MusicVoice { bell, pad, beep }

/// How the drums go: none, a soft shaker, pop (kick, clap, hi-hat), a march, a waltz, or a fast
/// race beat.
enum MusicDrums { none, soft, pop, march, waltz, race }

/// A tune to loop: its speed, melody voice, drums, beats per bar, and one or more parts (each a
/// melody with its bass line, written as in `GameMusicTrack`). Plain data, so it can be sent to
/// the isolate that makes the sound.
class MusicTune {
  const MusicTune(this.id, this.bpm, this.voice, this.parts, {this.drums = MusicDrums.pop, this.meter = 4});
  final String id;
  final double bpm;
  final MusicVoice voice;
  final List<(String, String)> parts;
  final MusicDrums drums;
  final int meter;

  /// Turbo Race's own theme: quick and bouncy, with a chorus.
  static const race = MusicTune(
    'turbo_race',
    150,
    MusicVoice.beep,
    [
      (
        'D5 F#5 A5 D6 A5 F#5 A5:1 B5 A5 F#5 D5 E5:1 R:1 D5 F#5 A5 B5 A5 F#5 E5 D5 E5:1 F#5:1 A5:2',
        'D2 D3 D2 D3 D2 D3 D2 D3 G2 G3 G2 G3 A2 A3 A2 A3',
      ),
      (
        'G5 G5 B5 G5 F#5 F#5 A5 F#5 E5 E5 G5 E5 D5 E5 F#5 A5 G5 G5 B5 D6 C#6 B5 A5 F#5 E5 F#5 G5 E5 D5:2',
        'G2 G3 G2 G3 D2 D3 D2 D3 A2 A3 A2 A3 D2 D3 D2 D3',
      ),
    ],
    drums: MusicDrums.race,
  );
}

/// The background tunes a grown-up can pick from in the Parent Zone. Each is written out as notes
/// below and turned into sound by `MusicSynthesizer` — there are no audio files.
enum GameMusicTrack {
  sunnyDay('☀️', 'Sunny Day'),
  twinkleStar('⭐', 'Twinkle Star'),
  parade('🥁', 'Parade'),
  jungleHop('🐒', 'Jungle Hop'),
  oceanWaves('🌊', 'Ocean Waves'),
  spaceBounce('🚀', 'Space Bounce'),
  candyWaltz('🍭', 'Candy Waltz'),
  rainbowRun('🌈', 'Rainbow Run'),
  sleepyClouds('☁️', 'Sleepy Clouds'),
  peacockDance('🦚', 'Peacock Dance');

  const GameMusicTrack(this.emoji, this._title);
  final String emoji;
  final String _title;

  String title(AppLanguage language) => L(_title).resolve(language);

  static GameMusicTrack? fromRaw(String? raw) {
    for (final t in values) {
      if (t.name == raw) return t;
    }
    return null;
  }

  /// The tune's score (see `MusicTune`).
  MusicTune get tune => MusicTune(name, _bpm, _voice, [(_melody, _bass)], drums: _drums, meter: this == candyWaltz ? 3 : 4);

  double get _bpm => _score.$1;
  MusicVoice get _voice => _score.$2;
  String get _melody => _score.$3;
  String get _bass => _score.$4;

  MusicDrums get _drums => switch (this) {
        sunnyDay || jungleHop || spaceBounce || rainbowRun => MusicDrums.pop,
        parade => MusicDrums.march,
        twinkleStar || oceanWaves || peacockDance => MusicDrums.soft,
        candyWaltz => MusicDrums.waltz,
        sleepyClouds => MusicDrums.none,
      };

  /// Notes are written "C5" (half a beat) or "C5:2" (two beats); "R" is a rest. The bass line
  /// repeats until the melody ends, so the two always loop together.
  (double bpm, MusicVoice voice, String melody, String bass) get _score {
    switch (this) {
      case GameMusicTrack.sunnyDay:
        return (116, MusicVoice.bell, 'C5 E5 G5 A5 G5 E5 D5 C5:1 G4 A4 C5 E5 C5 A4 G4 G4:1', 'C3:2 G3:2 F3:2 G3:2');
      case GameMusicTrack.twinkleStar:
        return (96, MusicVoice.bell, 'C5:1 C5:1 G5:1 G5:1 A5:1 A5:1 G5:2 F5:1 F5:1 E5:1 E5:1 D5:1 D5:1 C5:2',
            'C3:2 E3:2 F3:2 C3:2 F3:2 C3:2 G3:2 C3:2');
      case GameMusicTrack.parade:
        return (120, MusicVoice.bell, 'G4 G4 B4 D5 G5:1 D5:1 E5 E5 D5 B4 A4:1 R:1 A4 A4 C5 E5 D5:1 B4:1 A4 B4 A4 F#4 G4:1 R:1',
            'G2:1 D3:1');
      case GameMusicTrack.jungleHop:
        return (126, MusicVoice.beep, 'A4 C5 D5 E5 D5 C5 A4:1 G4 A4 C5 A4 G4 E4 G4:1 A4 C5 E5 G5 E5 D5 C5:1 D5 C5 A4 G4 A4:1 R:1',
            'A2:1 E3:1 A2:1 G2:1');
      case GameMusicTrack.oceanWaves:
        return (80, MusicVoice.pad, 'F4 A4 C5 F5 C5 A4 F4 A4 Bb4 D5 F5 D5 Bb4 D5 F5:1 C5 E5 G5 E5 C5 E5 G5:1 F4 A4 C5 F5 C5:1 F5:1',
            'F2:4 Bb2:4 C3:4 F2:4');
      case GameMusicTrack.spaceBounce:
        return (132, MusicVoice.beep, 'D5 D6 A5 D6 B5 A5 F#5:1 E5 E6 B5 E6 A5 F#5 E5:1 D5 F#5 A5 B5 D6 B5 A5:1 F#5 E5 D5 E5 D5:1 R:1',
            'D3 D3 A2 A2 B2 B2 A2 A2');
      case GameMusicTrack.candyWaltz:
        return (138, MusicVoice.bell,
            'E5:1 G5 E5 G5:1 F5:1 A5 F5 A5:1 G5:1 B5 G5 D6:1 C6:2 R:1 E5:1 G5 E5 C6:1 A5:1 F5 A5 C6:1 B5:1 G5 D5 G5:1 C5:2 R:1',
            'C3:1 G3:1 G3:1 F3:1 A3:1 A3:1 G3:1 B3:1 B3:1 C3:1 G3:1 G3:1');
      case GameMusicTrack.rainbowRun:
        return (140, MusicVoice.bell, 'G4 A4 B4 D5 E5 D5 B4 D5 E5 G5 E5 D5 B4 A4 G4:1 A4 B4 D5 E5 G5 E5 D5 B4 A4 B4 A4 G4 E4 G4 G4:1',
            'G2 G3 G2 G3 E2 E3 E2 E3 C3 C4 C3 C4 D3 D4 D3 D4');
      case GameMusicTrack.sleepyClouds:
        return (72, MusicVoice.pad, 'Eb4:1 G4:1 Bb4:1 G4:1 Ab4:1 C5:1 Bb4:2 G4:1 Bb4:1 Eb5:1 Bb4:1 Ab4:1 G4:1 Eb4:2',
            'Eb3:4 Ab2:4 Eb3:4 Bb2:2 Eb3:2');
      case GameMusicTrack.peacockDance:
        return (108, MusicVoice.pad, 'C5 D5 E5 G5 B5:1 G5 E5 D5 E5 G5 E5 C5:1 R:1 G5 B5 C6 B5 G5:1 E5 G5 D5 E5 D5 B4 C5:2', 'C3:2 G3:2');
    }
  }
}

/// Generates a looping tune — no audio files required. Pure sample generation, safe on an isolate.
///
/// The tune is played four times round, each a little fuller, so the loop lasts half a minute or
/// so instead of a few seconds: (1) melody, bass and light drums; (2) full drums and soft chords;
/// (3) the melody in a second voice over a rippling arpeggio; (4) everything, with the melody
/// doubled an octave down.
class MusicSynthesizer {
  static const sampleRate = 44100;

  static Float32List generate(MusicTune tune) {
    final beat = 60.0 / tune.bpm;
    // Each part's melody, and its bass repeated to the melody's length.
    final melody = <(double, double)>[];
    final bass = <(double, double)>[];
    for (final (m, b) in tune.parts) {
      final part = notes(m);
      final partBeats = part.fold<double>(0, (s, n) => s + n.$2);
      melody.addAll(part);
      final pattern = notes(b);
      var filled = 0.0;
      while (filled < partBeats && pattern.isNotEmpty) {
        for (final note in pattern) {
          if (filled >= partBeats) break;
          final beats = math.min(note.$2, partBeats - filled);
          bass.add((note.$1, beats));
          filled += beats;
        }
      }
    }
    final passBeats = melody.fold<double>(0, (s, n) => s + n.$2);
    if (passBeats <= 0) return Float32List(0);
    final passSeconds = passBeats * beat;
    final frames = (sampleRate * passSeconds * 4).toInt();
    final out = Float32List(frames);
    final chords = _chords(melody, bass, tune.meter.toDouble());

    final (lead, second) = switch (tune.voice) {
      MusicVoice.bell => (_bell, _pad),
      MusicVoice.pad => (_pad, _bell),
      MusicVoice.beep => (_beep, _bell),
    };
    for (var pass = 0; pass < 4; pass++) {
      final at = pass * passSeconds;
      _render(pass == 2 ? second.scaled(0.95) : lead, melody, beat, at, out);
      _render(_bassVoice, bass, beat, at, out);
      if (pass >= 1 && pass != 2) _render(_chordPad, const [], beat, at, out, chords: chords);
      if (pass == 2) _render(_arp, _arpeggio(chords), beat, at, out);
      if (pass == 3) _render(_pad.scaled(0.35), [for (final (hz, b) in melody) (hz / 2, b)], beat, at, out);
      _drums(tune, pass, passBeats, beat, at, out);
    }
    // Keep it below full scale.
    var peak = 0.0;
    for (final v in out) {
      peak = math.max(peak, v.abs());
    }
    final gain = peak > 0.9 ? 0.9 / peak : 1.0;
    for (var i = 0; i < frames; i++) {
      out[i] *= gain;
    }
    return out;
  }

  // Voices: amplitude, attack (s), decay share, sustain level, harmonics.
  static const _bell = _Sound(0.34, 0.008, 0.35, 0.25, [1.0, 0.45, 0.18, 0.07]);
  static const _pad = _Sound(0.3, 0.06, 0.2, 0.7, [1.0, 0.3, 0.1]);
  static const _beep = _Sound(0.24, 0.004, 0.3, 0.45, [1.0, 0.0, 0.33, 0.0, 0.2]);
  static const _bassVoice = _Sound(0.2, 0.01, 0.3, 0.8, [1.0, 0.5, 0.12]);
  static const _chordPad = _Sound(0.055, 0.08, 0.2, 0.75, [1.0, 0.2]);
  static const _arp = _Sound(0.09, 0.005, 0.5, 0.2, [1.0, 0.35, 0.1]);

  /// Soft chords under the tune: one per bar (half a bar in 4/4), built on the bass note with the
  /// third the melody uses (major or minor), in the middle of the keyboard.
  static List<({List<double> notes, double beats})> _chords(List<(double, double)> melody, List<(double, double)> bass, double meter) {
    final inTune = <int>{for (final (hz, _) in melody) if (hz > 0) _midi(hz) % 12};
    final window = meter == 3 ? 3.0 : 2.0;
    final total = melody.fold<double>(0, (s, n) => s + n.$2);
    final result = <({List<double> notes, double beats})>[];
    var lastRoot = 0;
    for (var t = 0.0; t < total - 0.001; t += window) {
      // The bass note sounding at the start of this chord.
      var cursor = 0.0;
      var root = lastRoot;
      for (final (hz, b) in bass) {
        if (cursor + b > t + 0.001) {
          if (hz > 0) root = _midi(hz);
          break;
        }
        cursor += b;
      }
      lastRoot = root;
      final beats = math.min(window, total - t);
      if (root == 0) {
        result.add((notes: const [], beats: beats));
        continue;
      }
      final pc = root % 12;
      final third = inTune.contains((pc + 4) % 12) ? 4 : (inTune.contains((pc + 3) % 12) ? 3 : 4);
      final base = 60 + pc; // around middle C
      result.add((notes: [_hz(base), _hz(base + third), _hz(base + 7)], beats: beats));
    }
    return result;
  }

  /// The chords broken into quick rising notes, an octave up.
  static List<(double, double)> _arpeggio(List<({List<double> notes, double beats})> chords) {
    final out = <(double, double)>[];
    for (final c in chords) {
      final steps = (c.beats / 0.5).round();
      for (var i = 0; i < steps; i++) {
        out.add(c.notes.isEmpty ? (0, 0.5) : (c.notes[i % c.notes.length] * 2, 0.5));
      }
    }
    return out;
  }

  static int _midi(double hz) => (69 + 12 * math.log(hz / 440) / math.ln2).round();
  static double _hz(int midi) => 440 * math.pow(2, (midi - 69) / 12).toDouble();

  /// Kick, clap and hi-hat, made from noise and falling tones. Lighter on the first time round.
  static void _drums(MusicTune tune, int pass, double passBeats, double beat, double at, Float32List out) {
    if (tune.drums == MusicDrums.none) return;
    final light = pass == 0;
    final meter = tune.meter;
    final sub = tune.drums == MusicDrums.race && !light ? 4 : 2; // hats per beat
    final random = math.Random(pass * 31 + 7);
    for (var step = 0; step < (passBeats * sub).round(); step++) {
      final b = step / sub;
      final onBeat = step % sub == 0;
      final beatInBar = (b.floor()) % meter;
      final time = at + b * beat;
      var kick = false, clap = false, hat = 0.0;
      switch (tune.drums) {
        case MusicDrums.none:
          break;
        case MusicDrums.soft:
          kick = onBeat && beatInBar == 0;
          hat = 0.35;
        case MusicDrums.pop:
          kick = onBeat && (beatInBar == 0 || beatInBar == 2);
          clap = onBeat && !light && (beatInBar == 1 || beatInBar == 3);
          hat = onBeat ? 0.5 : 0.8;
        case MusicDrums.march:
          kick = onBeat;
          clap = onBeat && !light && beatInBar.isOdd;
          hat = onBeat ? 0 : 0.6;
        case MusicDrums.waltz:
          kick = onBeat && beatInBar == 0;
          hat = onBeat && beatInBar != 0 ? 0.7 : 0;
        case MusicDrums.race:
          kick = onBeat;
          clap = onBeat && !light && beatInBar.isOdd;
          hat = onBeat ? 0.45 : 0.7;
      }
      if (kick) _kick(time, light ? 0.22 : 0.3, out);
      if (clap) _clap(time, random, out);
      if (hat > 0) _hat(time, hat * (light ? 0.6 : 1), random, out);
    }
  }

  static void _kick(double at, double level, Float32List out) {
    final start = (at * sampleRate).round();
    final count = (0.22 * sampleRate).round();
    var phase = 0.0;
    for (var i = 0; i < count; i++) {
      final t = i / sampleRate;
      phase += (45 + 75 * math.exp(-t * 28)) / sampleRate;
      out[(start + i) % out.length] += math.sin(2 * math.pi * phase) * math.exp(-t * 11) * level;
    }
  }

  static void _clap(double at, math.Random random, Float32List out) {
    final start = (at * sampleRate).round();
    final count = (0.16 * sampleRate).round();
    var low = 0.0;
    for (var i = 0; i < count; i++) {
      final t = i / sampleRate;
      final noise = random.nextDouble() * 2 - 1;
      low += 0.3 * (noise - low);
      final tone = math.sin(2 * math.pi * 200 * t) * math.exp(-t * 30) * 0.05;
      out[(start + i) % out.length] += (noise - low) * math.exp(-t * 20) * 0.1 + tone;
    }
  }

  static void _hat(double at, double level, math.Random random, Float32List out) {
    final start = (at * sampleRate).round();
    final count = (0.05 * sampleRate).round();
    var previous = 0.0;
    for (var i = 0; i < count; i++) {
      final t = i / sampleRate;
      final noise = random.nextDouble() * 2 - 1;
      out[(start + i) % out.length] += (noise - previous) * math.exp(-t * 70) * 0.035 * level;
      previous = noise;
    }
  }

  /// Reads "C5 F#4:1 Bb3:2 R:1" into pitches and lengths. A rest is 0 Hz; anything unreadable is skipped.
  static List<(double hz, double beats)> notes(String text) {
    const semitones = {'C': 0, 'D': 2, 'E': 4, 'F': 5, 'G': 7, 'A': 9, 'B': 11};
    final result = <(double, double)>[];
    for (final token in text.split(' ').where((t) => t.isNotEmpty)) {
      final parts = token.split(':');
      final name = parts.first;
      final beats = parts.length > 1 ? (double.tryParse(parts[1]) ?? 0.5) : 0.5;
      if (name == 'R') {
        result.add((0, beats));
        continue;
      }
      var semitone = semitones[name[0]];
      final octave = int.tryParse(name[name.length - 1]);
      if (semitone == null || octave == null) continue;
      if (name.contains('#')) semitone += 1;
      if (name.substring(1).contains('b')) semitone -= 1;
      final midi = 12 * (octave + 1) + semitone;
      result.add((440 * math.pow(2, (midi - 69) / 12).toDouble(), beats));
    }
    return result;
  }

  static void _render(_Sound voice, List<(double, double)> notes, double beat, double at, Float32List out,
      {List<({List<double> notes, double beats})>? chords}) {
    if (chords != null) {
      // Chord notes sound together: each chord's notes all start at the chord's time.
      var cursor = at;
      for (final c in chords) {
        for (final hz in c.notes) {
          _note(voice, hz, c.beats * beat, cursor, out);
        }
        cursor += c.beats * beat;
      }
      return;
    }
    var cursor = at;
    for (final (hz, beats) in notes) {
      if (hz > 0) _note(voice, hz, beats * beat, cursor, out);
      cursor += beats * beat;
    }
  }

  /// One note; anything past the end wraps round to the start, so the loop is seamless.
  static void _note(_Sound v, double hz, double noteDur, double at, Float32List out) {
    final startFrame = (at * sampleRate).toInt();
    final noteFrames = (noteDur * sampleRate).toInt();
    final attackFrames = (v.attack * sampleRate).toInt();
    final decayFrames = (noteDur * v.decay * sampleRate).toInt();
    final releaseFrames = math.min(0.06 * sampleRate, noteFrames * 0.15).toInt();
    for (var f = 0; f < noteFrames; f++) {
      final t = f / sampleRate;
      double env;
      if (f < attackFrames) {
        env = f / math.max(1, attackFrames);
      } else if (decayFrames > 0 && f < attackFrames + decayFrames) {
        env = 1.0 - (f - attackFrames) / decayFrames * (1.0 - v.sustain);
      } else if (f > noteFrames - releaseFrames) {
        env = v.sustain * (noteFrames - f) / math.max(1, releaseFrames);
      } else {
        env = v.sustain;
      }
      var sample = 0.0;
      for (var idx = 0; idx < v.harmonics.length; idx++) {
        final relAmp = v.harmonics[idx];
        if (relAmp == 0) continue;
        sample += relAmp * math.sin(2.0 * math.pi * hz * (idx + 1) * t);
      }
      out[(startFrame + f) % out.length] += sample * v.amplitude * math.max(0, env);
    }
  }
}

class _Sound {
  const _Sound(this.amplitude, this.attack, this.decay, this.sustain, this.harmonics);
  final double amplitude, attack, decay, sustain;
  final List<double> harmonics;

  _Sound scaled(double k) => _Sound(amplitude * k, attack, decay, sustain, harmonics);
}
