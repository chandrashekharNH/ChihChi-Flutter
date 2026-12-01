import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// Something in a game that a TV remote can choose: a bubble, a balloon, a puzzle piece or slot.
@immutable
class RemoteTarget {
  const RemoteTarget(this.id, this.position, this.radius);

  /// Stays the same while the thing moves, so the highlight can follow it.
  final Object id;

  /// Centre, in scene coordinates (the same as `GameScene.tapDown`).
  final Offset position;

  /// Rough size, for drawing the highlight ring.
  final double radius;
}

/// Pure rules for moving the remote's highlight. Kept apart so they are easy to test.
abstract final class RemoteNavigation {
  /// The closest target in [direction] from [from], preferring ones straight ahead over ones off to
  /// the side. Null when nothing lies that way.
  static T? next<T>(Offset from, AxisDirection direction, Iterable<T> candidates, Offset Function(T) positionOf) {
    T? best;
    var bestScore = double.infinity;
    for (final c in candidates) {
      final d = positionOf(c) - from;
      final (ahead, side) = switch (direction) {
        AxisDirection.up => (-d.dy, d.dx.abs()),
        AxisDirection.down => (d.dy, d.dx.abs()),
        AxisDirection.left => (-d.dx, d.dy.abs()),
        AxisDirection.right => (d.dx, d.dy.abs()),
      };
      // Must be clearly that way: more ahead than a few pixels, and not further sideways than ahead
      // by too much (a 60° cone either side keeps diagonal layouts reachable).
      if (ahead <= 4 || side > ahead * 1.8) continue;
      final score = ahead + side * 2;
      if (score < bestScore) {
        bestScore = score;
        best = c;
      }
    }
    return best;
  }

  /// The target nearest [point] (where the highlight starts, or where it jumps when its target goes).
  static T? nearest<T>(Offset point, Iterable<T> candidates, Offset Function(T) positionOf) {
    T? best;
    var bestDistance = double.infinity;
    for (final c in candidates) {
      final distance = (positionOf(c) - point).distanceSquared;
      if (distance < bestDistance) {
        bestDistance = distance;
        best = c;
      }
    }
    return best;
  }

  /// Moves keyboard focus from [point] (global) to the nearest other focusable widget in
  /// [direction] on the same screen, e.g. from the game to its Pause or Rotate button.
  /// [direction] null means "nearest in any direction". False if there is none.
  static bool focusOutside(FocusNode from, Offset point, AxisDirection? direction) {
    final scope = from.nearestScope;
    if (scope == null) return false;
    final others = scope.traversalDescendants.where((n) => n != from && n.canRequestFocus && n.context != null);
    final target = direction == null
        ? nearest<FocusNode>(point, others, (n) => n.rect.center)
        : next<FocusNode>(point, direction, others, (n) => n.rect.center);
    if (target == null) return false;
    target.requestFocus();
    Scrollable.ensureVisible(target.context!, alignment: 0.5, duration: const Duration(milliseconds: 150));
    return true;
  }

  /// Ring radius for a target, never too small to see from the sofa.
  static double ringRadius(RemoteTarget t) => math.max(t.radius + 10, 34);
}
