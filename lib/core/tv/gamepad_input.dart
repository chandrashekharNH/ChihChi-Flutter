import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// A game controller's analog stick and triggers (Android), for smooth steering.
/// Buttons and the D-pad already arrive as ordinary key events; only the analog values come here.
@immutable
class GamepadAxes {
  const GamepadAxes({this.x = 0, this.gas = 0, this.brake = 0});

  /// Left stick, −1 (left) … 1 (right), with a small dead zone already applied.
  final double x;

  /// Right trigger 0 … 1.
  final double gas;

  /// Left trigger 0 … 1.
  final double brake;

  static const zero = GamepadAxes();

  static double _deadZone(double v) => v.abs() < 0.15 ? 0 : v;

  factory GamepadAxes.fromMap(Map<Object?, Object?> map) => GamepadAxes(
        x: _deadZone(((map['x'] as num?) ?? 0).toDouble().clamp(-1.0, 1.0)),
        gas: ((map['gas'] as num?) ?? 0).toDouble().clamp(0.0, 1.0),
        brake: ((map['brake'] as num?) ?? 0).toDouble().clamp(0.0, 1.0),
      );
}

/// Listens to the `chihchi/gamepad` channel while a screen that steers is open.
class GamepadInput extends ValueNotifier<GamepadAxes> {
  GamepadInput() : super(GamepadAxes.zero) {
    _channel.setMethodCallHandler(_onCall);
  }

  static const _channel = MethodChannel('chihchi/gamepad');

  /// True once any analog input has arrived, so screens can prefer it over keys.
  bool hasAnalog = false;

  Future<Object?> _onCall(MethodCall call) async {
    if (call.method == 'axes' && call.arguments is Map) {
      hasAnalog = true;
      value = GamepadAxes.fromMap(call.arguments as Map);
    }
    return null;
  }

  @override
  void dispose() {
    _channel.setMethodCallHandler(null);
    super.dispose();
  }
}
