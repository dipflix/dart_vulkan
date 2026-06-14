import 'dart:math' as math;

class Vec2 {
  final double x;
  final double y;

  const Vec2(this.x, this.y);
  const Vec2.zero() : x = 0, y = 0;
  const Vec2.one() : x = 1, y = 1;

  Vec2 operator +(Vec2 o) => Vec2(x + o.x, y + o.y);
  Vec2 operator -(Vec2 o) => Vec2(x - o.x, y - o.y);
  Vec2 operator *(double s) => Vec2(x * s, y * s);
  Vec2 operator /(double s) => Vec2(x / s, y / s);
  Vec2 operator -() => Vec2(-x, -y);

  double get length => math.sqrt(x * x + y * y);
  double get lengthSquared => x * x + y * y;
  Vec2 normalized() {
    final l = length;
    return l > 0 ? Vec2(x / l, y / l) : const Vec2.zero();
  }

  double dot(Vec2 o) => x * o.x + y * o.y;
  Vec2 abs() => Vec2(x.abs(), y.abs());
  Vec2 clamp(Vec2 lo, Vec2 hi) =>
      Vec2(x.clamp(lo.x, hi.x), y.clamp(lo.y, hi.y));

  static Vec2 lerp(Vec2 a, Vec2 b, double t) =>
      Vec2(a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t);

  Vec2 copyWith({double? x, double? y}) => Vec2(x ?? this.x, y ?? this.y);

  @override
  String toString() => 'Vec2($x, $y)';

  @override
  bool operator ==(Object other) => other is Vec2 && x == other.x && y == other.y;

  @override
  int get hashCode => Object.hash(x, y);
}
