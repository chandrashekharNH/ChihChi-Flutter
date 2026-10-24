import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show Color, Offset;

import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart' as vm;

import '../../core/ui/palette.dart';
import '../../core/ui/seeded_random.dart';
import '../../features/turbo_race/turbo_race_content.dart';
import '../../features/turbo_race/turbo_race_simulation.dart';
import '../../features/turbo_race/turbo_track.dart';
import '../engine/draw.dart';
import 'turbo_race_scene.dart';

/// Turbo Race's world in real 3D (flutter_scene on Flutter GPU): sky and sunlight with shadows,
/// textured road with kerbs, lines and barriers, the scenery `TurboRaceScene` placed, boost pads,
/// and the race cars as 3D models with turning wheels.
///
/// It only draws; the race is still run by `TurboRaceSimulation`, and `TurboRaceScene` (with
/// `world3D` on) keeps the camera and draws what sits on top (gates, stars, name tags, effects).
///
/// The race's coordinates are right-handed and flutter_scene's are left-handed, so every point is
/// mirrored left to right on the way in (x → −x). The cars are symmetric, so they look the same.
class TurboRaceWorld3D {
  TurboRaceWorld3D(this.overlay) : race = overlay.race, simulation = overlay.simulation, track = overlay.simulation.track;

  final TurboRaceScene overlay;
  final TurboRaceDefinition race;
  final TurboRaceSimulation simulation;
  final TurboTrack track;

  late final Scene scene;
  final camera = PerspectiveCamera(fovNear: 0.3, fovFar: 900);
  final List<_Car> _cars = [];
  PhysicallyBasedMaterial? _padMaterial;
  bool _ready = false;

  /// True once the world is built and the cars are loaded.
  bool get isReady => _ready;

  static vm.Vector3 _m(V3 p) => vm.Vector3(-p.x, p.y, p.z);

  /// Builds everything. Needs Flutter GPU: throws where there is none, so the caller can fall back
  /// to the 2.5D drawing.
  Future<void> load() async {
    await Scene.initializeStaticResources();
    scene = Scene();
    _setUpLook();
    _buildGround();
    _buildRoad();
    _buildScenery();
    await _loadCars();
    _ready = true;
  }

  // Sky, sun and look

  bool get _isSunset => race.sky == TurboSky.sunset;

  void _setUpLook() {
    final sunDirection = switch (race.sky) {
      TurboSky.sunset => vm.Vector3(-0.55, 0.12, -0.8),
      TurboSky.cloudy => vm.Vector3(-0.3, 0.75, 0.4),
      _ => vm.Vector3(-0.45, 0.62, 0.3),
    }..normalize();
    final sky = PhysicalSkySource(
      sunDirection: sunDirection,
      turbidity: race.sky == TurboSky.cloudy ? 18 : (_isSunset ? 6 : 3),
      mieCoefficient: race.sky == TurboSky.cloudy ? 0.02 : 0.005,
      rayleighCoefficient: _isSunset ? 3 : 2,
      groundColor: vm.Vector3(0.18, 0.2, 0.17),
      energy: race.sky == TurboSky.cloudy ? 0.8 : 1.0,
    );
    // No skybox: the scene is transparent above the ground and the overlay's painted sky shows
    // through (the sky shader draws black on some Android GPUs). The sky still lights the scene.
    scene.skyEnvironment = SkyEnvironment(sky);
    scene.sunLight = SunLight(
      sky,
      castsShadow: true,
      shadowMaxDistance: 90,
      color: _isSunset ? vm.Vector3(1, 0.72, 0.45) : null,
      intensityScale: race.sky == TurboSky.cloudy ? 0.55 : 1.0,
    );
    final horizon = switch (race.sky) {
      TurboSky.sunset => _linear(rgb(1, 0.62, 0.42)),
      TurboSky.cloudy => _linear(rgb(0.78, 0.82, 0.88)),
      _ => _linear(rgb(0.72, 0.84, 0.98)),
    };
    scene.environmentSettings = EnvironmentSettings(
      toneMapping: ToneMappingMode.aces,
      exposure: _isSunset ? 1.1 : 1.0,
      bloomEnabled: true,
      bloomThreshold: 1.2,
      bloomIntensity: 0.12,
      colorGradingEnabled: true,
      saturation: 1.1,
      contrast: 1.05,
      fogEnabled: true,
      fogMode: FogMode.exponential,
      fogColor: horizon,
      fogDensity: _isSunset ? 0.0075 : 0.0055,
      fogSkyColorInfluence: 0.6,
      vignetteEnabled: true,
      vignetteIntensity: 0.18,
    );
    scene.renderQuality.adaptive = true;
  }

  // Ground

  bool get _isCity => race.environment != TurboEnvironment.suburbs && race.environment != TurboEnvironment.cityBridge;

