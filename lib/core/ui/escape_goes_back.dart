import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// A keyboard's Esc goes back a screen, like the system Back button (Chromebooks, tablets with a
/// keyboard). Only Esc that no screen used itself: dialogs close themselves, games pause. On the
/// first screen it does nothing (it never closes the app).
class EscapeGoesBack extends StatelessWidget {
  const EscapeGoesBack({super.key, required this.navigatorKey, required this.child});

  final GlobalKey<NavigatorState> navigatorKey;
  final Widget child;

  @override
  Widget build(BuildContext context) => Focus(
        canRequestFocus: false,
        skipTraversal: true,
        onKeyEvent: (node, event) {
          if (event.logicalKey != LogicalKeyboardKey.escape) return KeyEventResult.ignored;
          if (event is KeyDownEvent) navigatorKey.currentState?.maybePop();
          return KeyEventResult.handled;
        },
        child: child,
      );
}
