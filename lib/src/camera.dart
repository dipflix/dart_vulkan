import 'dart:math' as math;
import 'math/vec3.dart';
import 'math/mat4.dart';

/// Perspective camera with a position and look-at target.
class Camera {
  Vec3   position;
  Vec3   target;
  Vec3   up;
  double fovDegrees;
  double near;
  double far;

  Camera({
    this.position   = const Vec3(0, 2, 5),
    this.target     = const Vec3(0, 0, 0),
    this.up         = const Vec3(0, 1, 0),
    this.fovDegrees = 60.0,
    this.near       = 0.1,
    this.far        = 1000.0,
  });

  /// View matrix (world → camera space).
  Mat4 viewMatrix() => Mat4.lookAt(position, target, up);

  /// Projection matrix.
  Mat4 projectionMatrix(double aspectRatio) => Mat4.perspective(
    fovRadians: fovDegrees * math.pi / 180.0,
    aspect:     aspectRatio,
    near:       near,
    far:        far,
  );

  /// Combined view-projection matrix.
  Mat4 viewProjection(double aspectRatio) =>
      projectionMatrix(aspectRatio) * viewMatrix();
}
