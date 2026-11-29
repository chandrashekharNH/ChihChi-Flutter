import 'dart:math' as math;

import 'package:chihchi/features/parent/parent_gate_view.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('gate asks a two-digit number times a single digit', () {
    final r = math.Random(7);
    for (var i = 0; i < 500; i++) {
      final c = ParentGateChallenge.random(r);
      expect(c.lhs, inInclusiveRange(12, 19));
      expect(c.rhs, inInclusiveRange(3, 9));
      expect(c.answer, inInclusiveRange(36, 171));
    }
  });

  test('gate accepts only the product', () {
    const c = ParentGateChallenge(14, 6);
    expect(c.accepts('84'), isTrue);
    expect(c.accepts(' 84 '), isTrue);
    expect(c.accepts('20'), isFalse, reason: 'the sum is not the answer');
    expect(c.accepts(''), isFalse);
  });
}
