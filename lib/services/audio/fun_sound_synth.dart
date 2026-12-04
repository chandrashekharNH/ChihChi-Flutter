import 'dart:math' as math;
import 'dart:typed_data';

/// Cartoon sound effects, synthesized — no audio files required.
enum FunSound { pew, pop, tada, fanfare, wahWah, boing, honk, squeak, whoosh, giggle, crunch, screech, vroom, victory }

enum _Wave { sine, square, triangle, saw }

class FunSoundSynth {
  static const sampleRate = 44100;
  static final _random = math.Random(7);

  static double _wave(_Wave wave, double phase) {
    switch (wave) {
      case _Wave.sine:
        return math.sin(2 * math.pi * phase);
      case _Wave.square:
        return phase < 0.5 ? 1 : -1;
      case _Wave.triangle:
        return 4 * (phase - 0.5).abs() - 1;
      case _Wave.saw:
        return 2 * phase - 1;
    }
  }

  static Float32List render(FunSound sound) => Float32List.fromList(_render(sound));

  static List<double> _render(FunSound sound) {
    switch (sound) {
      case FunSound.pew:
        return _tone(0.18, _Wave.square, 0.18, (t) => 1500 * math.pow(280.0 / 1500.0, t / 0.18).toDouble(),
            (t) => math.exp(-t * 10));
      case FunSound.pop:
        return _balloonPop();
      case FunSound.tada:
        return _arpeggio(const [523.25, 659.25, 783.99, 1046.5], 0.08, 0.35, 0.3);
      case FunSound.fanfare:
        return _arpeggio(const [523.25, 659.25, 783.99, 1046.5, 783.99, 1046.5, 1318.5], 0.12, 0.6, 0.3);
      case FunSound.wahWah:
        return _sadTrombone();
      case FunSound.boing:
        return _tone(0.55, _Wave.triangle, 0.4,
            (t) => 170 + 170 * (1 - math.exp(-t * 7)) + 70 * math.sin(2 * math.pi * 13 * t) * math.exp(-t * 4),
            (t) => math.min(t / 0.005, 1) * math.exp(-t * 4.5));
      case FunSound.honk:
        final beep = _mix(_tone(0.15, _Wave.square, 0.12, (_) => 392, (t) => _gate(t, 0.15)),
            _tone(0.15, _Wave.square, 0.12, (_) => 494, (t) => _gate(t, 0.15)));
        return [...beep, ..._silence(0.06), ...beep];
      case FunSound.squeak:
        final one = _tone(0.2, _Wave.square, 0.12,
            (t) => 1100 + 700 * math.sin(math.pi * t / 0.2) + 60 * math.sin(2 * math.pi * 30 * t), (t) => _gate(t, 0.2));
        return [...one, ..._silence(0.05), ...one];
      case FunSound.whoosh:
        return _whoosh();
      case FunSound.giggle:
        final out = <double>[];
        for (var index = 0; index < 5; index++) {
          final base = 950.0 - index * 70;
          out.addAll(_tone(0.07, _Wave.sine, 0.35, (t) => base + 90 * math.sin(2 * math.pi * 28 * t), (t) => _gate(t, 0.07)));
          out.addAll(_silence(0.045));
        }
        return out;
      case FunSound.crunch:
        return _crunch();
      case FunSound.screech:
        return _screech();
      case FunSound.vroom:
        return _vroom();
      case FunSound.victory:
        return _victory();
    }
  }

  /// A car knock: a low thump with a short metallic crackle.
  static List<double> _crunch() {
    final count = (0.3 * sampleRate).toInt();
    final out = List<double>.filled(count, 0);
    var phase = 0.0, ring = 0.0, filtered = 0.0;
    for (var i = 0; i < count; i++) {
      final t = i / sampleRate;
      phase += (95 - 40 * t) / sampleRate;
      ring += 1730 / sampleRate;
      filtered += 0.35 * ((_random.nextDouble() * 2 - 1) - filtered);
      final thump = math.sin(2 * math.pi * phase) * math.exp(-t * 14);
      final crackle = filtered * math.exp(-t * 22) * (0.6 + 0.4 * math.sin(2 * math.pi * 47 * t));
      final metal = math.sin(2 * math.pi * ring) * math.exp(-t * 30) * 0.25;
      out[i] = (thump * 0.6 + crackle * 0.55 + metal) * math.min(1, t / 0.002);
    }
    return out;
  }

