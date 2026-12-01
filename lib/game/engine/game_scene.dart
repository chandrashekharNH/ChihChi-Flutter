import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../core/device_profile.dart';
import 'remote_control.dart';

export 'remote_control.dart' show RemoteTarget;

// A small 2D game engine shared by the games: a scene that updates every frame and paints itself,
// timers and tweens that follow the scene's clock (so pause and slow motion apply to them), and a
// widget that runs a scene. Coordinates are screen points with y pointing down.

double easeInOut(double t) => t <= 0 ? 0 : (t >= 1 ? 1 : t * t * (3 - 2 * t));
double easeOut(double t) => t <= 0 ? 0 : (t >= 1 ? 1 : 1 - (1 - t) * (1 - t));
double easeIn(double t) => t <= 0 ? 0 : (t >= 1 ? 1 : t * t);

/// Something that happens over time on the scene's clock.
class GameTween {
  GameTween(this.duration, this.onUpdate, {this.curve = easeInOut, this.onDone, this.delay = 0});
  final double duration;
  final void Function(double t) onUpdate;
  final double Function(double) curve;
  final VoidCallback? onDone;
  double delay;
  double _elapsed = 0;
  bool _cancelled = false;

  bool get isDone => _cancelled || _elapsed >= duration;
  void cancel() => _cancelled = true;

  /// Returns true once finished.
  bool step(double dt) {
    if (_cancelled) return true;
    if (delay > 0) {
      delay -= dt;
      if (delay > 0) return false;
      dt = -delay;
      delay = 0;
    }
    _elapsed += dt;
    onUpdate(curve(duration <= 0 ? 1 : math.min(1, _elapsed / duration)));
    if (_elapsed >= duration) {
      onDone?.call();
      return true;
    }
    return false;
  }
}

/// Runs tweens and delayed calls.
class Timeline {
  final List<GameTween> _tweens = [];

  GameTween tween(double duration, void Function(double t) onUpdate,
      {double Function(double) curve = easeInOut, VoidCallback? onDone, double delay = 0}) {
    final t = GameTween(duration, onUpdate, curve: curve, onDone: onDone, delay: delay);
    _tweens.add(t);
    return t;
  }

  /// Calls `action` after `seconds` of scene time.
  GameTween after(double seconds, VoidCallback action) => tween(0, (_) {}, delay: seconds, onDone: action);

  void update(double dt) {
    if (_tweens.isEmpty) return;
    final running = List.of(_tweens);
    for (final t in running) {
      if (t.step(dt)) _tweens.remove(t);
    }
  }

  void clear() {
    for (final t in _tweens) {
      t.cancel();
    }
    _tweens.clear();
  }

  bool get isEmpty => _tweens.isEmpty;
}

/// One game's world. Subclasses update their state in `update` and draw it in `render`.
abstract class GameScene extends ChangeNotifier {
  Size size = Size.zero;

  /// Seconds of scene time (stops while paused, slows in slow motion).
  double time = 0;
  bool isPaused = false;

  /// 1 normally; below 1 while a slow-motion power-up is running.
  double timeScale = 1;
  final timeline = Timeline();
  bool reduceMotion = false;

  /// Below 1, the scene is drawn into a smaller image and scaled up to fill the view: far fewer
  /// pixels for a slow graphics chip to fill (a 2015 TV), slightly softer picture. 1 elsewhere.
  double renderScale = 1;

  /// Called when the view first gets a size and whenever it changes.
  void resize(Size newSize) {}

  void update(double dt);
  void render(Canvas canvas);

  void tapDown(Offset position) {}
  void dragStart(Offset position) {}
  void dragUpdate(Offset position, Offset delta) {}
  void dragEnd() {}

  // TV remote / game controller. All optional: touch never uses these.

  /// True for games played by choosing things (bubbles, balloons, pieces). Their [GameView] then
  /// takes the remote's arrow keys and OK; other scenes leave keys alone.
  bool get usesRemote => false;

  /// What the remote can choose right now. Empty between rounds, while things fly in, etc.
  List<RemoteTarget> remoteTargets() => const [];

  /// The highlight moved onto [target] (a held puzzle piece follows it; the blaster turns to it).
  void remoteHover(RemoteTarget target) {}

  /// OK on [target]. By default exactly what tapping it does.
  void remoteActivate(RemoteTarget target) => tapDown(target.position);

  /// Back while the remote holds something (a lifted puzzle piece). True if handled here.
  bool remoteCancel() => false;

  /// Called by the view each frame with real seconds.
  void tick(double realDt) {
    if (isPaused) return;
    final dt = math.min(realDt, 0.05) * timeScale;
    time += dt;
    timeline.update(dt);
    update(dt);
  }

