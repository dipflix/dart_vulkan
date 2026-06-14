import 'dart:async';
import 'dart:math' as math;
import 'package:dart_vulkan/dart_vulkan.dart';
import 'block.dart';
import 'world.dart';

class McPlayer {
  Vec3   position;
  double yaw   = 0; // degrees; 0 = looking -Z
  double pitch = 0; // degrees; clamped ±89
  Vec3   velocity = const Vec3(0, 0, 0);
  bool   onGround = false;
  bool   flyMode  = false;
  bool   mouseLook = false;

  static const _sensitivity = 0.12; // degrees per pixel
  static const walkSpeed    = 5.0;
  static const sprintSpeed  = 9.0;
  static const flySpeed     = 12.0;
  static const gravity      = -22.0;
  static const jumpVel      = 8.0;
  static const reach        = 6.0;
  static const _halfW       = 0.29;  // AABB XZ half-width
  static const _height      = 1.75; // AABB full height
  static const _eyeY        = 1.62; // eye Y offset from feet

  StreamSubscription<Vec2>? _deltaSub;

  McPlayer({required this.position});

  Vec3 get eyePos => Vec3(position.x, position.y + _eyeY, position.z);

  Vec3 get forward {
    final yr = yaw   * math.pi / 180;
    final pr = pitch * math.pi / 180;
    return Vec3(
       math.cos(pr) * math.sin(yr),
       math.sin(pr),
      -math.cos(pr) * math.cos(yr),
    ).normalized();
  }

  // Returns the right-strafe vector (matches FpsCamera convention: up.cross(fwd))
  Vec3 get _right {
    final r = const Vec3(0, 1, 0).cross(forward);
    return r.length < 1e-4 ? const Vec3(1, 0, 0) : r.normalized();
  }

  void enableLook() {
    mouseLook = true;
    _deltaSub ??= RxInput.mouseDelta.listen((d) {
      if (!mouseLook) return;
      yaw   = (yaw   + d.x * _sensitivity) % 360.0;
      pitch = (pitch - d.y * _sensitivity).clamp(-89.0, 89.0);
    });
  }

  void disableLook() => mouseLook = false;

  void dispose() {
    _deltaSub?.cancel();
    _deltaSub = null;
  }

  void update(double dt, Set<int> keys, World world) {
    final fwdH   = Vec3(forward.x, 0, forward.z).normalized();
    final rgt    = _right;
    final sprint = !flyMode && keys.contains(Key.leftCtrl);
    final spd    = flyMode ? flySpeed : (sprint ? sprintSpeed : walkSpeed);

    var move = const Vec3(0, 0, 0);
    if (keys.contains(Key.w)) { move = move + fwdH; }
    if (keys.contains(Key.s)) { move = move - fwdH; }
    if (keys.contains(Key.a)) { move = move + rgt; }   // up.cross(fwd) = left strafe
    if (keys.contains(Key.d)) { move = move - rgt; }

    if (flyMode) {
      if (keys.contains(Key.space))     { move = move + const Vec3(0, 1, 0); }
      if (keys.contains(Key.leftShift)) { move = move - const Vec3(0, 1, 0); }
      velocity = move.length > 1e-4 ? move.normalized() * spd : const Vec3(0, 0, 0);
    } else {
      if (move.length > 1e-4) {
        final hv = move.normalized() * spd;
        velocity = Vec3(hv.x, velocity.y, hv.z);
      } else {
        velocity = Vec3(0, velocity.y, 0);
      }
      velocity = Vec3(velocity.x, velocity.y + gravity * dt, velocity.z);
      if (keys.contains(Key.space) && onGround) {
        velocity = Vec3(velocity.x, jumpVel, velocity.z);
        onGround = false;
      }
    }

    _moveAndCollide(dt, world);
  }

  void _moveAndCollide(double dt, World world) {
    onGround = false;
    // Move each axis independently so the player slides along walls
    _tryMove(Vec3(velocity.x * dt, 0, 0), world);
    final ny = position + Vec3(0, velocity.y * dt, 0);
    if (_collides(ny, world)) {
      if (velocity.y < 0) { onGround = true; }
      velocity = Vec3(velocity.x, 0, velocity.z);
    } else {
      position = ny;
    }
    _tryMove(Vec3(0, 0, velocity.z * dt), world);
  }

  void _tryMove(Vec3 delta, World world) {
    final np = position + delta;
    if (!_collides(np, world)) { position = np; }
  }

  bool _collides(Vec3 pos, World world) {
    final x0 = (pos.x - _halfW).floor();
    final x1 = (pos.x + _halfW).floor();
    final y0 = pos.y.floor();
    final y1 = (pos.y + _height - 0.01).floor();
    final z0 = (pos.z - _halfW).floor();
    final z1 = (pos.z + _halfW).floor();
    for (var y = y0; y <= y1; y++) {
      for (var x = x0; x <= x1; x++) {
        for (var z = z0; z <= z1; z++) {
          if (world.getBlock(x, y, z).isSolid) { return true; }
        }
      }
    }
    return false;
  }

  Camera toCamera() => Camera(
    position:   eyePos,
    target:     eyePos + forward,
    up:         const Vec3(0, 1, 0),
    fovDegrees: 70,
    near:       0.05,
    far:        500,
  );
}
