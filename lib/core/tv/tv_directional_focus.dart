import 'package:flutter/widgets.dart';

/// Arrow keys on a TV: move to the next button that way, and when there is none on screen, scroll
/// the list a little and try again.
///
/// Long lists build only what is on screen, so without this the remote stops at the last visible
/// card (e.g. the Parent Dashboard never reaches Settings).
class TvDirectionalFocusAction extends DirectionalFocusAction {
  @override
  void invoke(DirectionalFocusIntent intent) {
    final focus = primaryFocus;
    if (focus == null) return;
    if (focus.focusInDirection(intent.direction)) return;
    final context = focus.context;
    if (context == null) return;

    final vertical = intent.direction == TraversalDirection.up || intent.direction == TraversalDirection.down;
    final axis = vertical ? Axis.vertical : Axis.horizontal;
    var scrollable = Scrollable.maybeOf(context);
    while (scrollable != null && axisDirectionToAxis(scrollable.axisDirection) != axis) {
      scrollable = Scrollable.maybeOf(scrollable.context);
    }
    if (scrollable == null) return;

    final position = scrollable.position;
    final towardEnd = intent.direction == TraversalDirection.down || intent.direction == TraversalDirection.right;
    final reversed = scrollable.axisDirection == AxisDirection.up || scrollable.axisDirection == AxisDirection.left;
    final sign = (towardEnd != reversed) ? 1.0 : -1.0;
    final target = (position.pixels + sign * position.viewportDimension * 0.4)
        .clamp(position.minScrollExtent, position.maxScrollExtent)
        .toDouble();
    if ((target - position.pixels).abs() < 1) return;
    position.animateTo(target, duration: const Duration(milliseconds: 180), curve: Curves.easeOut).then((_) {
      // The newly shown cards exist now; move onto one if it lies that way.
      if (focus.hasPrimaryFocus) focus.focusInDirection(intent.direction);
    });
  }
}