  void repaint() => notifyListeners();

  @mustCallSuper
  void disposeScene() => timeline.clear();
}

/// Shows a scene and runs it every frame.
class GameView extends StatefulWidget {
  const GameView({super.key, required this.scene, this.handlesDrag = false});
  final GameScene scene;
  final bool handlesDrag;

  @override
  State<GameView> createState() => _GameViewState();
}

class _GameViewState extends State<GameView> with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_onTick);
  Duration _last = Duration.zero;

  // The remote's highlight: which target it is on, and where that target last was.
  final _focus = FocusNode(debugLabel: 'GameView');
  Object? _selectedID;
  Offset? _lastPosition;

  @override
  void initState() {
    super.initState();
    _ticker.start();
  }

  void _onTick(Duration elapsed) {
    final dt = (elapsed - _last).inMicroseconds / 1e6;
    _last = elapsed;
    if (widget.scene.size == Size.zero) return;
    widget.scene.tick(dt);
    if (_isTv && widget.scene.usesRemote) _reclaimFocus();
    if (_selectedID != null) _followSelection();
    widget.scene.repaint();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _focus.dispose();
    super.dispose();
  }

  // Remote

  bool _isTv = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _isTv = DeviceProfile.of(context).isTv;
  }

  /// On a TV, when a card over the game closes (Resume, a wrong-answer note), nothing has focus;
  /// give it back to the game so the very next press moves the highlight, not some button.
  void _reclaimFocus() {
    final focused = FocusManager.instance.primaryFocus;
    if (focused == null || focused is FocusScopeNode) {
      if (_focus.context != null && ModalRoute.of(_focus.context!)?.isCurrent != false) _focus.requestFocus();
    }
  }

  bool get _showsRing => _focus.hasPrimaryFocus && FocusManager.instance.highlightMode == FocusHighlightMode.traditional;

  RemoteTarget? get _selected {
    final id = _selectedID;
    if (id == null || widget.scene.isPaused) return null;
    for (final t in widget.scene.remoteTargets()) {
      if (t.id == id) return t;
    }
    return null;
  }

  /// Keeps the highlight on its moving target; when the target is gone (caught, popped, placed),
  /// hops to whatever is now nearest, so the child never has to find the ring again.
  void _followSelection() {
    final current = _selected;
    if (current != null) {
      // Moving targets (balloons, bubbles): stay locked on, e.g. the blaster keeps aiming at it.
      if (current.position != _lastPosition) widget.scene.remoteHover(current);
      _lastPosition = current.position;
      return;
    }
    final targets = widget.scene.isPaused ? const <RemoteTarget>[] : widget.scene.remoteTargets();
    final next = RemoteNavigation.nearest(_lastPosition ?? _centre, targets, (t) => t.position);
    if (next != null) _select(next);
  }

  Offset get _centre => widget.scene.size.center(Offset.zero);

  void _select(RemoteTarget target) {
    _selectedID = target.id;
    _lastPosition = target.position;
    widget.scene.remoteHover(target);
  }

  Offset _global(Offset scenePoint) {
    final box = context.findRenderObject() as RenderBox?;
    return box == null ? scenePoint : box.localToGlobal(scenePoint);
  }

  static final _directions = {
    LogicalKeyboardKey.arrowUp: AxisDirection.up,
    LogicalKeyboardKey.arrowDown: AxisDirection.down,
    LogicalKeyboardKey.arrowLeft: AxisDirection.left,
    LogicalKeyboardKey.arrowRight: AxisDirection.right,
  };

  static final _okKeys = {
    LogicalKeyboardKey.select,
    LogicalKeyboardKey.enter,
    LogicalKeyboardKey.numpadEnter,
    LogicalKeyboardKey.space,
    LogicalKeyboardKey.gameButtonA,
  };

  /// Set when Back was used here (to put a piece down); its key-up must not reach Android, which
  /// acts on Back when the key is released and would leave the game.
  bool _swallowBackUp = false;

  static bool _isBack(LogicalKeyboardKey key) =>
      key == LogicalKeyboardKey.goBack || key == LogicalKeyboardKey.escape || key == LogicalKeyboardKey.gameButtonB;

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) {
      if (_swallowBackUp && _isBack(event.logicalKey)) {
        _swallowBackUp = false;
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }
    final scene = widget.scene;
    final targets = scene.isPaused ? const <RemoteTarget>[] : scene.remoteTargets();
    final current = _selected;
    final from = current?.position ?? _lastPosition ?? _centre;

    final direction = _directions[event.logicalKey];
    if (direction != null) {
      if (current == null && targets.isNotEmpty) {
        _select(RemoteNavigation.nearest(from, targets, (t) => t.position)!);
        return KeyEventResult.handled;
      }
      final others = targets.where((t) => t.id != current?.id);
      final next = RemoteNavigation.next(from, direction, others, (t) => t.position);
      if (next != null) {
        _select(next);
        return KeyEventResult.handled;
      }
      // Nothing more that way in the game. Only Up / Down move on to the screen's buttons (Pause,
      // Rotate, …): Left / Right stay in the game, so a child chasing a bubble to the edge, or
      // pressing while the next question is shown, doesn't land on Pause by accident.
      if (direction == AxisDirection.up || direction == AxisDirection.down) {
        RemoteNavigation.focusOutside(node, _global(from), direction);
      }
      return KeyEventResult.handled;
    }

    if (_okKeys.contains(event.logicalKey)) {
      if (event is KeyRepeatEvent) return KeyEventResult.handled;
      // Nothing to choose yet (the next question is showing): OK just waits. Cards that need a
      // press (Resume, Continue) take focus themselves.
      if (current != null) {
        scene.remoteActivate(current);
      } else if (targets.isNotEmpty) {
        _select(RemoteNavigation.nearest(from, targets, (t) => t.position)!);
      }
      return KeyEventResult.handled;
    }

    if (_isBack(event.logicalKey)) {
      if (event is KeyRepeatEvent) return _swallowBackUp ? KeyEventResult.handled : KeyEventResult.ignored;
      _swallowBackUp = scene.remoteCancel();
      return _swallowBackUp ? KeyEventResult.handled : KeyEventResult.ignored;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    widget.scene.reduceMotion = MediaQuery.of(context).disableAnimations;
    final remote = widget.scene.usesRemote;
    return Focus(
      focusNode: _focus,
      autofocus: remote,
      canRequestFocus: remote,
      skipTraversal: !remote,
      onKeyEvent: remote ? _onKey : null,
      child: LayoutBuilder(builder: (context, constraints) {
        final size = Size(constraints.maxWidth, constraints.maxHeight);
        if (size != widget.scene.size && size.width > 0 && size.height > 0) {
          widget.scene.size = size;
          widget.scene.resize(size);
        }
        final paint = RepaintBoundary(
          child: CustomPaint(
            painter: _ScenePainter(widget.scene, remote ? () => _showsRing ? _selected : null : null),
            size: size,
          ),
        );
        return Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: (e) {
            widget.scene.tapDown(e.localPosition);
            if (widget.handlesDrag) widget.scene.dragStart(e.localPosition);
          },
          onPointerMove: widget.handlesDrag ? (e) => widget.scene.dragUpdate(e.localPosition, e.delta) : null,
          onPointerUp: widget.handlesDrag ? (_) => widget.scene.dragEnd() : null,
          onPointerCancel: widget.handlesDrag ? (_) => widget.scene.dragEnd() : null,
          child: paint,
        );
      }),
    );
  }
}