  void _buildGround() {
    var minX = double.infinity, maxX = -double.infinity, minZ = double.infinity, maxZ = -double.infinity;
    for (final p in track.samples(8)) {
      minX = math.min(minX, p.x);
      maxX = math.max(maxX, p.x);
      minZ = math.min(minZ, p.z);
      maxZ = math.max(maxZ, p.z);
    }
    const margin = 700.0;
    final width = maxX - minX + margin * 2, depth = maxZ - minZ + margin * 2;
    final centre = V3((minX + maxX) / 2, -0.02, (minZ + maxZ) / 2);
    final texture = _isCity ? _Textures.pavement() : _Textures.grass();
    final material = PhysicallyBasedMaterial(baseColorTexture: texture)
      ..metallicFactor = 0
      ..roughnessFactor = 0.95
      ..baseColorTextureTransform = TextureTransform(scale: vm.Vector2(width / 6, depth / 6));
    final node = Node(name: 'ground', mesh: Mesh(PlaneGeometry(width: width, depth: depth), material))
      ..position = _m(centre)
      ..shadowStatic = true;
    scene.add(node);
  }

  // Road

  void _buildRoad() {
    const hw = TurboTrack.halfWidth;
    const step = 2.0;
    final count = (track.length / step).round();
    final asphalt = _Batch(), kerbs = _Batch(), paint = _Batch(), barriers = _Batch(), under = _Batch();
    V3 p(double d, double lat, [double h = 0]) => track.position(d, lat) + V3(0, h, 0);
    final white = rgb(0.95, 0.95, 0.96);
    for (var i = 0; i < count; i++) {
      final d0 = i * step, d1 = (i + 1) * step;
      final up = const V3(0, 1, 0);
      // Asphalt, textured along the road (u across, v along).
      asphalt.quad(p(d0, -hw), p(d0, hw), p(d1, hw), p(d1, -hw), const Color(0xFFFFFFFF), up,
          uv: [(0, d0 / 14), (1, d0 / 14), (1, d1 / 14), (0, d1 / 14)]);
      // Kerbs: red and white every 4 m.
      final kerb = (i ~/ 2).isEven ? rgb(0.86, 0.12, 0.12) : white;
      kerbs.quad(p(d0, -hw - 1.2, 0.03), p(d0, -hw, 0.03), p(d1, -hw, 0.03), p(d1, -hw - 1.2, 0.03), kerb, up);
      kerbs.quad(p(d0, hw, 0.03), p(d0, hw + 1.2, 0.03), p(d1, hw + 1.2, 0.03), p(d1, hw, 0.03), kerb, up);
      // Verge between kerb and barrier.
      final verge = _isCity ? rgb(0.55, 0.55, 0.53) : Draw.adjusted(rgb(0.3, 0.6, 0.22), (i ~/ 3).isEven ? 0.9 : 1.0);
      kerbs.quad(p(d0, -hw - 2.5), p(d0, -hw - 1.2), p(d1, -hw - 1.2), p(d1, -hw - 2.5), verge, up);
      kerbs.quad(p(d0, hw + 1.2), p(d0, hw + 2.5), p(d1, hw + 2.5), p(d1, hw + 1.2), verge, up);
      // White edge lines, dashed lane lines.
      for (final edge in const [-hw + 0.25, hw - 0.55]) {
        paint.quad(p(d0, edge), p(d0, edge + 0.3), p(d1, edge + 0.3), p(d1, edge), white, up);
      }
      if (i % 6 < 2) {
        for (final lane in const [-2.3, 2.3]) {
          paint.quad(p(d0, lane - 0.12), p(d0, lane + 0.12), p(d1, lane + 0.12), p(d1, lane - 0.12), white, up);
        }
      }
      // Barriers: coloured panels with a white top rail, 4 m each.
      final colour = _barrierColours[(i ~/ 2) % _barrierColours.length];
      for (final side in const [-1.0, 1.0]) {
        final inner = side * (hw + 2.5), outer = side * (hw + 2.75);
        final inward = (track.right(d0 + 1) * -side);
        barriers.quad(p(d0, inner), p(d1, inner), p(d1, inner, 0.9), p(d0, inner, 0.9), colour, inward);
        barriers.quad(p(d0, outer), p(d1, outer), p(d1, outer, 0.9), p(d0, outer, 0.9), colour, inward * -1);
        barriers.quad(p(d0, inner, 0.9), p(d1, inner, 0.9), p(d1, inner, 1.1), p(d0, inner, 1.1), white, inward);
        barriers.quad(p(d0, outer, 0.9), p(d1, outer, 0.9), p(d1, outer, 1.1), p(d0, outer, 1.1), white, inward * -1);
        barriers.quad(p(d0, inner, 1.1), p(d1, inner, 1.1), p(d1, outer, 1.1), p(d0, outer, 1.1), white, up);
      }
      // Raised road: a deck under it and sides, so a bridge looks solid from below and beside.
      if (track.centre(d0).y > 0.5 || track.centre(d1).y > 0.5) {
        const w = hw + 2.75;
        under.quad(p(d0, w, -0.8), p(d0, -w, -0.8), p(d1, -w, -0.8), p(d1, w, -0.8), rgb(0.62, 0.62, 0.64), up * -1);
        for (final side in const [-1.0, 1.0]) {
          final out = track.right(d0 + 1) * side;
          under.quad(p(d0, side * w, -0.8), p(d1, side * w, -0.8), p(d1, side * w), p(d0, side * w), rgb(0.7, 0.7, 0.72), out);
        }
      }
    }
    // The start/finish line: a checker strip.
    for (var row = 0; row < 2; row++) {
      for (var col = 0; col < 14; col++) {
        final lat = -hw + col * 1.0, dd = row * 1.0;
        paint.quad(p(dd, lat, 0.005), p(dd, lat + 1, 0.005), p(dd + 1, lat + 1, 0.005), p(dd + 1, lat, 0.005),
            (row + col).isEven ? const Color(0xFFFFFFFF) : const Color(0xFF1E1E1E), const V3(0, 1, 0));
      }
    }
    // Boost pads: glowing blue with chevrons.
    final pads = _Batch();
    for (final pad in simulation.boostPads) {
      V3 q(double along, double lat) => track.position(pad.distance + along, pad.lateral + lat) + const V3(0, 0.01, 0);
      pads.quad(q(-2.5, -1.8), q(-2.5, 1.8), q(2.5, 1.8), q(2.5, -1.8), rgb(0.05, 0.55, 0.95), const V3(0, 1, 0));
      for (var row = 0; row < 2; row++) {
        final a = -1.6 + row * 2.2;
        V3 c(double along, double lat) => q(along, lat) + const V3(0, 0.01, 0);
        pads.quad(c(a, -1.4), c(a + 1.2, 0), c(a + 1.6, 0), c(a + 0.4, -1.4), rgb(0.75, 1, 1), const V3(0, 1, 0));
        pads.quad(c(a, 1.4), c(a + 0.4, 1.4), c(a + 1.6, 0), c(a + 1.2, 0), rgb(0.75, 1, 1), const V3(0, 1, 0));
      }
    }
    // The start gantry over the line: two pillars and a navy beam (the banner's words are drawn
    // by the overlay).
    final gantry = _Batch();
    {
      const span = TurboTrack.halfWidth + 2.4;
      final f = track.forward(0), r = track.right(0), base = track.centre(0);
      final pillar = rgb(0.95, 0.3, 0.25);
      gantry.box(base + r * -span, f, 0.7, 6.5, 0.7, pillar);
      gantry.box(base + r * span, f, 0.7, 6.5, 0.7, pillar);
      gantry.box(base, f, span * 2 + 0.7, 1.4, 0.4, rgb(0.12, 0.2, 0.45), lift: 5.5);
    }

    final asphaltMaterial = PhysicallyBasedMaterial(baseColorTexture: _Textures.asphalt())
      ..metallicFactor = 0
      ..roughnessFactor = 0.82
      ..depthLayer = 1;
    _add('road', asphalt, asphaltMaterial);
    _add('kerbs', kerbs, _plain(roughness: 0.7)..depthLayer = 1);
    _add('lines', paint, _plain(roughness: 0.6)..depthLayer = 2);
    _add('barriers', barriers, _plain(roughness: 0.5));
    _add('bridge', under, _plain(roughness: 0.9));
    _add('gantry', gantry, _plain(roughness: 0.5));
    _padMaterial = _plain(roughness: 0.3)
      ..depthLayer = 3
      ..emissiveFactor = vm.Vector4(0.1, 0.55, 1.0, 1)
      ..emissiveStrength = 1.5;
    _add('pads', pads, _padMaterial!, shadows: false);
  }

