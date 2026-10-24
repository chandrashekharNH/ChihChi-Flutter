import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import '../../core/ui/palette.dart';
import '../../core/ui/seeded_random.dart';
import '../../domain/models/app_language.dart';
import '../../domain/models/catch_letter_level.dart';
import '../../features/turbo_race/turbo_race_content.dart';
import '../../features/turbo_race/turbo_race_learning.dart';
import '../../features/turbo_race/turbo_race_simulation.dart';
import '../../features/turbo_race/turbo_track.dart';
import '../engine/draw.dart';
import '../engine/game_scene.dart';

const _up = V3(0, 1, 0);

/// A kind of scenery beside the road (also built by the 3D world, `TurboRaceWorld3D`).
enum TurboPropKind { house, tree, bush, tower, parkedCar, lamp, trafficLight, pillar }

/// One piece of scenery: where it stands, which way it faces (towards the road) and its size.
class TurboProp {
  TurboProp(this.kind, this.position, this.forward, {this.width = 0, this.height = 0, this.depth = 0, this.color = const Color(0xFFFFFFFF), this.seed = 0});
  final TurboPropKind kind;
  final V3 position;
  final V3 forward;
  final double width, height, depth;
  final Color color;
  final int seed;

  /// How far it reaches from its middle along the ground (a circle around the whole footprint).
  double get reach => switch (kind) {
        TurboPropKind.house => math.sqrt(width * width + depth * depth) / 2 + 0.5,
        TurboPropKind.tower => math.sqrt(width * width + depth * depth) / 2,
        TurboPropKind.tree => 2.6,
        TurboPropKind.bush => 1.3,
        TurboPropKind.parkedCar => 2.1,
        TurboPropKind.lamp => 0.3, // the pole; its arm reaches over the kerb 6 m up
        TurboPropKind.trafficLight => 0.5,
        TurboPropKind.pillar => 0.9,
      };

  /// The highest point, roughly.
  double get top => switch (kind) {
        TurboPropKind.house => height + 2.6,
        TurboPropKind.tree => height + 5,
        TurboPropKind.bush => 1.5,
        TurboPropKind.parkedCar => 1.6,
        TurboPropKind.lamp => 6,
        TurboPropKind.trafficLight => 5.7,
        _ => height,
      };

  TurboProp placed(V3 at, V3 facing) =>
      TurboProp(kind, at, facing, width: width, height: height, depth: depth, color: color, seed: seed);
}

class _GateView {
  _GateView(this.progress, this.challenge);
  final double progress;
  final TurboChallenge challenge;
  double age = 0;
  int? choice;
  double resolvedAge = 0;
  bool get resolved => choice != null;
}

class _Confetti {
  _Confetti(this.position, this.velocity, this.color);
  Offset position, velocity;
  final Color color;
  double age = 0;
}

/// A spark (bright, short-lived) or a puff of tyre smoke, in the world.
class _Bit {
  _Bit(this.position, this.velocity, this.life, {this.smoke = false});
  V3 position, velocity;
  final double life;
  final bool smoke;
  double age = 0;
}

/// A point in camera space.
class _C {
  const _C(this.x, this.y, this.z);
  final double x, y, z;
}

/// Draws a Turbo Race with a chase camera: sky, hills or skyline, the road with kerbs and barriers,
/// scenery, cars, learning gates, stars and boost pads, all projected from 3D and drawn far to near.
/// It only shows what `TurboRaceSimulation` computes; the rules live there and in the ViewModel.
class TurboRaceScene extends GameScene {
  TurboRaceScene(this.race, this.simulation, this.language) : track = simulation.track {
    _buildScenery();
  }

  final TurboRaceDefinition race;
  final TurboRaceSimulation simulation;
  final TurboTrack track;
  AppLanguage language;

  /// Called every frame with real seconds; the ViewModel runs the race from here.
  void Function(double dt)? onFrame;

  /// The child's own character's face for ChihChi's car, when they made one.
  Image? playerFace;

  /// Steering for the front wheels (−1…1), set by the ViewModel.
  double steer = 0;

  /// True when a real 3D world (`TurboRaceWorld3D`) is drawn underneath: this scene then draws
  /// only what sits on top of it (gates, stars, name tags, flames, sparks, confetti) with the same
  /// camera. Set before the first frame.
  bool world3D = false;

  // Camera
  V3 _camPos = const V3(0, 3, 10);
  V3 _f = const V3(0, 0, -1), _r = const V3(1, 0, 0), _u = _up;
  double _focal = 400;
  double _fovExtra = 0;
  bool _hasCamera = false;
  bool introMode = true;
  double introProgress = 0;

  static const _near = 0.3;
  /// Slow TVs: see about half as far and draw the road in coarser pieces, so each frame has about
  /// half the shapes. Set before the first frame.
  bool lowDetail = false;
  double get _detail => lowDetail ? 0.55 : 1.0;

  late final double _fogStart = (race.sky == TurboSky.sunset ? 70 : 95) * _detail;
  late final double _fogEnd = (race.sky == TurboSky.sunset ? 280 : 330) * _detail;

  final List<TurboProp> _props = [];
  final Map<int, _GateView> _gates = {};
  final Map<int, double> _collecting = {};
  final List<_Confetti> _confetti = [];
  double _hop = 0;
  final _random = math.Random();
  final List<_Bit> _bits = [];
  double _shake = 0;
  double _smokeTimer = 0;
  double _sparkTimer = 0;

  // Colours
  late final (Color, Color) _sky = switch (race.sky) {
    TurboSky.sunny => (rgb(0.12, 0.48, 1), rgb(0.72, 0.9, 1)),
    TurboSky.bright => (rgb(0.18, 0.58, 1), rgb(0.82, 0.95, 1)),
    TurboSky.cloudy => (rgb(0.42, 0.56, 0.74), rgb(0.8, 0.86, 0.92)),
    TurboSky.sunset => (rgb(0.32, 0.18, 0.62), rgb(1, 0.58, 0.32)),
  };
  Color get _horizon => _sky.$2;
  late final Color _ground = switch (race.environment) {
    TurboEnvironment.suburbs => rgb(0.36, 0.72, 0.28),
    TurboEnvironment.downtown => rgb(0.6, 0.63, 0.62),
    TurboEnvironment.busyCity => rgb(0.56, 0.6, 0.6),
    TurboEnvironment.cityBridge => rgb(0.4, 0.7, 0.32),
    TurboEnvironment.sunsetCity => rgb(0.52, 0.48, 0.5),
  };
  bool get _isCity => race.environment != TurboEnvironment.suburbs && race.environment != TurboEnvironment.cityBridge;
  static final _lightDir = const V3(0.45, 0.85, 0.3).normalized;

  // Scenery (built once, like the iOS world builder)

  void _buildScenery() {
    final env = race.environment;
    final seed = track.length.round() + switch (env) {
      TurboEnvironment.suburbs => 11,
      TurboEnvironment.downtown => 23,
      TurboEnvironment.busyCity => 37,
      TurboEnvironment.cityBridge => 41,
      TurboEnvironment.sunsetCity => 53,
    };
    final g = SeededRandom(seed);
    final spacing = env == TurboEnvironment.suburbs ? 16.0 : 20.0;
    // Every 2 m of road, so a building can't slip in between two checked points.
    final roadPoints = track.samples(2);
    // How far a spot is from the nearest road centre at ground level (raised road is skipped:
    // things may stand under a bridge, never on a road at their own height).
    double roadDistance(V3 spot, {double below = double.infinity}) {
      var best = double.infinity;
      for (final p in roadPoints) {
        if (p.y >= below) continue;
        final dx = p.x - spot.x, dz = p.z - spot.z;
        best = math.min(best, dx * dx + dz * dz);
      }
      return math.sqrt(best);
    }

    // The barrier stands at halfWidth + 2.6; nothing may reach closer to the road than this.
    const keepOut = TurboTrack.halfWidth + 3.4;
    for (var d = 10.0; d < track.length; d += spacing) {
      for (final side in const [-1.0, 1.0]) {
        final roll = g.next();
        final prop = _prop(roll, g, V3.zero, V3.zero);
        if (prop == null) continue;
        // Placed by its own size: the whole building stays off the road, not just its middle.
        final reach = prop.reach;
        final offset = keepOut + reach + 0.5 + g.next() * 10;
        final base = track.centre(d) + track.right(d) * (side * offset);
        final spot = V3(base.x, 0, base.z);
        // Where the track bends back on itself another stretch of road can be close: skip those.
        if (roadDistance(spot, below: prop.top + 1) < keepOut + reach) continue;
        // Face the road.
        _props.add(prop.placed(spot, track.right(d) * -side));
      }
      // Street lamps and traffic lights just outside the barrier in city races.
      if (env != TurboEnvironment.suburbs && d.toInt() % 60 < spacing.toInt()) {
        final side = (d / 60).floor().isEven ? 1.0 : -1.0;
        final spot = track.position(d, side * (TurboTrack.halfWidth + 3.4));
        final ground = V3(spot.x, 0, spot.z);
        if (roadDistance(ground, below: 7) >= TurboTrack.halfWidth + 3.0) {
          _props.add(TurboProp(env == TurboEnvironment.busyCity ? TurboPropKind.trafficLight : TurboPropKind.lamp, ground,
              track.right(d) * -side));
        }
      }
    }
    // Pillars under raised road, never standing in a lower stretch of road.
    for (var d = 0.0; d < track.length; d += 14) {
      final c = track.centre(d);
      if (c.y > 1.5) {
        for (final side in const [-1.0, 1.0]) {
          final p = track.position(d, side * (TurboTrack.halfWidth - 1));
          final ground = V3(p.x, 0, p.z);
          if (roadDistance(ground, below: c.y - 3) < TurboTrack.halfWidth + 1.5) continue;
          _props.add(TurboProp(TurboPropKind.pillar, ground, track.forward(d), height: c.y));
        }
      }
    }
  }

