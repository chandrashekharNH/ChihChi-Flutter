import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../platform/app_platform.dart';

/// What a TV needs around the whole app:
/// - A TV gives apps a short 960 × 540 screen; the app's screens were made for tall phones and got
///   cut off. On a TV the app is laid out on a 1280 × 720 canvas and scaled to fit, so every screen
///   has a third more room (cards and buttons fit) and still fills the TV.
/// - Some TVs crop the picture's edges, so the safe area grows to Google's 5% TV margins;
///   the app's own SafeAreas then keep buttons and text in view while backgrounds fill the screen.
/// - On older, slower TVs the app's existing Reduce Motion look is used (no moving backgrounds).
/// - A new screen starts with nothing chosen, so the first remote press chooses its first button
///   (instead of doing nothing or only scrolling).
/// - Up / Down move out of a text field to the buttons around it.
class TvRoot extends StatelessWidget {
  const TvRoot({super.key, required this.child, this.lowPower = false, this.onBack});
  final Widget child;
  final bool lowPower;

  /// Back that reached the top unused (web app only; see `_webTvBack` in main.dart).
  final void Function()? onBack;

  static final _backKeys = {LogicalKeyboardKey.escape, LogicalKeyboardKey.goBack, LogicalKeyboardKey.browserBack};

  /// Up / Down leave a text field (its own keys would only move the cursor, trapping the remote in
  /// e.g. the Add Child name). Left / Right still move the cursor. The app's fields are one line.
  static const _leaveTextFields = <ShortcutActivator, Intent>{
    SingleActivator(LogicalKeyboardKey.arrowUp): DirectionalFocusIntent(TraversalDirection.up, ignoreTextFields: false),
    SingleActivator(LogicalKeyboardKey.arrowDown):
        DirectionalFocusIntent(TraversalDirection.down, ignoreTextFields: false),
  };

  /// The height the app is laid out for on a TV.
  static const _canvasHeight = 720.0;

  static final _remoteKeys = {
    LogicalKeyboardKey.arrowUp,
    LogicalKeyboardKey.arrowDown,
    LogicalKeyboardKey.arrowLeft,
    LogicalKeyboardKey.arrowRight,
    LogicalKeyboardKey.select,
    LogicalKeyboardKey.enter,
    LogicalKeyboardKey.gameButtonA,
  };

  /// Reached only when no button on the screen has focus (the key bubbled up to here).
  static KeyEventResult _chooseFirstButton(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent || !_remoteKeys.contains(event.logicalKey)) return KeyEventResult.ignored;
    final focused = FocusManager.instance.primaryFocus;
    if (focused != null && focused is! FocusScopeNode) return KeyEventResult.ignored;
    final scope = focused as FocusScopeNode? ?? FocusManager.instance.rootScope;
    return scope.nextFocus() ? KeyEventResult.handled : KeyEventResult.ignored;
  }

  static EdgeInsets _atLeast(EdgeInsets e, EdgeInsets margins) => EdgeInsets.fromLTRB(
        e.left < margins.left ? margins.left : e.left,
        e.top < margins.top ? margins.top : e.top,
        e.right < margins.right ? margins.right : e.right,
        e.bottom < margins.bottom ? margins.bottom : e.bottom,
      );

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    // Samsung/LG TV browsers report 1920×1080 at pixel ratio 1, so the 720 canvas is scaled up
    // there (Android TV reports about 540 and is only ever scaled down, as before).
    final scale = media.size.height > _canvasHeight && !AppPlatform.isWeb ? 1.0 : media.size.height / _canvasHeight;
    final canvas = media.size / scale;
    final margins = EdgeInsets.symmetric(horizontal: canvas.width * 0.05, vertical: canvas.height * 0.05);
    final data = media.copyWith(
      size: canvas,
      padding: _atLeast(media.padding / scale, margins),
      viewPadding: _atLeast(media.viewPadding / scale, margins),
      disableAnimations: media.disableAnimations || lowPower,
    );
    return Shortcuts(
      shortcuts: _leaveTextFields,
      child: Focus(
        canRequestFocus: false,
        skipTraversal: true,
        onKeyEvent: (node, event) {
          if (onBack != null && _backKeys.contains(event.logicalKey)) {
            if (event is KeyDownEvent) onBack!();
            return KeyEventResult.handled;
          }
          return _chooseFirstButton(node, event);
        },
        child: FittedBox(
          fit: BoxFit.fill,
          alignment: Alignment.topLeft,
          child: SizedBox.fromSize(size: canvas, child: MediaQuery(data: data, child: child)),
        ),
      ),
    );
  }
}