  static final _barrierColours = [
    rgb(0.9, 0.18, 0.18), rgb(0.95, 0.72, 0.08), rgb(0.12, 0.42, 0.9), rgb(0.16, 0.7, 0.34), rgb(0.5, 0.28, 0.85), rgb(0.95, 0.48, 0.08), //
  ];

  // Scenery

  void _buildScenery() {
    final solid = _Batch(), glass = _Batch(), lit = _Batch(), leaves = _Batch();
    final g = SeededRandom(track.length.round() + 7);
    const up = V3(0, 1, 0);
    for (final prop in overlay.props) {
      final f = prop.forward;
      final r = V3(-f.z, 0, f.x);
      switch (prop.kind) {
        case TurboPropKind.house:
          solid.box(prop.position, f, prop.width, prop.height, prop.depth, prop.color);
          // A hipped roof.
          final hw = prop.width / 2 + 0.4, hl = prop.depth / 2 + 0.4;
          V3 c(double x, double z) => prop.position + r * x + up * prop.height + f * z;
          final top = prop.position + up * (prop.height + 2.6);
          final ridgeA = top + r * -(hw * 0.35), ridgeB = top + r * (hw * 0.35);
          final roof = rgb(0.62, 0.24, 0.2);
          solid.quad(c(-hw, hl), c(hw, hl), ridgeB, ridgeA, roof, (f * 2.6 + up * hl).normalized);
          solid.quad(c(hw, -hl), c(-hw, -hl), ridgeA, ridgeB, roof, (f * -2.6 + up * hl).normalized);
          solid.tri(c(hw, hl), c(hw, -hl), ridgeB, roof, (r * 2.6 + up * hw).normalized);
          solid.tri(c(-hw, -hl), c(-hw, hl), ridgeA, roof, (r * -2.6 + up * hw).normalized);
          // Door and windows on the side facing the road.
          final front = prop.position + f * (prop.depth / 2 + 0.03);
          V3 at(double u, double v) => front + r * ((u - 0.5) * prop.width) + up * v;
          solid.quad(at(0.44, 0), at(0.56, 0), at(0.56, 2.1), at(0.44, 2.1), rgb(0.42, 0.27, 0.18), f);
          for (final u in const [0.15, 0.7]) {
            glass.quad(at(u, 1.4), at(u + 0.15, 1.4), at(u + 0.15, 2.8), at(u, 2.8), rgb(0.55, 0.72, 0.85), f);
          }
        case TurboPropKind.tree:
          solid.box(prop.position, f, 0.5, prop.height + 1, 0.5, rgb(0.4, 0.28, 0.18));
          for (var i = 0; i < 3; i++) {
            final radius = const [2.4, 1.9, 1.4][i];
            final at = prop.position + up * (prop.height + i * 1.3) + r * (i * 0.4 - 0.4);
            leaves.sphere(at, radius, Draw.adjusted(prop.color, 0.85 + g.next() * 0.25), seed: g.next());
          }
        case TurboPropKind.bush:
          leaves.sphere(prop.position + up * 0.6, 1.2, rgb(0.22, 0.5, 0.24), squashY: 0.7, seed: g.next());
        case TurboPropKind.tower:
          solid.box(prop.position, f, prop.width, prop.height, prop.depth, prop.color);
          // A flat roof edge, and rows of windows on all four sides.
          solid.box(prop.position, f, prop.width + 0.4, 0.6, prop.depth + 0.4, Draw.adjusted(prop.color, 0.8), lift: prop.height);
          final rows = (prop.height / 3.2).floor();
          for (final (normal, along, half, span) in [
            (f, r, prop.depth / 2, prop.width),
            (f * -1, r * -1, prop.depth / 2, prop.width),
            (r, f * -1, prop.width / 2, prop.depth),
            (r * -1, f, prop.width / 2, prop.depth),
          ]) {
            final cols = math.max(2, (span / 3).floor());
            final face = prop.position + normal * (half + 0.03);
            for (var row = 1; row < rows; row++) {
              for (var col = 0; col < cols; col++) {
                final u0 = (col + 0.2) / cols - 0.5, u1 = (col + 0.8) / cols - 0.5;
                final v0 = row * 3.2 - 2.0, v1 = row * 3.2 - 0.5;
                final on = _isSunset && ((row * 7 + col * 3 + prop.seed) % 5 == 0);
                final into = on ? lit : glass;
                into.quad(face + along * (u0 * span) + up * v0, face + along * (u1 * span) + up * v0,
                    face + along * (u1 * span) + up * v1, face + along * (u0 * span) + up * v1,
                    on ? rgb(1, 0.82, 0.5) : Draw.adjusted(prop.color, 0.55, 0.7), normal);
              }
            }
          }
        case TurboPropKind.parkedCar:
          solid.box(prop.position, r, 1.8, 0.8, 4.0, prop.color, lift: 0.3);
          solid.box(prop.position + r * -0.2, r, 1.5, 0.6, 2.0, rgb(0.2, 0.24, 0.3), lift: 1.1);
          for (final x in const [-0.8, 0.8]) {
            for (final z in const [-1.3, 1.3]) {
              solid.box(prop.position + f * x + r * z, r, 0.3, 0.6, 0.6, rgb(0.08, 0.08, 0.1));
            }
          }
        case TurboPropKind.lamp:
          solid.box(prop.position, f, 0.22, 6, 0.22, rgb(0.32, 0.33, 0.36));
          solid.box(prop.position + f * 0.8, f, 0.14, 0.14, 1.8, rgb(0.32, 0.33, 0.36), lift: 5.9);
          (_isSunset ? lit : solid).box(prop.position + f * 1.6, f, 0.5, 0.15, 0.7, rgb(1, 0.92, 0.75), lift: 5.75);
        case TurboPropKind.trafficLight:
          solid.box(prop.position, f, 0.22, 4.5, 0.22, rgb(0.25, 0.25, 0.27));
          solid.box(prop.position, f, 0.6, 1.6, 0.5, rgb(0.1, 0.1, 0.11), lift: 4.1);
          final lights = [rgb(1, 0.2, 0.16), rgb(1, 0.78, 0.05), rgb(0.2, 0.85, 0.35)];
          for (var i = 0; i < 3; i++) {
            lit.box(prop.position + f * 0.26, f, 0.3, 0.3, 0.02, lights[i], lift: 5.25 - i * 0.5);
          }
        case TurboPropKind.pillar:
          solid.box(prop.position, prop.forward, 1.2, prop.height, 1.2, rgb(0.72, 0.72, 0.75));
      }
    }
    _add('scenery', solid, _plain(roughness: 0.8));
    _add('leaves', leaves, _plain(roughness: 0.9));
    _add('glass', glass, _plain(roughness: 0.12)..metallicFactor = 0.4..depthLayer = 1, shadows: false);
    _add('lit', lit, _plain(roughness: 0.4)
      ..depthLayer = 1
      ..emissiveFactor = vm.Vector4(1, 1, 1, 1)
      ..emissiveStrength = 2.2, shadows: false);
  }

