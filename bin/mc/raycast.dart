import 'package:dart_vulkan/dart_vulkan.dart';
import 'block.dart';
import 'world.dart';

// DDA voxel traversal — returns the first solid block hit along [dir].
// [normal] is the face of the block that was entered (points away from block).
({int x, int y, int z, Vec3 normal})? castRay(
    Vec3 origin, Vec3 dir, double maxDist, World world) {
  int bx = origin.x.floor();
  int by = origin.y.floor();
  int bz = origin.z.floor();

  final sx = dir.x >= 0 ? 1 : -1;
  final sy = dir.y >= 0 ? 1 : -1;
  final sz = dir.z >= 0 ? 1 : -1;

  // Steps needed to cross one block in each axis
  final idx = dir.x.abs() < 1e-9 ? double.infinity : 1.0 / dir.x.abs();
  final idy = dir.y.abs() < 1e-9 ? double.infinity : 1.0 / dir.y.abs();
  final idz = dir.z.abs() < 1e-9 ? double.infinity : 1.0 / dir.z.abs();

  // Distance to first grid crossing in each axis
  var tx = sx > 0 ? (bx + 1 - origin.x) * idx : (origin.x - bx) * idx;
  var ty = sy > 0 ? (by + 1 - origin.y) * idy : (origin.y - by) * idy;
  var tz = sz > 0 ? (bz + 1 - origin.z) * idz : (origin.z - bz) * idz;

  var normal = const Vec3(0, 1, 0);
  var dist   = 0.0;

  while (dist < maxDist) {
    if (world.getBlock(bx, by, bz).isSolid) {
      return (x: bx, y: by, z: bz, normal: normal);
    }
    if (tx <= ty && tx <= tz) {
      dist = tx; tx += idx; bx += sx;
      normal = Vec3(-sx.toDouble(), 0, 0);
    } else if (ty <= tz) {
      dist = ty; ty += idy; by += sy;
      normal = Vec3(0, -sy.toDouble(), 0);
    } else {
      dist = tz; tz += idz; bz += sz;
      normal = Vec3(0, 0, -sz.toDouble());
    }
  }
  return null;
}