  /// Each piece of scenery's ground footprint (centre, radius) and height, for tests. Bridge
  /// pillars are listed apart: they stand under raised road on purpose.
  List<(V3, double, double)> get sceneryFootprints =>
      [for (final p in _props) if (p.kind != TurboPropKind.pillar) (p.position, p.reach, p.top)];
  /// Every piece of scenery, for the 3D world.
  List<TurboProp> get props => List.unmodifiable(_props);

  /// The camera this frame (for the 3D world to match): where it is, the unit direction it looks
  /// in, and its vertical field of view in radians.
  V3 get cameraPosition => _camPos;
  V3 get cameraForward => _f;
  double get verticalFov => size.isEmpty ? 1 : 2 * math.atan(size.height / 2 / _focal);

  /// How high ChihChi's car is hopping right now (a right answer), in metres.
  double get playerHop => _hop > 0 ? 0.8 * math.sin((1 - _hop / 0.4) * math.pi) : 0;

  /// How much the view shakes right now (0 = still), and the shake's sideways and up offsets in
  /// screen points.
  Offset get shakeOffset {
    if (_shake <= 0) return Offset.zero;
    final amount = _shake / 0.35 * 7;
    return Offset(math.sin(time * 90) * amount, math.cos(time * 77) * amount * 0.6);
  }

  List<(V3, double)> get pillarFootprints =>
      [for (final p in _props) if (p.kind == TurboPropKind.pillar) (p.position, p.height)];

  TurboProp? _prop(double roll, SeededRandom g, V3 spot, V3 facing) {
    TurboProp house() => TurboProp(TurboPropKind.house, spot, facing,
        width: 7 + g.next() * 3,
        depth: 7 + g.next() * 2,
        height: 4.2,
        color: [rgb(1, 0.85, 0.7), rgb(0.75, 0.88, 1), rgb(1, 0.95, 0.75), rgb(0.85, 1, 0.85)][(g.next() * 4).floor() % 4]);
    TurboProp tree() => TurboProp(TurboPropKind.tree, spot, facing, height: 3 + g.next() * 2, color: rgb(0.2, 0.55 + g.next() * 0.15, 0.22));
    TurboProp tower(double minH, double maxH) {
      final h = minH + g.next() * (maxH - minH);
      final w = 9 + g.next() * 7;
      return TurboProp(TurboPropKind.tower, spot, facing,
          width: w,
          depth: w,
          height: h,
          seed: (g.next() * 3).floor(),
          color: [rgb(0.55, 0.6, 0.7), rgb(0.75, 0.7, 0.62), rgb(0.45, 0.5, 0.6), rgb(0.85, 0.82, 0.78)][(g.next() * 4).floor() % 4]);
    }

    switch (race.environment) {
      case TurboEnvironment.suburbs:
        return roll < 0.45 ? house() : roll < 0.9 ? tree() : TurboProp(TurboPropKind.bush, spot, facing);
      case TurboEnvironment.downtown:
      case TurboEnvironment.sunsetCity:
        return roll < 0.8 ? tower(18, 55) : tree();
      case TurboEnvironment.busyCity:
        return roll < 0.7
            ? tower(10, 30)
            : roll < 0.85
                ? TurboProp(TurboPropKind.parkedCar, spot, facing,
                    color: [rgb(1, 0.23, 0.19), rgb(0, 0.48, 1), rgb(1, 0.8, 0), rgb(0.2, 0.78, 0.35), rgb(1, 1, 1)][(g.next() * 5).floor() % 5])
                : tree();
      case TurboEnvironment.cityBridge:
        return roll < 0.5 ? tree() : roll < 0.8 ? house() : null;
    }
  }

  // Events from the ViewModel

  void showGate(int index, double progress, TurboChallenge challenge) => _gates[index] = _GateView(progress, challenge);

  /// Green for the right choice (it pops), red for a wrong one, then the gate fades away.
  void resolveGate(int index, int choice, int correctIndex) {
    final gate = _gates[index];
    if (gate == null) return;
    gate.choice = choice;
    gate.resolvedAge = 0;
    if (choice == correctIndex) hop();
  }

  void collectPickup(int index) => _collecting[index] = 0;

  void hop() => _hop = 0.4;

  /// A knock against another car or the wall: the harder the knock, the more the view shakes and
  /// the more sparks fly, from the side that was hit (`side` −1 left, 1 right, 0 the nose).
  void bump([double strength = 0.6, double side = 0]) {
    if (!reduceMotion) _shake = math.max(_shake, 0.1 + 0.25 * strength);
    final car = simulation.player;
    final at = side == 0 ? track.position(car.progress + 2.0, car.lateral) : track.position(car.progress + 0.4, car.lateral + side * 1.2);
    _sparks(at, ((lowDetail ? 8 : 18) * (0.4 + strength)).round());
  }

  void _sparks(V3 at, int count) {
    for (var i = 0; i < count; i++) {
      final a = _random.nextDouble() * 2 * math.pi;
      final speed = 3 + _random.nextDouble() * 6;
      _bits.add(_Bit(at + const V3(0, 0.5, 0), V3(math.cos(a) * speed, 2 + _random.nextDouble() * 4, math.sin(a) * speed),
          0.35 + _random.nextDouble() * 0.3));
    }
  }

  /// Every frame: smoke from the back tyres in a hard lane change, sparks scraping the wall.
  void _updateEffects(double dt) {
    _shake = math.max(0, _shake - dt);
    for (final b in _bits) {
      b.age += dt;
      if (b.smoke) {
        b.position = b.position + b.velocity * dt;
      } else {
        b.velocity = b.velocity + V3(0, -14 * dt, 0);
        b.position = b.position + b.velocity * dt;
      }
    }
    _bits.removeWhere((b) => b.age >= b.life);
    if (introMode) return;
    final car = simulation.player;
    final f = track.forward(car.progress), r = track.right(car.progress);
    final base = track.position(car.progress, car.lateral);
    _smokeTimer -= dt;
    if (car.lateralVelocity.abs() > 7 && car.speed > 6 && _smokeTimer <= 0) {
      _smokeTimer = lowDetail ? 0.12 : 0.05;
      for (final x in const [-1.0, 1.0]) {
        _bits.add(_Bit(base + r * x + f * -1.6 + const V3(0, 0.3, 0),
            V3((_random.nextDouble() - 0.5), 0.8 + _random.nextDouble() * 0.6, (_random.nextDouble() - 0.5)) - f * 1.5,
            0.7,
            smoke: true));
      }
    }
    _sparkTimer -= dt;
    if (simulation.playerOnWall && car.speed > 4 && _sparkTimer <= 0) {
      _sparkTimer = lowDetail ? 0.1 : 0.04;
      final side = car.lateral > 0 ? 1.0 : -1.0;
      _sparks(base + r * (side * 1.2) + f * (_random.nextDouble() * 2 - 1), lowDetail ? 2 : 4);
    }
  }

  void _drawEffects(Canvas canvas) {
    for (final b in _bits) {
      final c = _cam(b.position);
      if (c.z < _near) continue;
      final s = _proj(c);
      final k = _focal / c.z;
      final left = 1 - b.age / b.life;
      if (b.smoke) {
        final radius = (0.4 + b.age * 1.6) * k;
        canvas.drawCircle(s, radius, Draw.fill(Color.fromRGBO(235, 235, 240, 0.45 * left)));
      } else {
        final tail = _cam(b.position - b.velocity * 0.035);
        if (tail.z < _near) continue;
        canvas.drawLine(
            s,
            _proj(tail),
            Paint()
              ..color = Color.lerp(const Color(0xFFFFF6B0), const Color(0xFFFF7A00), 1 - left)!
              ..strokeWidth = math.max(1.5, 0.06 * k)
              ..strokeCap = StrokeCap.round);
      }
    }
    // Speed lines round the edges while boosting.
    if (!reduceMotion && simulation.player.boostTime > 0 && !introMode) {
      final centre = size.center(Offset.zero);
      final reach = size.longestSide * 0.62;
      final line = Paint()
        ..strokeWidth = 2.5
        ..strokeCap = StrokeCap.round;
      final count = lowDetail ? 10 : 18;
      for (var i = 0; i < count; i++) {
        final a = i * 2 * math.pi / count + (i * 0.37) % 0.3;
        final phase = (time * 2.6 + i * 0.29) % 1;
        final from = 0.55 + phase * 0.35;
        final dir = Offset(math.cos(a), math.sin(a) * 0.7);
        line.color = Color.fromRGBO(255, 255, 255, 0.5 * (1 - phase));
        canvas.drawLine(centre + dir * (reach * from), centre + dir * (reach * (from + 0.12)), line);
      }
    }
  }