  PhysicallyBasedMaterial _plain({required double roughness}) => PhysicallyBasedMaterial()
    ..metallicFactor = 0
    ..roughnessFactor = roughness;

  /// Adds a batch as several nodes, one per 150 m square of the world, so whatever is out of view
  /// is skipped.
  void _add(String name, _Batch batch, Material material, {bool shadows = true}) {
    for (final entry in batch.chunks.entries) {
      final chunk = entry.value;
      if (chunk.isEmpty) continue;
      final node = Node(name: '$name ${entry.key}', mesh: Mesh(chunk.build(), material))..shadowStatic = true;
      if (!shadows) node.shadowCastingMode = ShadowCastingMode.off;
      scene.add(node);
    }
  }

  // Cars

  Future<void> _loadCars() async {
    final near = await loadScene('assets/models/race_car.glb');
    final far = await loadScene('assets/models/race_car_far.glb');
    for (var i = 0; i < simulation.cars.length; i++) {
      final model = i == 0 ? near : far.clone();
      final car = _Car(model, TurboRacer.forCar(i));
      _cars.add(car);
      scene.add(car.root);
    }
  }

  /// Every frame, before drawing: matches the overlay's camera, places the cars, pulses the pads.
  Camera frame() {
    if (!_ready || overlay.size.isEmpty) return camera;
    final f = overlay.cameraForward;
    var eye = overlay.cameraPosition;
    final shake = overlay.shakeOffset;
    if (shake != Offset.zero) {
      // The overlay is shaken on screen; move the eye the same few points (seen 10 m ahead).
      final r = V3(-f.z, 0, f.x).normalized;
      final k = 10 * math.tan(overlay.verticalFov / 2) * 2 / overlay.size.height;
      eye = eye - r * (shake.dx * k) + const V3(0, 1, 0) * (shake.dy * k);
    }
    camera
      ..position = _m(eye)
      ..target = _m(eye + f * 10)
      ..fovRadiansY = overlay.verticalFov;

    final player = simulation.player;
    for (var i = 0; i < _cars.length; i++) {
      final car = simulation.cars[i];
      final view = _cars[i];
      final d = car.progress;
      var base = track.position(d, car.lateral);
      if (i == 0) base = base + V3(0, overlay.playerHop, 0);
      final drift = math.atan(car.lateralVelocity / math.max(car.speed, 4)).clamp(-0.2, 0.2);
      final tf = track.forward(d), tr = track.right(d);
      final forward = (tf * math.cos(drift) + tr * math.sin(drift)).normalized;
      // Pitch with the road on slopes.
      final rise = track.centre(d + 2).y - track.centre(d - 2).y;
      final turn = (i == 0 ? simulation.steerInput : (car.lateralVelocity / 11).clamp(-1.0, 1.0)) * 0.35;
      final gap = player.progress - car.progress;
      view.place(_m(base), _m(forward), rise / 4, d, turn, faded: i > 0 && gap > 0 && gap < 10);
    }
    final pad = _padMaterial;
    if (pad != null && !overlay.reduceMotion) pad.emissiveStrength = 1.2 + 0.8 * math.sin(overlay.time * 8);
    return camera;
  }