  /// Tyres squealing in a hard turn.
  static List<double> _screech() {
    const duration = 0.42;
    final count = (duration * sampleRate).toInt();
    final out = List<double>.filled(count, 0);
    var a = 0.0, b = 0.0, filtered = 0.0;
    for (var i = 0; i < count; i++) {
      final t = i / sampleRate;
      final hz = 1350 + 120 * math.sin(2 * math.pi * 9 * t) - 180 * t;
      a += hz / sampleRate;
      b += hz * 1.51 / sampleRate;
      filtered += 0.5 * ((_random.nextDouble() * 2 - 1) - filtered);
      final shape = math.min(1, t / 0.03) * math.min(1, (duration - t) / 0.12);
      out[i] = (math.sin(2 * math.pi * a) * 0.5 + math.sin(2 * math.pi * b) * 0.2 + filtered * 0.3) * shape * 0.28;
    }
    return out;
  }

  /// A boost: the engine note climbing fast, with a rush of air.
  static List<double> _vroom() {
    const duration = 0.7;
    final count = (duration * sampleRate).toInt();
    final out = List<double>.filled(count, 0);
    var phase = 0.0, filtered = 0.0;
    for (var i = 0; i < count; i++) {
      final t = i / sampleRate;
      final hz = 70 + 190 * (1 - math.exp(-t * 4));
      phase += hz / sampleRate;
      phase -= phase.floorToDouble();
      filtered += 0.08 * ((_random.nextDouble() * 2 - 1) - filtered);
      final shape = math.min(1, t / 0.03) * math.exp(-math.max(0, t - 0.35) * 6);
      final engine = (_wave(_Wave.saw, phase) * 0.5 + _wave(_Wave.square, (phase * 2) % 1) * 0.15) * (0.75 + 0.25 * math.sin(2 * math.pi * hz * 0.5 * t));
      out[i] = (engine * 0.3 + filtered * 1.2) * shape;
    }
    return out;
  }

  /// The finish: a quick rising fanfare over drum hits, ending on a big bright chord.
  static List<double> _victory() {
    const step = 0.11;
    final total = (2.6 * sampleRate).toInt();
    final out = List<double>.filled(total, 0);
    void note(double hz, double at, double length, double volume) {
      final start = (at * sampleRate).toInt();
      final count = (length * sampleRate).toInt();
      for (var i = 0; i < count && start + i < total; i++) {
        final t = i / sampleRate;
        final env = math.min(1, t / 0.006) * math.exp(-t * (length > 0.5 ? 1.6 : 7)) * math.min(1, (length - t) / 0.05);
        out[start + i] += (math.sin(2 * math.pi * hz * t) + 0.4 * _wave(_Wave.square, (hz * t) % 1) * 0.5 +
                0.25 * math.sin(4 * math.pi * hz * t)) *
            env *
            volume;
      }
    }

    void kick(double at) {
      final start = (at * sampleRate).toInt();
      var phase = 0.0;
      for (var i = 0; i < (0.25 * sampleRate).toInt() && start + i < total; i++) {
        final t = i / sampleRate;
        phase += (45 + 80 * math.exp(-t * 28)) / sampleRate;
        out[start + i] += math.sin(2 * math.pi * phase) * math.exp(-t * 10) * 0.35;
      }
    }

    const run = [392.0, 523.25, 659.25, 783.99, 659.25, 783.99];
    for (var i = 0; i < run.length; i++) {
      note(run[i], i * step, step * 1.4, 0.2);
    }
    final hit = run.length * step;
    for (final at in [0.0, step * 2, step * 4, hit]) {
      kick(at);
    }
    // The last chord: C major, ringing out.
    for (final hz in const [523.25, 659.25, 783.99, 1046.5]) {
      note(hz, hit, 1.9, 0.12);
    }
    final peak = out.fold<double>(0, (m, v) => math.max(m, v.abs()));
    return peak > 0.9 ? [for (final v in out) v * 0.9 / peak] : out;
  }