  /// Confetti over ChihChi's car.
  void celebrate() {
    hop();
    final car = simulation.player;
    final p = _screen(track.position(car.progress, car.lateral) + const V3(0, 2, 0));
    final origin = p ?? Offset(size.width / 2, size.height * 0.6);
    for (var i = 0; i < (lowDetail ? 50 : 140); i++) {
      final a = -math.pi / 2 + (_random.nextDouble() - 0.5) * 1.9;
      final speed = 300 + _random.nextDouble() * 500;
      _confetti.add(_Confetti(origin, Offset(math.cos(a), math.sin(a)) * speed,
          Draw.hsv(_random.nextDouble(), 0.75, 1)));
    }
  }

  // Frame

  @override
  void resize(Size newSize) => _updateFocal();

  void _updateFocal() {
    if (size.isEmpty) return;
    final portrait = size.height > size.width;
    final fov = (portrait ? 80.0 : 62.0) + _fovExtra;
    _focal = (portrait ? size.width / 2 : size.height / 2) / math.tan(fov / 2 * math.pi / 180);
  }

  @override
  void update(double dt) {
    onFrame?.call(dt);
    for (final g in _gates.values) {
      g.age += dt;
      if (g.resolved) g.resolvedAge += dt;
    }
    _gates.removeWhere((_, g) => g.resolved && g.resolvedAge > 1.6);
    for (final k in [..._collecting.keys]) {
      _collecting[k] = _collecting[k]! + dt;
    }
    _hop = math.max(0, _hop - dt);
    for (final c in [..._confetti]) {
      c.age += dt;
      c.velocity += Offset(0, 700 * dt);
      c.position += c.velocity * dt;
      if (c.age > 2.2) _confetti.remove(c);
    }
    _updateEffects(dt);
    if (introMode) {
      _introCamera(introProgress);
    } else {
      _followPlayer(dt);
    }
    repaint();
  }

  void _setCamera(V3 position, V3 target) {
    _camPos = position;
    _f = (target - position).normalized;
    _r = _f.cross(_up).normalized;
    _u = _r.cross(_f);
  }

  /// Trail along the road itself, so on tight bends the camera stays over the track.
  void _followPlayer(double dt) {
    final car = simulation.player;
    final position = track.position(car.progress, car.lateral);
    final forward = track.forward(car.progress);
    final speedShare = math.min(1.4, car.speed / math.max(simulation.topSpeed, 1));
    // Up above and behind the driver, looking down the road past the car.
    final behind = track.position(car.progress - (8.5 + speedShare * 2.2), car.lateral * 0.75);
    final target = behind + V3(0, 4.4 + speedShare * 0.5, 0);
    final blend = dt > 0 ? 1 - math.exp(-dt * 7) : 1.0;
    final next = _hasCamera ? _camPos + (target - _camPos) * blend : target;
    _hasCamera = true;
    _setCamera(next, position + forward * 14 + const V3(0, 0.6, 0));
    // A wider view while boosting feels faster (not with Reduce Motion).
    final wanted = !reduceMotion && car.boostTime > 0 ? 12.0 : 0.0;
    _fovExtra += (wanted - _fovExtra) * math.min(1, dt * 4);
    _updateFocal();
  }

  /// Before the countdown: the camera sweeps from in front of ChihChi's car round to behind it.
  void _introCamera(double t) {
    final car = simulation.player;
    final position = track.position(car.progress, car.lateral);
    final forward = track.forward(car.progress), right = track.right(car.progress);
    final eased = 0.5 - math.cos(math.min(1, t) * math.pi) / 2;
    final angle = eased * math.pi;
    final radius = 13 - eased * 5;
    final offset = forward * (math.cos(angle) * radius) + right * (math.sin(angle) * radius * 0.8);
    _setCamera(position + offset + V3(0, 4.2 - eased * 1.1, 0), position + const V3(0, 1, 0));
    _hasCamera = true;
    _updateFocal();
  }

  // Projection

  _C _cam(V3 p) {
    final v = p - _camPos;
    return _C(v.dot(_r), v.dot(_u), v.dot(_f));
  }

  Offset _proj(_C c) => Offset(size.width / 2 + c.x * _focal / c.z, size.height / 2 - c.y * _focal / c.z);

  Offset? _screen(V3 p) {
    final c = _cam(p);
    return c.z < _near ? null : _proj(c);
  }

  Color _fog(Color c, double depth) {
    final t = ((depth - _fogStart) / (_fogEnd - _fogStart)).clamp(0.0, 1.0);
    return t <= 0 ? c : Color.lerp(c, _horizon, t)!;
  }

  final _paint = Paint()..isAntiAlias = true;

  // Slow TVs: polygons queued as coloured triangles and drawn together (see _flush).
  Float32List _batchPoints = Float32List(6 * 4096);
  Int32List _batchColours = Int32List(3 * 4096);
  int _batchCount = 0; // vertices queued
  final _batchPaint = Paint();

  void _queueTriangle(double ax, double ay, double bx, double by, double cx, double cy, int colour) {
    if ((_batchCount + 3) * 2 > _batchPoints.length) {
      _batchPoints = Float32List(_batchPoints.length * 2)..setAll(0, _batchPoints);
      _batchColours = Int32List(_batchColours.length * 2)..setAll(0, _batchColours);
    }
    final i = _batchCount * 2;
    _batchPoints[i] = ax;
    _batchPoints[i + 1] = ay;
    _batchPoints[i + 2] = bx;
    _batchPoints[i + 3] = by;
    _batchPoints[i + 4] = cx;
    _batchPoints[i + 5] = cy;
    _batchColours[_batchCount] = colour;
    _batchColours[_batchCount + 1] = colour;
    _batchColours[_batchCount + 2] = colour;
    _batchCount += 3;
  }

  static double _avgDepth(List<_C> points) {
    var sum = 0.0;
    for (final p in points) {
      sum += p.z;
    }
    return sum / points.length;
  }

  /// Draws every queued triangle in one call, keeping their order (far to near). Called before
  /// anything that isn't a polygon is drawn, so overlaps stay right.
  void _flush(Canvas canvas) {
    if (_batchCount == 0) return;
    final vertices = Vertices.raw(
      VertexMode.triangles,
      Float32List.sublistView(_batchPoints, 0, _batchCount * 2),
      colors: Int32List.sublistView(_batchColours, 0, _batchCount),
    );
    canvas.drawVertices(vertices, BlendMode.dst, _batchPaint);
    vertices.dispose();
    _batchCount = 0;
  }

  /// Fills a 3D polygon, clipped at the near plane and softened by fog.
  void _poly(Canvas canvas, List<V3> points, Color color, {double opacity = 1}) {
    if (lowDetail && _polyFast(points, color, opacity)) return;
    final cam = [for (final p in points) _cam(p)];
    var clipped = cam;
    if (cam.any((c) => c.z < _near)) {
      clipped = [];
      for (var i = 0; i < cam.length; i++) {
        final a = cam[i], b = cam[(i + 1) % cam.length];
        final aIn = a.z >= _near, bIn = b.z >= _near;
        if (aIn) clipped.add(a);
        if (aIn != bIn) {
          final t = (_near - a.z) / (b.z - a.z);
          clipped.add(_C(a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t, _near));
        }
      }
      if (clipped.length < 3) return;
    }
    var depth = 0.0;
    if (lowDetail) {
      // Partly behind the camera (rare): clipped above, queued here.
      // Slow TVs: queue the shape as triangles; all queued shapes are drawn in one call (in order).
      final colour = _fog(color, _avgDepth(clipped)).withValues(alpha: color.a * opacity).toARGB32();
      final first = _proj(clipped[0]);
      var previous = _proj(clipped[1]);
      for (var i = 2; i < clipped.length; i++) {
        final next = _proj(clipped[i]);
        _queueTriangle(first.dx, first.dy, previous.dx, previous.dy, next.dx, next.dy, colour);
        previous = next;
      }
      return;
    }
    final path = Path();
    for (var i = 0; i < clipped.length; i++) {
      final s = _proj(clipped[i]);
      depth += clipped[i].z;
      i == 0 ? path.moveTo(s.dx, s.dy) : path.lineTo(s.dx, s.dy);
    }
    path.close();
    _paint
      ..style = PaintingStyle.fill
      ..color = _fog(color, depth / clipped.length).withValues(alpha: color.a * opacity);
    canvas.drawPath(path, _paint);
  }

  /// The common case on slow TVs: every corner is in front of the camera. Projects straight into
  /// the triangle queue. False if the shape needs clipping (the general path handles it).
  bool _polyFast(List<V3> points, Color color, double opacity) {
    final n = points.length;
    if (n > 8) return false;
    final xs = _fastX, ys = _fastY;
    var depth = 0.0;
    final cx = size.width / 2, cy = size.height / 2;
    for (var i = 0; i < n; i++) {
      final p = points[i];
      final vx = p.x - _camPos.x, vy = p.y - _camPos.y, vz = p.z - _camPos.z;
      final z = vx * _f.x + vy * _f.y + vz * _f.z;
      if (z < _near) return false;
      final x = vx * _r.x + vy * _r.y + vz * _r.z;
      final y = vx * _u.x + vy * _u.y + vz * _u.z;
      final k = _focal / z;
      xs[i] = cx + x * k;
      ys[i] = cy - y * k;
      depth += z;
    }
    final colour = _fog(color, depth / n).withValues(alpha: color.a * opacity).toARGB32();
    for (var i = 2; i < n; i++) {
      _queueTriangle(xs[0], ys[0], xs[i - 1], ys[i - 1], xs[i], ys[i], colour);
    }
    return true;
  }