  static vm.Vector3 _linear(Color c) =>
      vm.Vector3(_toLinear(c.r), _toLinear(c.g), _toLinear(c.b));

  static double _toLinear(double v) => v <= 0.04045 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
}

/// One race car: the model, recoloured in the racer's paint, with wheels that turn and steer.
class _Car {
  _Car(Node model, TurboRacer racer) {
    // The wheels tell which way the model faces and how big it is.
    for (final node in _all(model)) {
      switch (node.name) {
        case 'WheelFrontL':
        case 'WheelFrontR':
          _front.add((node, node.localTransform.clone()));
        case 'WheelRearL':
        case 'WheelRearR':
          _rear.add((node, node.localTransform.clone()));
      }
    }
    final bounds = model.combinedLocalBounds;
    final size = bounds == null ? vm.Vector3(2, 1.3, 4.6) : bounds.max - bounds.min;
    final forward = _axis(_front, _rear, size);
    final length = forward.x.abs() > forward.z.abs() ? size.x : size.z;
    final scale = 4.8 / length;
    final bottom = bounds?.min.y ?? 0;
    final centre = bounds == null ? vm.Vector3.zero() : (bounds.min + bounds.max) * 0.5;
    // Turn the model so it faces +Z, centred over the origin with its wheels on the ground.
    final yaw = math.atan2(forward.x, forward.z);
    final fit = vm.Matrix4.identity()
      ..scaleByDouble(scale, scale, scale, 1)
      ..rotateY(-yaw)
      ..translateByDouble(-centre.x, -bottom, -centre.z, 1);
    final holder = Node(name: 'fit', localTransform: fit)..add(model);
    root.add(holder);
    _wheelRadius = math.max(0.1, size.y * 0.18 * scale);

    // The body colour: the material named Paint, replaced by a copy in the racer's colour.
    for (final node in model.meshNodes) {
      for (final primitive in node.mesh!.primitives) {
        final material = primitive.material;
        if (material is! PhysicallyBasedMaterial) continue;
        final own = _copy(material);
        if (material.name == 'Paint') {
          final c = racer.paint;
          own.baseColorFactor = vm.Vector4(_lin(c.r), _lin(c.g), _lin(c.b), 1);
        }
        primitive.material = own;
        _materials.add(own);
      }
    }
  }

