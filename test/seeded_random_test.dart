import 'package:chihchi/core/ui/seeded_random.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the scenery sequence is the one the app always used', () {
    // First values of the original 64-bit int version, for a few seeds.
    expect(_first(SeededRandom(1), 4), [0.921494, 0.249787, 0.567515, 0.53113]);
    expect(_first(SeededRandom(42), 4), [0.170434, 0.204917, 0.573822, 0.179046]);
    expect(_first(SeededRandom(-7), 4), [0.030029, 0.212704, 0.614447, 0.668796]);
    final long = SeededRandom(123456789);
    for (var i = 0; i < 1000; i++) {
      long.next();
    }
    expect(long.next(), inInclusiveRange(0, 1));
  });
}

List<double> _first(SeededRandom r, int n) => [for (var i = 0; i < n; i++) r.next()];