  final _fastX = Float64List(8), _fastY = Float64List(8);

  static const _ovalSides = 12;
  static final _ovalCos = [for (var i = 0; i <= _ovalSides; i++) math.cos(i * 2 * math.pi / _ovalSides)];
  static final _ovalSin = [for (var i = 0; i <= _ovalSides; i++) math.sin(i * 2 * math.pi / _ovalSides)];

  /// An oval as a 12-sided fan of triangles in the queue (slow TVs).
  void _queueOval(Offset c, double rx, double ry, int colour) {
    for (var i = 0; i < _ovalSides; i++) {
      _queueTriangle(c.dx, c.dy, c.dx + rx * _ovalCos[i], c.dy + ry * _ovalSin[i], c.dx + rx * _ovalCos[i + 1],
          c.dy + ry * _ovalSin[i + 1], colour);
    }
  }

  Color _shade(Color c, V3 normal) {
    final light = 0.62 + 0.38 * math.max(0, normal.dot(_lightDir));
    return Draw.adjusted(c, light);
  }

  /// A box standing on `base`, facing `forward`. Only faces turned to the camera are drawn.
  void _box(Canvas canvas, V3 base, V3 forward, double width, double height, double length, Color color,
      {Color? top, double lift = 0, double opacity = 1, void Function(List<V3> face, V3 normal)? onFace}) {
    final f = forward, r = V3(-f.z, 0, f.x);
    final hw = width / 2, hl = length / 2;
    // The eight corners, worked out once and shared by the faces.
    final bx = base.x, by = base.y + lift, bz = base.z;
    V3 corner(double x, double y, double z) => V3(bx + r.x * x + f.x * z, by + y + f.y * z, bz + r.z * x + f.z * z);
    final lbb = corner(-hw, 0, -hl), rbb = corner(hw, 0, -hl), rbf = corner(hw, 0, hl), lbf = corner(-hw, 0, hl);
    final ltb = corner(-hw, height, -hl), rtb = corner(hw, height, -hl), rtf = corner(hw, height, hl), ltf = corner(-hw, height, hl);
    final faces = <(List<V3>, V3, bool)>[
      ([ltb, rtb, rtf, ltf], _up, true),
      ([lbf, rbf, rtf, ltf], f, false),
      ([rbb, lbb, ltb, rtb], f * -1, false),
      ([rbf, rbb, rtb, rtf], r, false),
      ([lbb, lbf, ltf, ltb], r * -1, false),
    ];
    for (final (pts, normal, isTop) in faces) {
      final centre = (pts[0] + pts[2]) * 0.5;
      if (normal.dot(_camPos - centre) <= 0) continue;
      _poly(canvas, pts, _shade(isTop ? (top ?? color) : color, normal), opacity: opacity);
      onFace?.call(pts, normal);
    }
  }

  // Render

  @override
  void render(Canvas canvas) {
    if (size.isEmpty) return;
    final shaking = _shake > 0;
    if (shaking) {
      canvas.save();
      final shake = shakeOffset;
      canvas.translate(shake.dx, shake.dy);
    }
    if (!world3D) {
      _drawSky(canvas);
      _drawRoad(canvas);
      _drawPads(canvas);
    }

    final items = <(double, void Function())>[];
    void add(V3 at, void Function() draw) {
      final c = _cam(at);
      if (c.z > -12 && c.z < _fogEnd + 40) items.add((c.z, draw));
    }

    // Scenery off to the sides of the view can't be seen: skip it before doing any work for it.
    final sideLimit = size.width / 2 / _focal;
    for (final p in world3D ? const <TurboProp>[] : _props) {
      final c = _cam(p.position);
      if (c.z <= -12 || c.z >= _fogEnd + 40) continue;
      if (c.z > 4 && c.x.abs() > c.z * sideLimit + 14) continue;
      items.add((c.z, () => _drawProp(canvas, p)));
    }
    add(track.centre(0), () => _drawGantry(canvas));
    final player = simulation.player;
    for (var i = 0; i < simulation.pickups.length; i++) {
      final p = simulation.pickups[i];
      final collecting = _collecting[i];
      if (p.isCollected && (collecting == null || collecting > 0.2)) continue;
      if (!(p.progress > player.progress - 5 && p.progress < player.progress + track.length * 0.9)) continue;
      final at = track.position(p.progress, p.lateral) + const V3(0, 1.4, 0);
      add(at, () => _drawStar(canvas, at, collecting));
    }
    for (final g in _gates.values) {
      add(track.centre(g.progress), () => _drawGate(canvas, g));
    }
    for (var i = simulation.cars.length - 1; i >= 0; i--) {
      final car = simulation.cars[i];
      add(track.position(car.progress, car.lateral), () => world3D ? _drawCarOverlay(canvas, i, car) : _drawCar(canvas, i, car));
    }
    items.sort((a, b) => b.$1.compareTo(a.$1));
    for (final item in items) {
      item.$2();
    }
    _flush(canvas);
    _drawEffects(canvas);
    if (shaking) canvas.restore();
    for (final c in _confetti) {
      canvas.drawRect(Rect.fromCenter(center: c.position, width: 8, height: 5),
          Draw.fill(c.color.withValues(alpha: (1 - c.age / 2.2).clamp(0, 1))));
    }
  }

  double get _horizonY {
    final h = V3(_f.x, 0, _f.z).normalized;
    final c = _cam(_camPos + h * 2000);
    return c.z <= 0 ? -1000 : _proj(c).dy;
  }

  double get _heading => math.atan2(_f.x, -_f.z);

  /// The sky alone (gradient, sun, clouds), drawn behind the 3D world: the engine's own sky
  /// shader draws black on some Android GPUs, and this one always works.
  void paintSkyBehind3D(Canvas canvas) {
    if (size.isEmpty) return;
    _drawSky(canvas, skyOnly: true);
  }

  void _drawSky(Canvas canvas, {bool skyOnly = false}) {
    final horizon = _horizonY.clamp(-200.0, size.height + 200);
    final skyRect = Rect.fromLTWH(0, 0, size.width, math.max(1, horizon));
    canvas.drawRect(
      Offset.zero & size,
      Paint()..shader = Gradient.linear(skyRect.topCenter, Offset(0, horizon), [_sky.$1, _horizon], [0, 1]),
    );
    if (race.sky == TurboSky.sunset || race.sky == TurboSky.sunny) {
      // A sun low over the hills, turning with the camera.
      final x = size.width / 2 + ((-_heading + 0.9) % (2 * math.pi) - math.pi) * _focal;
      final sunY = horizon - (race.sky == TurboSky.sunset ? 40 : 160);
      canvas.drawCircle(Offset(x, sunY), 60, Draw.fill(const Color(0x33FFF3B0)));
      canvas.drawCircle(Offset(x, sunY), 34, Draw.fill(race.sky == TurboSky.sunset ? rgb(1, 0.75, 0.4) : rgb(1, 0.96, 0.7)));
    }
    // Clouds drifting by.
    final cloud = Draw.fill(Color.fromRGBO(255, 255, 255, race.sky == TurboSky.cloudy ? 0.75 : 0.55));
    for (var i = 0; i < 6; i++) {
      final angle = i * 1.05 + time * 0.004;
      final x = size.width / 2 + ((angle - _heading) % (2 * math.pi) - math.pi) * _focal * 0.9;
      final y = horizon - 120 - (i % 3) * 45;
      for (final (dx, dy, r) in const [(0.0, 0.0, 22.0), (24.0, -8.0, 28.0), (52.0, 0.0, 20.0)]) {
        canvas.drawCircle(Offset(x + dx, y + dy), r, cloud);
      }
    }
    if (skyOnly) {
      // Down to the horizon only; the 3D ground and fog meet it there.
      canvas.drawRect(Rect.fromLTRB(0, horizon, size.width, size.height), Draw.fill(_horizon));
      return;
    }
    // Hills or a far skyline, turning with the camera.
    final far = Path()..moveTo(0, size.height);
    for (var x = 0.0; x <= size.width + 8; x += 8) {
      final a = _heading + (x - size.width / 2) / _focal;
      final h = _isCity
          ? 22 + 30 * ((math.sin(a * 23).abs() * 3).floor() / 3) + 14 * (math.sin(a * 61) > 0.3 ? 1 : 0)
          : 26 + 18 * math.sin(a * 3) + 10 * math.sin(a * 7 + 1);
      far.lineTo(x, horizon - h);
    }
    far
      ..lineTo(size.width, size.height)
      ..close();
    canvas.drawPath(far, Draw.fill(Color.lerp(_isCity ? rgb(0.5, 0.55, 0.65) : rgb(0.35, 0.58, 0.3), _horizon, 0.55)!));
    // Ground.
    canvas.drawRect(Rect.fromLTRB(0, horizon, size.width, size.height),
        Paint()..shader = Gradient.linear(Offset(0, horizon), Offset(0, size.height), [Color.lerp(_ground, _horizon, 0.6)!, _ground], [0, 0.35]));
  }

  /// Road points never move, only the camera does: each is worked out once and reused every frame
  /// (a frame used to recompute thousands of them from the track curve).
  final Map<(double, double, double), V3> _roadPoints = {};
  final Map<double, V3> _roadMiddles = {};

  V3 _roadPoint(double dist, double lat, double h) =>
      _roadPoints.putIfAbsent((dist, lat, h), () => track.position(dist, lat) + V3(0, h + 0.02, 0));