class _ScenePainter extends CustomPainter {
  _ScenePainter(this.scene, [this.ring]) : super(repaint: scene);
  final GameScene scene;

  /// The remote's highlighted target, if a ring should show.
  final RemoteTarget? Function()? ring;

  @override
  void paint(Canvas canvas, Size size) {
    final k = scene.renderScale;
    if (k < 1 && size.width > 0 && size.height > 0) {
      final recorder = PictureRecorder();
      final small = Canvas(recorder)..scale(k);
      scene.render(small);
      final picture = recorder.endRecording();
      final image = picture.toImageSync((size.width * k).ceil(), (size.height * k).ceil());
      picture.dispose();
      canvas.drawImageRect(
        image,
        Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
        Offset.zero & size,
        Paint()..filterQuality = FilterQuality.low,
      );
      image.dispose();
    } else {
      scene.render(canvas);
    }
    final target = ring?.call();
    if (target != null) _paintRing(canvas, target, scene.time);
  }

  /// A thick white ring with a warm glow that gently pulses, easy to see from across the room.
  static void _paintRing(Canvas canvas, RemoteTarget target, double time) {
    final r = RemoteNavigation.ringRadius(target) * (1 + 0.05 * math.sin(time * 5));
    canvas.drawCircle(
      target.position,
      r,
      Paint()
        ..color = const Color(0xCCFFD54F)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 12
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
    );
    canvas.drawCircle(
      target.position,
      r,
      Paint()
        ..color = const Color(0xFFFFFFFF)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5,
    );
  }

  @override
  bool shouldRepaint(_ScenePainter old) => old.scene != scene;
}
