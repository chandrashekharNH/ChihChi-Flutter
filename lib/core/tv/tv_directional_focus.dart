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
    if (!vertical && _intoRow(focus, intent.direction)) return;
    final axis = vertical ? Axis.vertical : Axis.horizontal;
    var scrollable = Scrollable.maybeOf(context);
    while (scrollable != null && axisDirectionToAxis(scrollable.axisDirection) != axis) {
      scrollable = Scrollable.maybeOf(scrollable.context);
    }
    // The chosen button is outside the list (e.g. the back arrow on a page of text): scroll the page.
    scrollable ??= _pageScrollable(focus, axis);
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

  /// The first list on the current screen that can scroll along [axis].
  static ScrollableState? _pageScrollable(FocusNode focus, Axis axis) {
    final page = focus.nearestScope?.context;
    if (page is! Element) return null;
    ScrollableState? found;
    void visit(Element element) {
      if (found != null) return;
      if (element is StatefulElement && element.state is ScrollableState) {
        final state = element.state as ScrollableState;
        final position = state.position;
        if (axisDirectionToAxis(state.axisDirection) == axis &&
            position.hasContentDimensions &&
            position.maxScrollExtent > position.minScrollExtent) {
          found = state;
          return;
        }
      }
      element.visitChildElements(visit);
    }

    page.visitChildElements(visit);
    return found;
  }

  /// A button inside the chosen row (e.g. a delete button at the end of a list row): Flutter's
  /// Left / Right only look past the row's edge, so they could never reach it.
  static bool _intoRow(FocusNode focus, TraversalDirection direction) {
    final scope = focus.nearestScope;
    if (scope == null) return false;
    final row = focus.rect;
    final right = direction == TraversalDirection.right;
    FocusNode? best;
    for (final node in scope.traversalDescendants) {
      if (node == focus || !node.canRequestFocus) continue;
      final centre = node.rect.center;
      if (!row.contains(centre) || (right ? centre.dx <= row.center.dx : centre.dx >= row.center.dx)) continue;
      if (best == null || (centre.dx - row.center.dx).abs() < (best.rect.center.dx - row.center.dx).abs()) best = node;
    }
    best?.requestFocus();
    return best != null;
  }
}