  /// One second of steady engine hum at `hz` (a whole number, so the second loops without a click).
  static Float32List engineLoop(int hz) {
    final count = sampleRate;
    final out = Float32List(count);
    for (var i = 0; i < count; i++) {
      final t = i / sampleRate;
      var v = 0.0;
      // A few harmonics, the odd ones stronger: a soft, buzzy motor.
      const weights = [1.0, 0.35, 0.55, 0.2, 0.3, 0.1];
      for (var h = 0; h < weights.length; h++) {
        v += weights[h] * math.sin(2 * math.pi * hz * (h + 1) * t);
      }
      // The cylinders' beat: a gentle pulse at half the note.
      final pulse = 0.8 + 0.2 * math.sin(2 * math.pi * (hz ~/ 2) * t);
      out[i] = v * pulse * 0.16;
    }
    return out;
  }

  static List<double> _tone(double duration, _Wave wave, double volume, double Function(double) frequency,
      double Function(double) envelope) {
    final count = (duration * sampleRate).toInt();
    final out = List<double>.filled(count, 0);
    var phase = 0.0;
    for (var index = 0; index < count; index++) {
      final t = index / sampleRate;
      phase += frequency(t) / sampleRate;
      phase -= phase.floorToDouble();
      out[index] = _wave(wave, phase) * envelope(t) * volume;
    }
    return out;
  }

  /// Short attack and release so notes don't click.
  static double _gate(double t, double duration) => math.max(0, math.min(t / 0.005, 1) * math.min((duration - t) / 0.03, 1));

  static List<double> _silence(double duration) => List<double>.filled((duration * sampleRate).toInt(), 0);

  static List<double> _mix(List<double> a, List<double> b) => List<double>.generate(
      math.max(a.length, b.length), (i) => (i < a.length ? a[i] : 0) + (i < b.length ? b[i] : 0));

  static List<double> _arpeggio(List<double> notes, double step, double hold, double volume) {
    final out = <double>[];
    for (var index = 0; index < notes.length; index++) {
      final hz = notes[index];
      final duration = index == notes.length - 1 ? hold : step;
      out.addAll(_mix(
        _tone(duration, _Wave.triangle, volume, (_) => hz, (t) => _gate(t, duration) * math.exp(-t * 2)),
        _tone(duration, _Wave.sine, volume * 0.4, (_) => hz * 2, (t) => _gate(t, duration) * math.exp(-t * 6)),
      ));
    }
    return out;
  }

  static List<double> _balloonPop() {
    final count = (0.12 * sampleRate).toInt();
    final out = List<double>.filled(count, 0);
    var phase = 0.0;
    for (var index = 0; index < count; index++) {
      final t = index / sampleRate;
      final noise = (_random.nextDouble() * 2 - 1) * math.exp(-t * 55);
      phase += 150 / sampleRate;
      final thump = math.sin(2 * math.pi * phase) * math.exp(-t * 30);
      out[index] = noise * 0.6 + thump * 0.5;
    }
    return out;
  }

  static List<double> _sadTrombone() {
    const notes = [(349.23, 0.2), (329.63, 0.2), (311.13, 0.55)];
    final out = <double>[];
    for (var index = 0; index < notes.length; index++) {
      final (hz, duration) = notes[index];
      final isLast = index == notes.length - 1;
      out.addAll(_tone(duration, _Wave.saw, 0.13, (t) => hz + (isLast ? 7 * math.sin(2 * math.pi * 6 * t) : 0),
          (t) => _gate(t, duration)));
    }
    return out;
  }

  static List<double> _whoosh() {
    const duration = 0.45;
    final count = (duration * sampleRate).toInt();
    final out = List<double>.filled(count, 0);
    var filtered = 0.0;
    for (var index = 0; index < count; index++) {
      final t = index / sampleRate;
      final shape = math.sin(math.pi * t / duration);
      final cutoff = 0.02 + 0.25 * shape;
      filtered += cutoff * ((_random.nextDouble() * 2 - 1) - filtered);
      out[index] = filtered * shape * 1.4;
    }
    return out;
  }
}