  void _drawRoad(Canvas canvas) {
    final step = lowDetail ? 6.0 : 4.0;
    final count = (track.length / step).floor();
    final segments = <(double, double)>[];
    for (var i = 0; i < count; i++) {
      final d = i * step;
      final c = _cam(_roadMiddles.putIfAbsent(d, () => track.centre(d + step / 2)));
      if (c.z < -12 || c.z > _fogEnd) continue;
      // Behind the camera's sides? Keep only what can be on screen.
      if (c.z > 0 && c.x.abs() > c.z * size.width / _focal + 30) continue;
      segments.add((c.z, d));
    }
    segments.sort((a, b) => b.$1.compareTo(a.$1));
    const hw = TurboTrack.halfWidth;
    final asphalt = rgb(0.27, 0.28, 0.33);
    for (final (_, d) in segments) {
      final d1 = d + step + 0.05;
      V3 p(double dist, double lat, [double h = 0]) => _roadPoint(dist, lat, h);
      final i = (d / step).round();
      // Verge, kerbs, road, lane dashes, barriers.
      if (!lowDetail) {
        // Mown stripes on the verge.
        final verge = Draw.adjusted(_ground, (i ~/ 2).isEven ? 0.9 : 1.02);
        _poly(canvas, [p(d, -hw - 3), p(d, -hw - 1.2), p(d1, -hw - 1.2), p(d1, -hw - 3)], verge);
        _poly(canvas, [p(d, hw + 1.2), p(d, hw + 3), p(d1, hw + 3), p(d1, hw + 1.2)], verge);
      }
      final kerb = i.isEven ? rgb(0.92, 0.2, 0.2) : rgb(0.97, 0.97, 0.97);
      _poly(canvas, [p(d, -hw - 1.2), p(d, -hw), p(d1, -hw), p(d1, -hw - 1.2)], kerb);
      _poly(canvas, [p(d, hw), p(d, hw + 1.2), p(d1, hw + 1.2), p(d1, hw)], kerb);
      _poly(canvas, [p(d, -hw), p(d, hw), p(d1, hw), p(d1, -hw)], i % 4 < 2 ? asphalt : Draw.adjusted(asphalt, 1.06));
      if (!lowDetail) {
        // Solid white edge lines.
        for (final edge in const [-hw + 0.25, hw - 0.55]) {
          _poly(canvas, [p(d, edge, 0.005), p(d, edge + 0.3, 0.005), p(d1, edge + 0.3, 0.005), p(d1, edge, 0.005)],
              const Color(0xFFF2F2F5));
        }
      }
      if (i % 3 == 0) {
        for (final lane in const [-2.3, 2.3]) {
          _poly(canvas, [p(d, lane - 0.12), p(d, lane + 0.12), p(d + step * 0.6, lane + 0.12), p(d + step * 0.6, lane - 0.12)],
              const Color(0xEEFFFFFF));
        }
      }
      // The start/finish line: a checker strip.
      final w = track.wrap(d);
      if (w < step) {
        for (var row = 0; row < 2; row++) {
          for (var col = 0; col < 14; col++) {
            final lat = -hw + col * 1.0;
            final dd = row * 1.0;
            _poly(canvas, [p(dd, lat, 0.01), p(dd, lat + 1, 0.01), p(dd + 1, lat + 1, 0.01), p(dd + 1, lat, 0.01)],
                (row + col).isEven ? const Color(0xFFFFFFFF) : const Color(0xFF222222));
          }
        }
      }
      // Colourful barrier panels with a white top rail.
      final barrier = _barrierColours[i % _barrierColours.length];
      for (final side in const [-1.0, 1.0]) {
        final lat = side * (hw + 2.6);
        _poly(canvas, [p(d, lat), p(d1, lat), p(d1, lat, 0.9), p(d, lat, 0.9)], barrier);
        if (!lowDetail) _poly(canvas, [p(d, lat, 0.9), p(d1, lat, 0.9), p(d1, lat, 1.1), p(d, lat, 1.1)], const Color(0xFFF7F7FA));
      }
    }
  }

  static final _barrierColours = [
    rgb(1, 0.25, 0.25), rgb(1, 0.8, 0.1), rgb(0.15, 0.5, 1), rgb(0.2, 0.8, 0.4), rgb(0.6, 0.35, 0.95), rgb(1, 0.55, 0.1), //
  ];

  void _drawPads(Canvas canvas) {
    for (final pad in simulation.boostPads) {
      final c = _cam(track.centre(pad.distance));
      if (c.z < -6 || c.z > _fogEnd) continue;
      V3 p(double along, double lat) => track.position(pad.distance + along, pad.lateral + lat) + const V3(0, 0.05, 0);
      _poly(canvas, [p(-2.5, -1.8), p(-2.5, 1.8), p(2.5, 1.8), p(2.5, -1.8)], rgb(0.05, 0.6, 0.95));
      final pulse = 0.6 + 0.4 * math.sin(time * 8);
      for (var row = 0; row < 2; row++) {
        final a = -1.6 + row * 2.2;
        _poly(canvas, [p(a, -1.4), p(a + 1.2, 0), p(a + 1.6, 0), p(a + 0.4, -1.4)], Color.fromRGBO(190, 255, 255, pulse));
        _poly(canvas, [p(a, 1.4), p(a + 1.2, 0), p(a + 1.6, 0), p(a + 0.4, 1.4)], Color.fromRGBO(190, 255, 255, pulse));
      }
    }
  }

  // Scenery

  void _drawProp(Canvas canvas, TurboProp prop) {
    final f = prop.forward;
    switch (prop.kind) {
      case TurboPropKind.house:
        _box(canvas, prop.position, f, prop.width, prop.height, prop.depth, prop.color, onFace: (face, normal) {
          if ((normal - f).length < 0.01) {
            // A door and two windows on the side facing the road.
            final a = face[0], b = face[1];
            V3 at(double u, double v) => V3.lerp(a, b, u) + _up * v + f * 0.05;
            _poly(canvas, [at(0.44, 0), at(0.56, 0), at(0.56, 2), at(0.44, 2)], rgb(0.45, 0.3, 0.2));
            for (final u in const [0.15, 0.7]) {
              _poly(canvas, [at(u, 1.4), at(u + 0.15, 1.4), at(u + 0.15, 2.8), at(u, 2.8)], rgb(0.6, 0.82, 1));
            }
          }
        });
        // Pyramid roof.
        final r = V3(-f.z, 0, f.x);
        final hw = prop.width / 2 + 0.4, hl = prop.depth / 2 + 0.4;
        V3 c(double x, double z) => prop.position + r * x + _up * prop.height + f * z;
        final apex = prop.position + _up * (prop.height + 2.6);
        final roof = rgb(0.8, 0.3, 0.25);
        final sides = [
          (c(-hw, hl), c(hw, hl), f),
          (c(hw, -hl), c(-hw, -hl), f * -1),
          (c(hw, hl), c(hw, -hl), r),
          (c(-hw, -hl), c(-hw, hl), r * -1),
        ];
        for (final (a, b, n) in sides) {
          final normal = (n * 2.6 + _up * hw).normalized;
          if (normal.dot(_camPos - (a + b + apex) * (1 / 3)) <= 0) continue;
          _poly(canvas, [a, b, apex], _shade(roof, normal));
        }
      case TurboPropKind.tree:
        _box(canvas, prop.position, f, 0.6, prop.height, 0.6, rgb(0.45, 0.3, 0.18));
        for (var i = 0; i < 3; i++) {
          final radius = const [2.4, 1.9, 1.4][i];
          final at = prop.position + _up * (prop.height + i * 1.3) + V3(-f.z, 0, f.x) * (i * 0.4 - 0.4);
          _sphere(canvas, at, radius, prop.color);
        }
      case TurboPropKind.bush:
        _sphere(canvas, prop.position + _up * 0.6, 1.2, rgb(0.25, 0.6, 0.3), squashY: 0.7);
      case TurboPropKind.tower:
        final lit = race.sky == TurboSky.sunset;
        _box(canvas, prop.position, f, prop.width, prop.height, prop.depth, prop.color, onFace: (face, normal) {
          if (normal.y > 0.5) return;
          // Rows of windows; at sunset some are lit.
          final a = face[0], b = face[1];
          final rows = (prop.height / 3.2).floor();
          final cols = math.max(2, (prop.width / 3).floor());
          final c0 = _cam((a + b) * 0.5);
          if (c0.z > (lowDetail ? 70 : 180)) return;
          V3 on(double u, double v) => V3.lerp(a, b, u) + _up * v + normal * 0.05;
          if (lowDetail) {
            // Slow TVs: each floor's windows as one glass band (a few lit at sunset).
            final glass = Draw.adjusted(prop.color, 0.7, 0.8).withValues(alpha: 1);
            for (var row = 1; row < rows; row++) {
              final v0 = row * 3.2 - 1.9, v1 = row * 3.2 - 0.5;
              final litRow = lit && (row * 7 + prop.seed) % 4 == 0;
              _poly(canvas, [on(0.08, v0), on(0.92, v0), on(0.92, v1), on(0.08, v1)], litRow ? rgb(1, 0.85, 0.5) : glass);
            }
            return;
          }
          for (var row = 1; row < rows; row++) {
            for (var col = 0; col < cols; col++) {
              final u0 = (col + 0.25) / cols, u1 = (col + 0.75) / cols;
              final v0 = row * 3.2 - 1.9, v1 = row * 3.2 - 0.5;
              final on = lit && ((row * 7 + col * 3 + prop.seed) % 5 == 0);
              V3 at(double u, double v) => V3.lerp(a, b, u) + _up * v + normal * 0.05;
              _poly(canvas, [at(u0, v0), at(u1, v0), at(u1, v1), at(u0, v1)],
                  on ? rgb(1, 0.85, 0.5) : Draw.adjusted(prop.color, 0.7, 0.8).withValues(alpha: 1));
            }
          }
        });
      case TurboPropKind.parkedCar:
        _box(canvas, prop.position, V3(-f.z, 0, f.x), 1.8, 0.8, 3.8, prop.color, lift: 0.2);
        _box(canvas, prop.position + V3(-f.z, 0, f.x) * 0.2, V3(-f.z, 0, f.x), 1.5, 0.6, 2, rgb(0.15, 0.15, 0.15), lift: 1.0);
      case TurboPropKind.lamp:
        _box(canvas, prop.position, f, 0.24, 6, 0.24, rgb(0.3, 0.3, 0.3));
        final bulb = prop.position + _up * 5.8 + f * 1.6;
        _box(canvas, prop.position + f * 0.8, f, 0.15, 0.15, 1.8, rgb(0.3, 0.3, 0.3), lift: 5.9);
        _sphere(canvas, bulb, 0.3, race.sky == TurboSky.sunset ? rgb(1, 0.88, 0.6) : rgb(0.9, 0.9, 0.9), glow: race.sky == TurboSky.sunset);
      case TurboPropKind.trafficLight:
        _box(canvas, prop.position, f, 0.24, 4.5, 0.24, rgb(0.25, 0.25, 0.25));
        _box(canvas, prop.position, f, 0.6, 1.6, 0.5, rgb(0.12, 0.12, 0.12), lift: 4.1);
        final lights = [rgb(1, 0.23, 0.19), rgb(1, 0.8, 0), rgb(0.2, 0.78, 0.35)];
        for (var i = 0; i < 3; i++) {
          _sphere(canvas, prop.position + _up * (5.4 - i * 0.5) + f * 0.27, 0.18, lights[i], glow: true);
        }
      case TurboPropKind.pillar:
        _box(canvas, prop.position, prop.forward, 1.2, prop.height, 1.2, rgb(0.75, 0.75, 0.78));
    }
  }