  final root = Node(name: 'car');
  final List<(Node, vm.Matrix4)> _front = [], _rear = [];
  final List<PhysicallyBasedMaterial> _materials = [];
  late final double _wheelRadius;
  bool _faded = false;

  static Iterable<Node> _all(Node node) sync* {
    yield node;
    for (final child in node.children) {
      yield* _all(child);
    }
  }

  static vm.Vector3 _axis(List<(Node, vm.Matrix4)> front, List<(Node, vm.Matrix4)> rear, vm.Vector3 size) {
    if (front.isEmpty || rear.isEmpty) return size.x > size.z ? vm.Vector3(1, 0, 0) : vm.Vector3(0, 0, 1);
    vm.Vector3 mid(List<(Node, vm.Matrix4)> wheels) =>
        wheels.map((w) => w.$1.globalTransform.getTranslation()).reduce((a, b) => a + b) / wheels.length.toDouble();
    final axis = mid(front) - mid(rear);
    axis.y = 0;
    return axis.length > 1e-4 ? axis.normalized() : vm.Vector3(0, 0, 1);
  }

  static double _lin(double v) => v <= 0.04045 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();

  static PhysicallyBasedMaterial _copy(PhysicallyBasedMaterial m) => PhysicallyBasedMaterial(
        baseColorTexture: m.baseColorTexture,
        metallicRoughnessTexture: m.metallicRoughnessTexture,
        normalTexture: m.normalTexture,
        emissiveTexture: m.emissiveTexture,
        occlusionTexture: m.occlusionTexture,
      )
        ..name = m.name
        ..baseColorFactor = m.baseColorFactor.clone()
        ..metallicFactor = m.metallicFactor
        ..roughnessFactor = m.roughnessFactor
        ..emissiveFactor = m.emissiveFactor.clone()
        ..emissiveStrength = m.emissiveStrength
        ..normalScale = m.normalScale
        ..occlusionStrength = m.occlusionStrength
        ..alphaMode = m.alphaMode
        ..alphaCutoff = m.alphaCutoff
        ..doubleSided = m.doubleSided;

  /// Puts the car at `position` facing `forward` (both already in the world's coordinates),
  /// tilted by `pitch` (rise over run), wheels rolled for `distance` metres and the front ones
  /// turned by `steer` radians.
  void place(vm.Vector3 position, vm.Vector3 forward, double pitch, double distance, double steer, {bool faded = false}) {
    final f = (forward..y = pitch).normalized();
    final up = vm.Vector3(0, 1, 0);
    final x = up.cross(f).normalized();
    final y = f.cross(x);
    root.localTransform = vm.Matrix4(
      x.x, x.y, x.z, 0, //
      y.x, y.y, y.z, 0,
      f.x, f.y, f.z, 0,
      position.x, position.y, position.z, 1,
    );
    final roll = distance / _wheelRadius;
    for (final (node, rest) in _rear) {
      node.localTransform = rest.clone()..rotateX(roll);
    }
    for (final (node, rest) in _front) {
      node.localTransform = rest.clone()
        ..rotateY(steer)
        ..rotateX(roll);
    }
    if (faded != _faded) {
      _faded = faded;
      for (final m in _materials) {
        m.alphaMode = faded ? AlphaMode.blend : AlphaMode.opaque;
        final c = m.baseColorFactor;
        m.baseColorFactor = vm.Vector4(c.x, c.y, c.z, faded ? 0.35 : 1);
      }
    }
  }
}

/// Triangles collected for one material, split into squares of the world.
class _Batch {
  final Map<(int, int), _Chunk> chunks = {};

