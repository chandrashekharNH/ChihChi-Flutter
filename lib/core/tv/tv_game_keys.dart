import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../device_profile.dart';

/// Remote and controller buttons for a game screen.
///
/// On a TV, Back (or B) pauses a running game and resumes a paused one, the way TV games behave;
/// Menu / Start / Play-Pause does the same. Phones keep their own Back behaviour untouched, but a
/// keyboard's Esc (Chromebooks, tablets with a keyboard) pauses and resumes there too.
/// [buttons] adds controller shortcuts (e.g. Y = rotate) on every device that has a controller.
class TvGameKeys extends StatelessWidget {
  const TvGameKeys({
    super.key,
    required this.child,
    this.isPaused = false,
    this.onPause,
    this.onResume,
    this.buttons = const {},
  });

  final Widget child;
  final bool isPaused;
  final VoidCallback? onPause;
  final VoidCallback? onResume;
  final Map<LogicalKeyboardKey, VoidCallback> buttons;

  static final _backKeys = {LogicalKeyboardKey.goBack, LogicalKeyboardKey.escape, LogicalKeyboardKey.gameButtonB};
  static final _menuKeys = {
    LogicalKeyboardKey.gameButtonStart,
    LogicalKeyboardKey.mediaPlayPause,
    LogicalKeyboardKey.contextMenu,
  };

  @override
  Widget build(BuildContext context) {
    final isTv = DeviceProfile.of(context).isTv;
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onKeyEvent: (node, event) {
        final key = event.logicalKey;
        final pauseKey = key == LogicalKeyboardKey.escape || isTv && (_backKeys.contains(key) || _menuKeys.contains(key));
        if (event is! KeyDownEvent) {
          // Swallow the matching key-up/repeat too, so it never reaches the system as a Back.
          return pauseKey && (isPaused ? onResume : onPause) != null ? KeyEventResult.handled : KeyEventResult.ignored;
        }
        if (pauseKey) {
          final action = isPaused ? onResume : onPause;
          if (action == null) return KeyEventResult.ignored;
          action();
          return KeyEventResult.handled;
        }
        final button = buttons[key];
        if (button != null) {
          button();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: child,
    );
  }
}