  void _sphere(Canvas canvas, V3 centre, double radius, Color color, {double squashY = 1, bool glow = false}) {
    final c = _cam(centre);
    if (c.z < _near + radius * 0.5) return;
    final s = _proj(c);
    final r = radius * _focal / c.z;
    if (r < 0.4) return;
    final col = _fog(color, c.z);
    if (lowDetail) {
      _queueOval(s, r, r * squashY, Draw.adjusted(col, glow ? 1 : 0.85).toARGB32());
      _queueOval(s + Offset(-r * 0.18, -r * 0.22 * squashY), r * 0.7, r * 0.65 * squashY,
          Draw.adjusted(col, glow ? 1.1 : 1.08).toARGB32());
      return;
    }
    final rect = Rect.fromCenter(center: s, width: r * 2, height: r * 2 * squashY);
    _flush(canvas);
    if (glow) canvas.drawOval(rect.inflate(r * 0.8), Draw.fill(col.withValues(alpha: 0.3)));
    canvas.drawOval(rect, Draw.fill(Draw.adjusted(col, glow ? 1 : 0.85)));
    canvas.drawOval(
        Rect.fromCenter(center: s + Offset(-r * 0.18, -r * 0.22 * squashY), width: r * 1.4, height: r * 1.3 * squashY),
        Draw.fill(Draw.adjusted(col, glow ? 1.1 : 1.08)));
  }

  void _drawGantry(Canvas canvas) {
    const span = TurboTrack.halfWidth + 2.4;
    final f = track.forward(0), r = track.right(0);
    final base = track.centre(0);
    if (world3D) {
      // The 3D world builds the gantry; only its banner's words are drawn here, on the side facing
      // the camera.
      final face = base + _up * 6.2 + f * (f.dot(_camPos - base) >= 0 ? 0.21 : -0.21);
      final c = _cam(face);
      if (c.z < _near) return;
      Draw.text(canvas, '🐼 CHIHCHI TURBO RACE 🏁', _proj(c), 1.4 * _focal / c.z * 0.5);
      return;
    }
    final pillar = rgb(0.95, 0.3, 0.25);
    _box(canvas, base + r * -span, f, 0.7, 6.5, 0.7, pillar);
    _box(canvas, base + r * span, f, 0.7, 6.5, 0.7, pillar);
    _box(canvas, base, f, span * 2 + 0.7, 1.4, 0.4, rgb(0.12, 0.2, 0.45), lift: 5.5, onFace: (face, normal) {
      if (normal.y.abs() > 0.5 || (normal.dot(f)).abs() < 0.5) return;
      final c = _cam((face[0] + face[2]) * 0.5);
      if (c.z < _near) return;
      final s = _proj(c);
      final h = 1.4 * _focal / c.z;
      _flush(canvas);
      Draw.text(canvas, '🐼 CHIHCHI TURBO RACE 🏁', s, h * 0.5);
    });
  }

  void _drawStar(Canvas canvas, V3 at, double? collecting) {
    final c = _cam(at);
    if (c.z < _near) return;
    final s = _proj(c);
    var size = 1.5 * _focal / c.z;
    var opacity = 1.0;
    if (collecting != null) {
      size *= 1 + collecting / 0.2;
      opacity = (1 - collecting / 0.2).clamp(0, 1);
    }
    final spin = reduceMotion ? 1.0 : math.cos(time * math.pi).abs() * 0.85 + 0.15;
    _flush(canvas);
    canvas.save();
    canvas.translate(s.dx, s.dy);
    canvas.scale(spin, 1);
    Draw.text(canvas, '⭐', Offset.zero, size, opacity: opacity);
    canvas.restore();
  }

  void _drawGate(Canvas canvas, _GateView gate) {
    final f = track.forward(gate.progress), r = track.right(gate.progress);
    final base = track.centre(gate.progress);
    final grow = reduceMotion ? 1.0 : easeOut(math.min(1, gate.age / 0.35));
    final fade = gate.resolved ? (1 - ((gate.resolvedAge - 1.2) / 0.4).clamp(0.0, 1.0)) : 1.0;
    if (fade <= 0) return;
    final offsets = TurboRaceSimulation.optionOffsets(gate.challenge.options.length);
    final pole = rgb(0.95, 0.95, 0.95);
    // Far arch first.
    final order = [for (var i = 0; i < offsets.length; i++) i]
      ..sort((a, b) => _cam(base + r * offsets[b]).z.compareTo(_cam(base + r * offsets[a]).z));
    for (final i in order) {
      final at = base + r * offsets[i];
      final h = grow;
      // The sign hangs at the camera's height: once ChihChi's car is through (the camera is a few
      // metres behind it), fade the whole arch so it never fills the screen.
      final passing = ((_cam(at).z - 2) / 5).clamp(0.0, 1.0);
      if (passing <= 0) continue;
      for (final x in const [-1.9, 1.9]) {
        _box(canvas, at + r * x, f, 0.28, 4.6 * h, 0.28, pole, opacity: fade * passing);
      }
      // Curtain: green for the right choice, red for the wrong one picked.
      var curtain = const Color(0x29FFFFFF);
      if (gate.resolved) {
        if (i == gate.challenge.correctIndex) {
          curtain = const Color(0x7334C759);
        } else if (i == gate.choice) {
          curtain = const Color(0x66FF3B30);
        }
      }
      // Fades as the camera drives through it, so it never fills the screen.
      final near = ((_cam(at).z - 3) / 8).clamp(0.0, 1.0);
      if (near > 0) {
        _poly(canvas, [at + r * -1.8, at + r * 1.8, at + r * 1.8 + _up * 3.8 * h, at + r * -1.8 + _up * 3.8 * h], curtain,
            opacity: fade * near);
      }
      final pop = gate.resolved && i == gate.challenge.correctIndex && gate.resolvedAge < 0.35
          ? 1 + 0.25 * math.sin(gate.resolvedAge / 0.35 * math.pi)
          : 1.0;
      _panel(canvas, at, f, gate.challenge.options[i].face, h * pop, fade * passing);
    }
  }

  void _panel(Canvas canvas, V3 at, V3 f, TurboGateFace face, double scale, double opacity) {
    final background = switch (face) {
      GateText() => rgb(0.15, 0.35, 0.85),
      GateColor(:final color) => color.color,
      GateShape() => rgb(0.2, 0.2, 0.35),
    };
    final w = 3.6 * scale, h = 2.3 * scale;
    _box(canvas, at, f, w, h, 0.18, background, top: rgb(0.95, 0.95, 0.95), lift: 4.9 * scale - h / 2, opacity: opacity,
        onFace: (pts, normal) {
      if ((normal.dot(f)).abs() < 0.5) return;
      final c = _cam((pts[0] + pts[2]) * 0.5);
      if (c.z < _near) return;
      final s = _proj(c);
      final px = h * _focal / c.z;
      _poly(canvas, pts, background, opacity: opacity);
      switch (face) {
        case GateText(:final text):
          _flush(canvas);
          Draw.text(canvas, text, s, px * 0.72, opacity: opacity);
        case GateColor():
          break;
        case GateShape(:final shape):
          _flush(canvas);
          _shapePath(canvas, shape, Rect.fromCenter(center: s, width: px * 0.7, height: px * 0.7),
              Draw.fill(rgb(1, 0.85, 0.2).withValues(alpha: opacity)));
      }
    });
  }