  _Chunk _chunkAt(V3 p) => chunks.putIfAbsent(((p.x / 150).floor(), (p.z / 150).floor()), _Chunk.new);

  /// A flat four-sided face. `outward` is the side it is seen from.
  void quad(V3 a, V3 b, V3 c, V3 d, Color color, V3 outward, {List<(double, double)>? uv}) =>
      _chunkAt((a + c) * 0.5).face([a, b, c, d], color, outward, uv);

  void tri(V3 a, V3 b, V3 c, Color color, V3 outward) => _chunkAt(a).face([a, b, c], color, outward, null);

  /// A box standing on `base` (raised by `lift`), `width` across, `length` along `forward`.
  void box(V3 base, V3 forward, double width, double height, double length, Color color, {double lift = 0}) {
    final f = forward.normalized;
    final r = V3(-f.z, 0, f.x);
    const up = V3(0, 1, 0);
    final b = base + up * lift;
    V3 at(double x, double y, double z) => b + r * (x * width / 2) + up * (y * height) + f * (z * length / 2);
    final chunk = _chunkAt(base);
    chunk.face([at(-1, 1, -1), at(1, 1, -1), at(1, 1, 1), at(-1, 1, 1)], color, up, null);
    chunk.face([at(-1, 0, 1), at(1, 0, 1), at(1, 1, 1), at(-1, 1, 1)], color, f, null);
    chunk.face([at(1, 0, -1), at(-1, 0, -1), at(-1, 1, -1), at(1, 1, -1)], color, f * -1, null);
    chunk.face([at(1, 0, 1), at(1, 0, -1), at(1, 1, -1), at(1, 1, 1)], color, r, null);
    chunk.face([at(-1, 0, -1), at(-1, 0, 1), at(-1, 1, 1), at(-1, 1, -1)], color, r * -1, null);
    if (lift > 0) chunk.face([at(-1, 0, -1), at(-1, 0, 1), at(1, 0, 1), at(1, 0, -1)], color, up * -1, null);
  }

  /// A lumpy ball of leaves (an icosphere with each corner nudged in or out a little).
  void sphere(V3 centre, double radius, Color color, {double squashY = 1, double seed = 0}) {
    final chunk = _chunkAt(centre);
    for (final (a, b, c) in _Icosphere.faces) {
      V3 at(V3 n) {
        final wobble = 1 + 0.12 * math.sin((n.x * 5.1 + n.y * 3.7 + n.z * 4.3) + seed * 20);
        return centre + V3(n.x, n.y * squashY, n.z) * (radius * wobble);
      }

      final pa = at(a), pb = at(b), pc = at(c);
      chunk.face([pa, pb, pc], Draw.adjusted(color, 0.9 + 0.2 * (a.y + 1) / 2), ((pa + pb + pc) * (1 / 3)) - centre, null);
    }
  }
}

class _Chunk {
  final _positions = <double>[], _normals = <double>[], _colours = <double>[], _uvs = <double>[];
  final _indices = <int>[];

  bool get isEmpty => _indices.isEmpty;

  /// A flat convex face, its corners in order round its edge; turned to face `outward`.
  void face(List<V3> points, Color color, V3 outward, List<(double, double)>? uv) {
    // Into the world's left-handed coordinates.
    final p = [for (final q in points) vm.Vector3(-q.x, q.y, q.z)];
    final want = vm.Vector3(-outward.x, outward.y, outward.z);
    var normal = (p[1] - p[0]).cross(p[2] - p[0]);
    if (normal.length2 < 1e-12 && p.length > 3) normal = (p[2] - p[0]).cross(p[3] - p[0]);
    if (normal.length2 < 1e-12) return;
    normal.normalize();
    final flip = normal.dot(want) < 0;
    if (flip) normal.negate();
    final start = _positions.length ~/ 3;
    final r = _lin(color.r), g = _lin(color.g), b = _lin(color.b);
    for (var i = 0; i < p.length; i++) {
      _positions.addAll([p[i].x, p[i].y, p[i].z]);
      _normals.addAll([normal.x, normal.y, normal.z]);
      _colours.addAll([r, g, b, 1]);
      final t = uv == null ? (0.0, 0.0) : uv[i];
      _uvs.addAll([t.$1, t.$2]);
    }
    for (var i = 1; i + 1 < p.length; i++) {
      // Counter-clockwise seen from the side the face looks out of.
      if (flip ^ _windingFlip) {
        _indices.addAll([start, start + i + 1, start + i]);
      } else {
        _indices.addAll([start, start + i, start + i + 1]);
      }
    }
  }

  /// The engine's front faces wind counter-clockwise; a face whose corners turn the right-hand
  /// way round its normal is wound that way.
  static const _windingFlip = false;

  static double _lin(double v) => v <= 0.04045 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();

