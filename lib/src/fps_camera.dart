import 'dart:async';
import 'dart:math' as math;

import 'camera.dart';
import 'input.dart';
import 'input_rx.dart';
import 'math/vec2.dart';
import 'math/vec3.dart';

/// First-person camera driven by rxdart mouse-delta stream + key state.
///
/// Usage:
/// ```dart
/// final fps = FpsCamera(position: Vec3(0, 1.6, 5));
///
/// @override Future<void> onLoad() async {
///   fps.activate();                         // subscribe to mouse deltas
///   window.setCursorMode(CursorMode.captured);
/// }
///
/// @override void onUpdate(double dt) => fps.update(dt);
///
/// @override void onRender(Renderer3D r, Camera _, double aspect) {
///   final vp = fps.toCamera().viewProjection(aspect);
///   r.drawMesh(..., mvp: vp * model);
/// }
/// ```
class FpsCamera {
  // ---- State -------------------------------------------------------------
  double yaw   = 0;    // degrees, 0 = looking towards -Z
  double pitch = 0;    // degrees, clamped to ±89

  Vec3 position;

  // ---- Settings ----------------------------------------------------------
  double movementSpeed    = 6.0;   // world units / second
  double sprintMultiplier = 2.5;
  double mouseSensitivity = 0.12;  // degrees per pixel

  /// When false, mouse deltas are ignored (cursor not captured).
  bool mouseLookEnabled = false;

  StreamSubscription<Vec2>? _deltaSub;

  FpsCamera({Vec3? position})
      : position = position ?? const Vec3(0, 1.6, 5);

  // ---- Directions --------------------------------------------------------

  Vec3 get forward {
    final yr = yaw   * math.pi / 180;
    final pr = pitch * math.pi / 180;
    return Vec3(
       math.cos(pr) * math.sin(yr),
       math.sin(pr),
      -math.cos(pr) * math.cos(yr),
    ).normalized();
  }

  Vec3 get right {
    final fwd = forward;
    final r   = const Vec3(0, 1, 0).cross(fwd);
    return r.length < 1e-4 ? const Vec3(1, 0, 0) : r.normalized();
  }

  Vec3 get up => right.cross(forward);

  // ---- Lifecycle ---------------------------------------------------------

  /// Start listening to [RxInput.mouseDelta].
  /// Call after creating the camera, before the game loop.
  void activate() {
    _deltaSub = RxInput.mouseDelta.listen(_applyDelta);
  }

  void deactivate() {
    _deltaSub?.cancel();
    _deltaSub = null;
  }

  void dispose() => deactivate();

  // ---- Per-frame update --------------------------------------------------

  /// Call every frame from [Game.onUpdate].
  void update(double dt) {
    final keys  = RxInput.currentKeys;
    final sprint = keys.contains(Key.leftShift);
    final speed  = movementSpeed * (sprint ? sprintMultiplier : 1.0);

    var vel = const Vec3(0, 0, 0);
    if (keys.contains(Key.w) || keys.contains(Key.up))    { vel = vel + forward; }
    if (keys.contains(Key.s) || keys.contains(Key.down))  { vel = vel - forward; }
    if (keys.contains(Key.a) || keys.contains(Key.left))  { vel = vel + right;   }
    if (keys.contains(Key.d) || keys.contains(Key.right)) { vel = vel - right;   }
    if (keys.contains(Key.space))                         { vel = vel + const Vec3(0, 1, 0); }
    if (keys.contains(Key.leftCtrl))                      { vel = vel - const Vec3(0, 1, 0); }

    if (vel.length > 1e-4) {
      position = position + vel.normalized() * (speed * dt);
    }
  }

  // ---- Build camera ------------------------------------------------------

  Camera toCamera({
    double fovDegrees = 70,
    double near       = 0.05,
    double far        = 1000,
  }) =>
      Camera(
        position:   position,
        target:     position + forward,
        up:         const Vec3(0, 1, 0),
        fovDegrees: fovDegrees,
        near:       near,
        far:        far,
      );

  // ---- Private -----------------------------------------------------------

  void _applyDelta(Vec2 delta) {
    if (!mouseLookEnabled) return;
    yaw   = (yaw   + delta.x * mouseSensitivity) % 360.0;
    pitch = (pitch - delta.y * mouseSensitivity).clamp(-89.0, 89.0);
  }
}
