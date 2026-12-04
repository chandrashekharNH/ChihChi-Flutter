/// A small repeatable random sequence (64-bit xorshift), so scenery lands in the same place every
/// time. Kept in [BigInt] so a web browser (whose integers are exact only to 53 bits) gets exactly
/// the same sequence as phones. Only used while laying out a scene, so the cost doesn't matter.
class SeededRandom {
  SeededRandom(int seed) : _state = ((BigInt.from(seed) * _golden) & _mask) | BigInt.one;

  static final _mask = (BigInt.one << 64) - BigInt.one;
  static final _golden = BigInt.parse('9E3779B97F4A7C15', radix: 16);
  static final _million = BigInt.from(1000000);

  BigInt _state;

  /// 0 ..< 1
  double next() {
    var x = _state;
    x ^= (x << 13) & _mask;
    x ^= x >> 7;
    x ^= (x << 17) & _mask;
    _state = x;
    return ((x >> 1) % _million).toInt() / 1000000;
  }
}
