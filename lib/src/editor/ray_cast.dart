import 'dart:math' as math;
import '../math/vec3.dart';

/// Builds a world-space ray from a camera and shoots it against AABBs.
class RayCaster {
  final Vec3   eye;
  final Vec3   forward;
  final Vec3   right;
  final Vec3   up;
  final double fovDegrees;

  const RayCaster({
    required this.eye,
    required this.forward,
    required this.right,
    required this.up,
    required this.fovDegrees,
  });

  /// Returns a unit ray direction for the given pixel position.
  /// [mouseX], [mouseY] — pixel coords (top-left = 0,0).
  Vec3 rayDirection(double mouseX, double mouseY, int width, int height) {
    final ndcX  = (mouseX / width)  * 2.0 - 1.0;
    final ndcY  = 1.0 - (mouseY / height) * 2.0;
    final tanHF = math.tan(fovDegrees * math.pi / 360.0); // half-fov
    final aspect = width / height.toDouble();
    return (forward
        + right * (ndcX * aspect * tanHF)
        + up    * (ndcY * tanHF)
    ).normalized();
  }

  /// Slab AABB intersection test.
  /// Returns distance to nearest hit, or null if the ray misses.
  double? intersectAABB(Vec3 rayDir, Vec3 bMin, Vec3 bMax) {
    final dirs  = [rayDir.x,  rayDir.y,  rayDir.z];
    final origs = [eye.x,     eye.y,     eye.z];
    final lo    = [bMin.x,    bMin.y,    bMin.z];
    final hi    = [bMax.x,    bMax.y,    bMax.z];

    double tMin = double.negativeInfinity;
    double tMax = double.infinity;

    for (var i = 0; i < 3; i++) {
      final d = dirs[i];
      final o = origs[i];
      if (d.abs() < 1e-8) {
        if (o < lo[i] || o > hi[i]) return null;
      } else {
        var t1 = (lo[i] - o) / d;
        var t2 = (hi[i] - o) / d;
        if (t1 > t2) { final tmp = t1; t1 = t2; t2 = tmp; }
        tMin = math.max(tMin, t1);
        tMax = math.min(tMax, t2);
        if (tMin > tMax) return null;
      }
    }
    if (tMax < 0) return null;
    return tMin >= 0 ? tMin : tMax;
  }
}