  static void _shapePath(Canvas canvas, CatchLetterShape shape, Rect rect, Paint paint) {
    switch (shape) {
      case CatchLetterShape.circle:
        canvas.drawOval(rect, paint);
      case CatchLetterShape.square:
        canvas.drawRRect(RRect.fromRectAndRadius(rect.deflate(rect.width * 0.05), Radius.circular(rect.width * 0.08)), paint);
      case CatchLetterShape.triangle:
        canvas.drawPath(
            Path()
              ..moveTo(rect.center.dx, rect.top)
              ..lineTo(rect.right, rect.bottom)
              ..lineTo(rect.left, rect.bottom)
              ..close(),
            paint);
      case CatchLetterShape.star:
        final path = Path();
        for (var i = 0; i < 10; i++) {
          final radius = i.isEven ? rect.width / 2 : rect.width / 4.6;
          final a = i * math.pi / 5 - math.pi / 2;
          final p = rect.center + Offset(math.cos(a) * radius, math.sin(a) * radius);
          i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
        }
        canvas.drawPath(path..close(), paint);
    }
  }

  // Cars

  /// A box given its eight corners (bottom four, then the top four above them, each going round
  /// the same way): for tapered shapes like a car's nose. Faces turned away are skipped.
  void _hull(Canvas canvas, List<V3> c, Color color, {Color? top, double opacity = 1}) {
    final centre = (c[0] + c[2] + c[4] + c[6]) * 0.25;
    final faces = [
      [c[4], c[5], c[6], c[7]],
      [c[0], c[1], c[5], c[4]],
      [c[1], c[2], c[6], c[5]],
      [c[2], c[3], c[7], c[6]],
      [c[3], c[0], c[4], c[7]],
    ];
    for (var i = 0; i < faces.length; i++) {
      final pts = faces[i];
      final mid = (pts[0] + pts[2]) * 0.5;
      var normal = (pts[1] - pts[0]).cross(pts[3] - pts[0]).normalized;
      if (normal.dot(mid - centre) < 0) normal = normal * -1;
      if (normal.dot(_camPos - mid) <= 0) continue;
      _poly(canvas, pts, _shade(i == 0 ? (top ?? color) : color, normal), opacity: opacity);
    }
  }

  double _depth(V3 p) => (p.x - _camPos.x) * _f.x + (p.y - _camPos.y) * _f.y + (p.z - _camPos.z) * _f.z;

  /// A low, wide race car with wings, in the racer's two colours; the driver's helmet looks down
  /// the road. Parts are drawn far to near, so it looks right from any side.
  void _drawCar(Canvas canvas, int index, TurboCar car) {
    final d = car.progress;
    final racer = TurboRacer.forCar(index);
    var base = track.position(d, car.lateral);
    if (index == 0 && _hop > 0) base = base + _up * (0.8 * math.sin((1 - _hop / 0.4) * math.pi));
    // Points down the road; only a small lean into a lane change, never sideways.
    final drift = math.atan(car.lateralVelocity / math.max(car.speed, 4)).clamp(-0.2, 0.2);
    final tf = track.forward(d), tr = track.right(d);
    final f = (tf * math.cos(drift) + tr * math.sin(drift)).normalized;
    final r = V3(-f.z, 0, f.x);
    // A rival right behind ChihChi sits between the camera and the player's car: fade it.
    final gap = simulation.player.progress - car.progress;
    // Faded as a whole (one see-through layer), not piece by piece, which looked broken.
    final faded = index > 0 && gap > 0 && gap < 10;
    const opacity = 1.0;
    final paint = racer.paint, accent = racer.accent;
    const tyre = Color(0xFF1C1C22), carbon = Color(0xFF2A2C34), white = Color(0xFFF7F7FA);
    V3 at(double x, double y, double z) => base + r * x + _up * y + f * z;
    final distance = _cam(base).z;
    final simple = distance > (lowDetail ? 22 : 45);
    // Small trims (rims, stripes, wing end plates) only where there is power to spare.
    final trims = !simple && !lowDetail;
    // Front wheels turn with the steering.
    final turn = (index == 0 ? simulation.steerInput : (car.lateralVelocity / 11).clamp(-1.0, 1.0)) * 0.35;
    final wheelF = (f * math.cos(turn) + r * math.sin(turn)).normalized;

    final parts = <(V3, void Function())>[];
    void part(V3 centre, void Function() draw) => parts.add((centre, draw));

    if (simple) {
      // Far away: each pair of wheels as one block.
      for (final z in const [-1.5, 1.5]) {
        final w = at(0, 0, z);
        part(w, () => _box(canvas, w, f, 2.5, 0.74, 0.76, tyre, opacity: opacity));
      }
    }
    for (final x in simple ? const <double>[] : const [-1.0, 1.0]) {
      for (final z in const [-1.5, 1.5]) {
        final rear = z < 0;
        final w = at(x * (rear ? 1.02 : 0.98), 0, z);
        part(w, () {
          _box(canvas, w, rear ? f : wheelF, rear ? 0.62 : 0.52, rear ? 0.78 : 0.7, rear ? 0.8 : 0.72, tyre, opacity: opacity);
          if (trims) {
            // Silver rim on the outer side.
            _box(canvas, w + r * (x * (rear ? 0.32 : 0.27)), rear ? f : wheelF, 0.04, 0.36, 0.36, rgb(0.84, 0.86, 0.9),
                lift: rear ? 0.21 : 0.17, opacity: opacity);
          }
        });
      }
    }
    // Body tub: wide at the cockpit, narrowing to a long nose.
    final body = [
      at(-0.78, 0.2, -1.75), at(0.78, 0.2, -1.75), at(0.72, 0.2, 0.95), at(-0.72, 0.2, 0.95),
      at(-0.6, 0.74, -1.75), at(0.6, 0.74, -1.75), at(0.56, 0.74, 0.95), at(-0.56, 0.74, 0.95),
    ];
    part(at(0, 0.5, -0.4), () {
      if (!simple) _box(canvas, at(0, 0, 0), f, 1.7, 0.1, 4.4, carbon, lift: 0.1, opacity: opacity);
      _hull(canvas, body, paint, opacity: opacity);
      // The open cockpit, and a white stripe down the middle.
      if (!simple) {
        _poly(canvas, [at(-0.38, 0.75, -0.45), at(0.38, 0.75, -0.45), at(0.34, 0.75, 0.6), at(-0.34, 0.75, 0.6)], carbon, opacity: opacity);
      }
      if (trims) {
        _poly(canvas, [at(-0.14, 0.75, 0.6), at(0.14, 0.75, 0.6), at(0.14, 0.75, 0.95), at(-0.14, 0.75, 0.95)], white, opacity: opacity);
      }
    });
    part(at(0, 0.4, 1.7), () {
      _hull(canvas, [
        at(-0.72, 0.2, 0.95), at(0.72, 0.2, 0.95), at(0.26, 0.22, 2.4), at(-0.26, 0.22, 2.4),
        at(-0.56, 0.74, 0.95), at(0.56, 0.74, 0.95), at(0.2, 0.46, 2.4), at(-0.2, 0.46, 2.4),
      ], paint, opacity: opacity);
      if (trims) {
        _poly(canvas, [at(-0.14, 0.76, 0.95), at(0.14, 0.76, 0.95), at(0.08, 0.48, 2.38), at(-0.08, 0.48, 2.38)], white, opacity: opacity);
      }
    });
    // Sidepods in the second colour.
    for (final x in simple ? const <double>[] : const [-1.0, 1.0]) {
      final c = at(x * 0.98, 0.4, -0.5);
      part(c, () {
        _hull(canvas, [
          at(x * 0.74, 0.2, -1.45), at(x * 1.22, 0.2, -1.45), at(x * 1.22, 0.2, 0.55), at(x * 0.74, 0.2, 0.55),
          at(x * 0.72, 0.64, -1.45), at(x * 1.14, 0.5, -1.45), at(x * 1.14, 0.6, 0.45), at(x * 0.72, 0.7, 0.55),
        ], accent, opacity: opacity);
      });
    }
    // Engine cover behind the driver.
    if (!simple) {
      part(at(0, 0.8, -1.2), () {
      _hull(canvas, [
        at(-0.4, 0.74, -2.0), at(0.4, 0.74, -2.0), at(0.4, 0.74, -0.5), at(-0.4, 0.74, -0.5),
        at(-0.24, 0.86, -2.0), at(0.24, 0.86, -2.0), at(0.3, 1.12, -0.5), at(-0.3, 1.12, -0.5),
      ], paint, top: Draw.adjusted(paint, 1.05), opacity: opacity);
      if (trims) {
        _poly(canvas, [at(-0.09, 1.13, -0.5), at(0.09, 1.13, -0.5), at(0.07, 0.87, -2.0), at(-0.07, 0.87, -2.0)], white, opacity: opacity);
      }
    });
    }
    // Front wing.
    if (!simple) {
      part(at(0, 0.15, 2.45), () {
      _box(canvas, at(0, 0, 2.45), f, 2.4, 0.08, 0.55, accent, lift: 0.12, opacity: opacity);
      if (trims) {
        for (final x in const [-1.18, 1.18]) {
          _box(canvas, at(x, 0, 2.45), f, 0.06, 0.3, 0.62, paint, lift: 0.1, opacity: opacity);
        }
      }
    });
    }
    // Rear wing on a pylon, with end plates and a tail light.
    part(at(0, 1.1, -2.1), () {
      if (trims) _box(canvas, at(0, 0, -2.0), f, 0.14, 0.45, 0.24, carbon, lift: 0.72, opacity: opacity);
      _box(canvas, at(0, 0, -2.1), f, 2.2, 0.14, 0.58, accent, top: Draw.adjusted(accent, 1.08), lift: 1.16, opacity: opacity);
      if (trims) {
        for (final x in const [-1.1, 1.1]) {
          _box(canvas, at(x, 0, -2.1), f, 0.07, 0.62, 0.7, paint, lift: 0.66, opacity: opacity);
        }
      }
      if (!simple) _box(canvas, at(0, 0, -2.08), f, 0.42, 0.16, 0.1, rgb(1, 0.12, 0.12), lift: 0.5, opacity: opacity);
      if (trims) {
        final light = _cam(at(0, 0.58, -2.15));
        if (light.z > _near && f.dot(_camPos - base) < 0) {
          _flush(canvas);
          canvas.drawCircle(_proj(light), 0.35 * _focal / light.z, Draw.fill(Color.fromRGBO(255, 40, 40, 0.35 * opacity)));
        }
      }
    });
    // The driver's helmet, in the cockpit.
    final head = at(0, 1.02, 0.05);
    part(head, () => _drawHelmet(canvas, head, f, racer, index == 0 ? playerFace : null, opacity));

    // Far to near, each part's depth worked out once.
    final depths = [for (final p in parts) _depth(p.$1)];
    final order = List<int>.generate(parts.length, (i) => i)..sort((a, b) => depths[b].compareTo(depths[a]));
    if (faded) {
      _flush(canvas);
      canvas.saveLayer(null, Paint()..color = const Color(0x55000000));
    }
    // A soft shadow under the car first.
    _poly(canvas, [at(-1.3, 0.03, -2.4), at(1.3, 0.03, -2.4), at(1.3, 0.03, 2.6), at(-1.3, 0.03, 2.6)], const Color(0x47000000),
        opacity: opacity);
    for (final i in order) {
      parts[i].$2();
    }
    if (faded) {
      _flush(canvas);
      canvas.restore();
    }

    _drawCarOverlay(canvas, index, car, base: base, f: f, faded: faded);
  }

