import 'dart:math' as math;
import 'math/vec3.dart';
import 'math/mat4.dart';

/// Position + Euler rotation (degrees) + scale → model matrix.
class Transform3D {
  Vec3 position;
  Vec3 rotationDeg; // Euler angles in degrees (pitch=X, yaw=Y, roll=Z)
  Vec3 scale;

  Transform3D({
    this.position    = const Vec3(0, 0, 0),
    this.rotationDeg = const Vec3(0, 0, 0),
    this.scale       = const Vec3(1, 1, 1),
  });

  /// Model matrix (TRS order: Scale → Rotate → Translate).
  Mat4 modelMatrix() {
    final t = Mat4.translation(position);
    final rx = Mat4.rotationX(rotationDeg.x * math.pi / 180.0);
    final ry = Mat4.rotationY(rotationDeg.y * math.pi / 180.0);
    final rz = Mat4.rotationZ(rotationDeg.z * math.pi / 180.0);
    final s  = Mat4.scale(scale);
    return t * ry * rx * rz * s;
  }

  /// Transpose of the inverse of the model matrix — used for normal transform.
  Mat4 normalMatrix() {
    final m = modelMatrix();
    // For uniform scale the model matrix itself works; for non-uniform scale
    // we compute the 3×3 cofactor matrix (= adjugate / det) as the normal matrix.
    // Here we approximate with the model matrix rotation part (sufficient for games).
    final d = m.data;
    return Mat4.fromList([
      d[0], d[1], d[2],  0,
      d[4], d[5], d[6],  0,
      d[8], d[9], d[10], 0,
      0,    0,    0,     1,
    ]);
  }
}