  MeshGeometry build() => MeshGeometry.fromArrays(
        positions: Float32List.fromList(_positions),
        normals: Float32List.fromList(_normals),
        colors: Float32List.fromList(_colours),
        texCoords: Float32List.fromList(_uvs),
        indices: _indices,
      );
}

/// A unit icosphere (one subdivision): 80 faces.
class _Icosphere {
  static final List<(V3, V3, V3)> faces = () {
    final t = (1 + math.sqrt(5)) / 2;
    var verts = [
      V3(-1, t, 0), V3(1, t, 0), V3(-1, -t, 0), V3(1, -t, 0), //
      V3(0, -1, t), V3(0, 1, t), V3(0, -1, -t), V3(0, 1, -t),
      V3(t, 0, -1), V3(t, 0, 1), V3(-t, 0, -1), V3(-t, 0, 1),
    ].map((v) => v.normalized).toList();
    const idx = [
      [0, 11, 5], [0, 5, 1], [0, 1, 7], [0, 7, 10], [0, 10, 11], [1, 5, 9], [5, 11, 4], [11, 10, 2], [10, 7, 6], [7, 1, 8], //
      [3, 9, 4], [3, 4, 2], [3, 2, 6], [3, 6, 8], [3, 8, 9], [4, 9, 5], [2, 4, 11], [6, 2, 10], [8, 6, 7], [9, 8, 1],
    ];
    final result = <(V3, V3, V3)>[];
    for (final f in idx) {
      final a = verts[f[0]], b = verts[f[1]], c = verts[f[2]];
      final ab = ((a + b) * 0.5).normalized, bc = ((b + c) * 0.5).normalized, ca = ((c + a) * 0.5).normalized;
      result.addAll([(a, ab, ca), (b, bc, ab), (c, ca, bc), (ab, bc, ca)]);
    }
    verts = const [];
    return result;
  }();
}

/// Small textures made in code, so nothing has to be downloaded.
class _Textures {
  static Texture2D _make(int size, (int, int, int) Function(int x, int y, double n) pixel) {
    final noise = _ValueNoise(size);
    final bytes = Uint8List(size * size * 4);
    for (var y = 0; y < size; y++) {
      for (var x = 0; x < size; x++) {
        final (r, g, b) = pixel(x, y, noise.at(x, y));
        final i = (y * size + x) * 4;
        bytes[i] = r.clamp(0, 255);
        bytes[i + 1] = g.clamp(0, 255);
        bytes[i + 2] = b.clamp(0, 255);
        bytes[i + 3] = 255;
      }
    }
    return Texture2D.fromPixels(bytes, size, size);
  }

  /// Dark grey asphalt with fine grit and a few pale stones.
  static Texture2D asphalt() {
    final grit = math.Random(3);
    return _make(256, (x, y, n) {
      var v = 62 + (n * 22).round() + grit.nextInt(18) - 9;
      if (grit.nextDouble() < 0.012) v += 45;
      return (v, v, v + 4);
    });
  }

  /// Short grass: greens with darker clumps and light blades.
  static Texture2D grass() {
    final blade = math.Random(5);
    return _make(256, (x, y, n) {
      final k = 0.75 + n * 0.4 + (blade.nextDouble() - 0.5) * 0.25;
      return ((70 * k).round(), (128 * k).round(), (48 * k).round());
    });
  }

  /// Pale paving slabs with joints.
  static Texture2D pavement() {
    final speck = math.Random(9);
    return _make(256, (x, y, n) {
      final joint = x % 64 < 2 || y % 64 < 2;
      var v = (joint ? 120 : 165) + (n * 18).round() + speck.nextInt(10) - 5;
      return (v, v - 2, v - 6);
    });
  }
}

/// Smooth random noise that tiles (four octaves of value noise).
class _ValueNoise {
  _ValueNoise(this.size) {
    final r = math.Random(17);
    for (var o = 0; o < 4; o++) {
      final cells = 4 << o;
      _grids.add([for (var i = 0; i < cells * cells; i++) r.nextDouble()]);
    }
  }

  final int size;
  final List<List<double>> _grids = [];

  double at(int x, int y) {
    var total = 0.0, weight = 0.0, amp = 1.0;
    for (var o = 0; o < _grids.length; o++) {
      final cells = 4 << o;
      final gx = x / size * cells, gy = y / size * cells;
      final x0 = gx.floor(), y0 = gy.floor();
      final fx = gx - x0, fy = gy - y0;
      double v(int i, int j) => _grids[o][(j % cells) * cells + (i % cells)];
      final sx = fx * fx * (3 - 2 * fx), sy = fy * fy * (3 - 2 * fy);
      final top = v(x0, y0) + (v(x0 + 1, y0) - v(x0, y0)) * sx;
      final bottom = v(x0, y0 + 1) + (v(x0 + 1, y0 + 1) - v(x0, y0 + 1)) * sx;
      total += (top + (bottom - top) * sy) * amp;
      weight += amp;
      amp *= 0.5;
    }
    return total / weight - 0.5;
  }
}
