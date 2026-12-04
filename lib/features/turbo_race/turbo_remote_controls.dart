import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../core/device_profile.dart';
import '../../core/tv/gamepad_input.dart';
import 'turbo_race_view_model.dart';

/// Turbo Race with a TV remote or game controller.
///
/// A finger holds to drive; a remote has one D-pad, so once the remote is used the car drives
/// itself (as if held) and the D-pad steers: Left / Right steer, Down slows down, OK boosts.
/// A controller's stick steers smoothly and its triggers drive and brake. Touch is untouched:
/// none of this runs until a key or stick is used.
class TurboRemoteControls extends StatefulWidget {
  const TurboRemoteControls({super.key, required this.vm, required this.child});

  final TurboRaceViewModel vm;
  final Widget child;

  @override
  State<TurboRemoteControls> createState() => _TurboRemoteControlsState();
}

class _TurboRemoteControlsState extends State<TurboRemoteControls> {
  final _focus = FocusNode(debugLabel: 'TurboRemoteControls');
  final _gamepad = GamepadInput();

  bool _driving = false;
  bool _left = false, _right = false;
  bool _keyBrake = false, _stickBrake = false;

  /// Full lock on a key would be twitchy; this matches a firm finger slide.
  static const _keySteer = 0.85;

  @override
  void initState() {
    super.initState();
    _gamepad.addListener(_onAxes);
    // On a TV there is no finger to hold: drive from the start, so "Hold to drive" never shows.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && DeviceProfile.of(context).isTv) {
        _drive();
        FocusManager.instance.addListener(_reclaimFocus);
      }
    });
  }

  /// When the pause card closes nothing has focus; take it back so the D-pad steers again.
  void _reclaimFocus() {
    final focused = FocusManager.instance.primaryFocus;
    if (!mounted || !(focused == null || focused is FocusScopeNode)) return;
    if (ModalRoute.of(context)?.isCurrent == false) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  @override
  void didUpdateWidget(TurboRemoteControls old) {
    super.didUpdateWidget(old);
    // A new race (Play again): carry on driving the remote way.
    if (old.vm != widget.vm && _driving) _applyThrottle();
  }

  @override
  void dispose() {
    FocusManager.instance.removeListener(_reclaimFocus);
    _gamepad
      ..removeListener(_onAxes)
      ..dispose();
    _focus.dispose();
    super.dispose();
  }

  void _drive() {
    _driving = true;
    _applyThrottle();
  }

  void _applyThrottle() => widget.vm.setHolding(_driving && !_keyBrake && !_stickBrake);

  void _applyKeySteer() => widget.vm.setSteer(((_right ? 1 : 0) - (_left ? 1 : 0)) * _keySteer);

  void _onAxes() {
    final axes = _gamepad.value;
    _stickBrake = axes.brake > 0.3;
    if (axes.x != 0 || axes.gas > 0.3) _driving = true;
    if (!_left && !_right) widget.vm.setSteer(axes.x);
    _applyThrottle();
  }

  static final _okKeys = {
    LogicalKeyboardKey.select,
    LogicalKeyboardKey.enter,
    LogicalKeyboardKey.numpadEnter,
    LogicalKeyboardKey.space,
    LogicalKeyboardKey.gameButtonA,
  };

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    final key = event.logicalKey;
    final down = event is! KeyUpEvent;
    if (key == LogicalKeyboardKey.arrowLeft || key == LogicalKeyboardKey.arrowRight) {
      if (key == LogicalKeyboardKey.arrowLeft) {
        _left = down;
      } else {
        _right = down;
      }
      if (down) _driving = true;
      _applyKeySteer();
      _applyThrottle();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowDown || key == LogicalKeyboardKey.gameButtonLeft2) {
      _keyBrake = down;
      _drive();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.gameButtonRight2) {
      if (down) _drive();
      return KeyEventResult.handled;
    }
    if (_okKeys.contains(key) || key == LogicalKeyboardKey.gameButtonX) {
      if (event is KeyDownEvent) {
        _drive();
        widget.vm.fireBoost();
      }
      return KeyEventResult.handled;
    }
    // Up and everything else: normal focus moves (Up reaches the Pause button).
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    return Focus(focusNode: _focus, autofocus: true, onKeyEvent: _onKey, child: widget.child);
  }
}