  /// What is drawn over a car, also over a 3D car: boost flames and a rival's name tag.
  void _drawCarOverlay(Canvas canvas, int index, TurboCar car, {V3? base, V3? f, bool? faded}) {
    final racer = TurboRacer.forCar(index);
    final d = car.progress;
    base ??= track.position(d, car.lateral) + (index == 0 ? _up * playerHop : V3.zero);
    if (f == null) {
      final drift = math.atan(car.lateralVelocity / math.max(car.speed, 4)).clamp(-0.2, 0.2);
      final tf = track.forward(d), tr = track.right(d);
      f = (tf * math.cos(drift) + tr * math.sin(drift)).normalized;
    }
    final r = V3(-f.z, 0, f.x);
    final gap = simulation.player.progress - car.progress;
    faded ??= index > 0 && gap > 0 && gap < 10;
    V3 at(double x, double y, double z) => base! + r * x + _up * y + f! * z;
    final paint = racer.paint;
    // Boost flames out of the back: blue core, yellow, orange.
    if (car.boostTime > 0) {
      final flame = _cam(at(0, 0.55, -2.55));
      if (flame.z > _near) {
        final s = _proj(flame);
        final rr = 0.55 * _focal / flame.z * (0.85 + 0.3 * math.sin(time * 40));
        _flush(canvas);
        canvas.drawCircle(s, rr * 1.7, Draw.fill(const Color(0x55FF6A00)));
        canvas.drawCircle(s, rr * 1.15, Draw.fill(const Color(0xDDFFC21A)));
        canvas.drawCircle(s, rr * 0.6, Draw.fill(const Color(0xFFB8F0FF)));
      }
    }
    // Rivals' name tags.
    final tagAt = _cam(at(0, 2.0, 0));
    if (index > 0 && tagAt.z > _near && tagAt.z < (lowDetail ? 40 : 90)) {
      final s = _proj(tagAt);
      final px = _focal / tagAt.z;
      final tag = '${racer.face} ${racer.name(language)}';
      // Bigger as the car comes closer, but never a banner across the screen when it's alongside.
      final fs = (0.5 * px).clamp(9.0, 24.0);
      final m = Draw.measure(tag, fs);
      final rect = Rect.fromCenter(center: s + Offset(0, -0.4 * px), width: m.width + fs, height: fs * 1.5);
      _flush(canvas);
      canvas.drawRRect(RRect.fromRectAndRadius(rect, Radius.circular(fs)), Draw.fill(paint.withValues(alpha: faded ? 0.35 : 0.85)));
      Draw.text(canvas, tag, rect.center, fs, opacity: faded ? 0.4 : 1);
    }
  }

  /// A round helmet facing `forward`: from behind you see its back with a stripe; from the front
  /// (the start sweep) the visor and the driver's face.
  void _drawHelmet(Canvas canvas, V3 centre, V3 forward, TurboRacer racer, Image? face, double opacity) {
    const radius = 0.38;
    final c = _cam(centre);
    if (c.z < _near + radius) return;
    final s = _proj(c);
    final px = radius * _focal / c.z;
    if (px < 1) return;
    final toCamera = (_camPos - centre).normalized;
    final facing = forward.dot(toCamera);
    final colour = _fog(racer.paint, c.z);
    _flush(canvas);
    canvas.drawCircle(s, px, Draw.fill(Draw.adjusted(colour, 0.8).withValues(alpha: opacity)));
    canvas.drawCircle(s + Offset(-px * 0.2, -px * 0.25), px * 0.68, Draw.fill(Draw.adjusted(colour, 1.1).withValues(alpha: opacity)));
    // Where the front of the helmet is on screen.
    final front = _cam(centre + forward * radius);
    final toFront = front.z > _near ? _proj(front) - s : Offset.zero;
    if (facing > -0.15) {
      // Visor: a dark band on the front side, narrower when seen from the side.
      final visorAt = s + toFront * 0.55;
      final w = px * (0.75 + 0.6 * facing.clamp(0.0, 1.0));
      canvas.drawOval(Rect.fromCenter(center: visorAt, width: w * 1.5, height: px * 0.7),
          Draw.fill(const Color(0xFF14202E).withValues(alpha: opacity)));
      canvas.drawLine(visorAt + Offset(-w * 0.45, -px * 0.12), visorAt + Offset(w * 0.1, -px * 0.22),
          Paint()
            ..color = Color.fromRGBO(255, 255, 255, 0.55 * opacity)
            ..strokeWidth = math.max(1, px * 0.08)
            ..strokeCap = StrokeCap.round);
      if (facing > 0.4) {
        // Seen from the front: the driver's face behind the open visor.
        final faceAt = s + toFront * 0.45;
        final fr = px * 0.62 * facing;
        if (face != null) {
          final rect = Rect.fromCircle(center: faceAt, radius: fr);
          canvas.save();
          canvas.clipPath(Path()..addOval(rect));
          canvas.drawImageRect(face, Rect.fromLTWH(0, 0, face.width.toDouble(), face.height.toDouble()), rect,
              Paint()..filterQuality = FilterQuality.medium);
          canvas.restore();
        } else {
          Draw.text(canvas, racer.face, faceAt, fr * 1.9, opacity: opacity);
        }
      }
    } else {
      // Seen from behind: a stripe over the top and down the back in the second colour.
      final top = _cam(centre + _up * radius), back = _cam(centre - forward * radius);
      final mid = _cam(centre + (_up - forward).normalized * radius);
      if (top.z > _near && back.z > _near && mid.z > _near) {
        final path = Path()
          ..moveTo(_proj(top).dx, _proj(top).dy)
          ..quadraticBezierTo(_proj(mid).dx, _proj(mid).dy, _proj(back).dx, _proj(back).dy);
        canvas.drawPath(
            path,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = px * 0.32
              ..strokeCap = StrokeCap.round
              ..color = _fog(racer.accent, c.z).withValues(alpha: opacity));
      }
    }
  }

  // Mini-map

  /// The track squeezed into a unit square, and each car's dot.
  late final (List<Offset>, double, double, double) miniMap = () {
    final points = track.samples(8);
    var minX = points.first.x, minZ = points.first.z, maxX = minX, maxZ = minZ;
    for (final p in points) {
      minX = math.min(minX, p.x);
      maxX = math.max(maxX, p.x);
      minZ = math.min(minZ, p.z);
      maxZ = math.max(maxZ, p.z);
    }
    final size = math.max(maxX - minX, maxZ - minZ);
    return ([for (final p in points) Offset((p.x - minX) / size, (p.z - minZ) / size)], minX, minZ, size);
  }();

  List<Offset> get miniMapCars {
    final (_, minX, minZ, s) = miniMap;
    return [
      for (final car in simulation.cars)
        () {
          final p = track.centre(car.progress);
          return Offset((p.x - minX) / s, (p.z - minZ) / s);
        }(),
    ];
  }
}
