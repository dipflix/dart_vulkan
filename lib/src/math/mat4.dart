import 'dart:math' as math;
import 'vec3.dart';

/// Column-major 4×4 matrix — matches the GLSL/Vulkan convention.
/// Internal storage: [m0..m15] where column j starts at index j*4.
class Mat4 {
  final List<double> _m;

  Mat4._(List<double> m) : _m = m;

  factory Mat4.identity() => Mat4._([
    1, 0, 0, 0,
    0, 1, 0, 0,
    0, 0, 1, 0,
    0, 0, 0, 1,
  ]);

  factory Mat4.zero() => Mat4._(List.filled(16, 0.0));

  /// Construct from an existing 16-element column-major list.
  factory Mat4.fromList(List<double> m) {
    assert(m.length == 16);
    return Mat4._(List.of(m));
  }

  /// Column-major data as a flat Float32-compatible list (16 doubles).
  List<double> get data => List.unmodifiable(_m);

  double operator [](int i) => _m[i];

  // ---- Common constructors -----------------------------------------------

  factory Mat4.orthographic({
    required double left,
    required double right,
    required double bottom,
    required double top,
    double near = -1,
    double far  = 1,
  }) {
    final rl = 1.0 / (right - left);
    final tb = 1.0 / (top - bottom);
    final fn = 1.0 / (far - near);
    return Mat4._([
       2 * rl,        0,         0, 0,
            0,   2 * tb,         0, 0,
            0,        0,    -2*fn, 0,
      -(right + left) * rl,
      -(top + bottom) * tb,
      -(far + near)   * fn,
       1,
    ]);
  }

  factory Mat4.perspective({
    required double fovRadians,
    required double aspect,
    required double near,
    required double far,
  }) {
    final f = 1.0 / math.tan(fovRadians / 2.0);
    final nf = 1.0 / (near - far);
    return Mat4._([
      f / aspect, 0,                       0,  0,
               0, f,                       0,  0,
               0, 0, (far + near) * nf,       -1,
               0, 0, 2 * far * near * nf,       0,
    ]);
  }

  factory Mat4.translation(Vec3 v) => Mat4._([
    1, 0, 0, 0,
    0, 1, 0, 0,
    0, 0, 1, 0,
    v.x, v.y, v.z, 1,
  ]);

  factory Mat4.scale(Vec3 v) => Mat4._([
    v.x, 0,   0,   0,
    0,   v.y, 0,   0,
    0,   0,   v.z, 0,
    0,   0,   0,   1,
  ]);

  /// View matrix — right-handed, matches OpenGL/Vulkan convention.
  factory Mat4.lookAt(Vec3 eye, Vec3 target, Vec3 up) {
    final z = (eye - target).normalized(); // camera backward (+Z)
    final x = up.cross(z).normalized();    // camera right   (+X)
    final y = z.cross(x);                  // corrected up   (+Y)
    return Mat4._([
      x.x, y.x, z.x, 0,
      x.y, y.y, z.y, 0,
      x.z, y.z, z.z, 0,
      -x.dot(eye), -y.dot(eye), -z.dot(eye), 1,
    ]);
  }

  factory Mat4.rotationZ(double radians) {
    final c = math.cos(radians);
    final s = math.sin(radians);
    return Mat4._([
       c, s, 0, 0,
      -s, c, 0, 0,
       0, 0, 1, 0,
       0, 0, 0, 1,
    ]);
  }

  factory Mat4.rotationX(double radians) {
    final c = math.cos(radians), s = math.sin(radians);
    return Mat4._([
      1, 0,  0, 0,
      0, c,  s, 0,
      0, -s, c, 0,
      0, 0,  0, 1,
    ]);
  }

  factory Mat4.rotationY(double radians) {
    final c = math.cos(radians), s = math.sin(radians);
    return Mat4._([
       c, 0, -s, 0,
       0, 1,  0, 0,
       s, 0,  c, 0,
       0, 0,  0, 1,
    ]);
  }

  // ---- Operators ----------------------------------------------------------

  Mat4 operator *(Mat4 o) {
    final a = _m;
    final b = o._m;
    final r = List.filled(16, 0.0);
    for (var row = 0; row < 4; row++) {
      for (var col = 0; col < 4; col++) {
        double sum = 0;
        for (var k = 0; k < 4; k++) {
          sum += a[k * 4 + row] * b[col * 4 + k];
        }
        r[col * 4 + row] = sum;
      }
    }
    return Mat4._(r);
  }

  @override
  String toString() {
    final rows = List.generate(
      4,
      (r) => [_m[r], _m[4+r], _m[8+r], _m[12+r]]
          .map((v) => v.toStringAsFixed(3))
          .join(', '),
    );
    return 'Mat4(\n  ${rows.join('\n  ')}\n)';
  }
}
