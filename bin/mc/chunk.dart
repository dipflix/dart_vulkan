import 'dart:ffi' as ffi;
import 'dart:typed_data';
import 'package:ffi/ffi.dart';
import 'package:dart_vulkan/dart_vulkan.dart';
import 'atlas.dart';
import 'block.dart';

const kChunkW = 16;
const kChunkH = 64;
const kChunkD = 16;

// One contiguous vertex+index batch stored entirely in FFI memory.
// Created once when the chunk mesh is built; freed when chunk is discarded.
// This allows zero-allocation rendering via Renderer3D.drawRaw().
class _Batch {
  final ffi.Pointer<ffi.Float>  verts; // 12 floats per vertex
  final ffi.Pointer<ffi.Uint16> idxs;
  final int vertCount;
  final int idxCount;

  _Batch(this.verts, this.idxs, this.vertCount, this.idxCount);

  void dispose() {
    calloc.free(verts);
    calloc.free(idxs);
  }
}

class Chunk {
  final int cx, cz;
  final Uint8List _data = Uint8List(kChunkW * kChunkH * kChunkD);

  List<_Batch> _batches = const [];
  bool dirty = true;

  Chunk(this.cx, this.cz);

  int _idx(int x, int y, int z) => y * kChunkW * kChunkD + z * kChunkW + x;

  BlockType get(int x, int y, int z) {
    if (x < 0 || x >= kChunkW || y < 0 || y >= kChunkH || z < 0 || z >= kChunkD) {
      return BlockType.air;
    }
    return BlockType.values[_data[_idx(x, y, z)]];
  }

  void set(int x, int y, int z, BlockType t) {
    if (x < 0 || x >= kChunkW || y < 0 || y >= kChunkH || z < 0 || z >= kChunkD) return;
    _data[_idx(x, y, z)] = t.index;
    dirty = true;
  }

  // ---- Rendering -----------------------------------------------------------

  void draw(Renderer3D r, Mat4 vp) {
    for (final b in _batches) {
      r.drawRaw(b.verts, b.vertCount, b.idxs, b.idxCount, vp);
    }
  }

  void dispose() {
    for (final b in _batches) { b.dispose(); }
    _batches = const [];
  }

  // ---- Mesh construction ---------------------------------------------------

  // Neighbor deltas for 6 faces (parallel arrays: +Y -Y +Z -Z +X -X)
  static const _ndx = [ 0,  0,  0,  0,  1, -1];
  static const _ndy = [ 1, -1,  0,  0,  0,  0];
  static const _ndz = [ 0,  0,  1, -1,  0,  0];

  // Per-face vertex offsets (4 verts × 3 coords, flat) derived from Mesh.box winding
  static const _fo = [
    [0,1,1, 1,1,1, 1,1,0, 0,1,0], // +Y top
    [0,0,0, 1,0,0, 1,0,1, 0,0,1], // -Y bottom
    [0,0,1, 1,0,1, 1,1,1, 0,1,1], // +Z south
    [1,0,0, 0,0,0, 0,1,0, 1,1,0], // -Z north
    [1,0,1, 1,0,0, 1,1,0, 1,1,1], // +X east
    [0,0,0, 0,0,1, 0,1,1, 0,1,0], // -X west
  ];

  // Face normals (6 floats, nx/ny/nz per face)
  static const _fn = [
     0.0, 1.0, 0.0,   0.0,-1.0, 0.0,
     0.0, 0.0, 1.0,   0.0, 0.0,-1.0,
     1.0, 0.0, 0.0,  -1.0, 0.0, 0.0,
  ];

  static int _tileId(BlockType bt, int face) {
    switch (bt) {
      case BlockType.grass:
        if (face == 0) return kTileGrassTop;
        if (face == 1) return kTileDirt;
        return kTileGrassSide;
      case BlockType.dirt:    return kTileDirt;
      case BlockType.stone:   return kTileStone;
      case BlockType.wood:
        if (face == 0 || face == 1) return kTileWoodTop;
        return kTileWoodSide;
      case BlockType.leaves:  return kTileLeaves;
      case BlockType.sand:    return kTileSand;
      case BlockType.gravel:  return kTileGravel;
      case BlockType.water:   return kTileWater;
      case BlockType.bedrock: return kTileBedrock;
      default:                return kTileDirt;
    }
  }

  void buildMesh({Chunk? north, Chunk? south, Chunk? east, Chunk? west}) {
    // Free previous FFI buffers
    for (final b in _batches) { b.dispose(); }

    // Temp Dart-side accumulation buffers (flat floats / ints)
    var vf = <double>[];  // 12 floats per vertex
    var ii = <int>[];     // uint16 indices

    final newBatches = <_Batch>[];

    void flush() {
      if (vf.isEmpty) return;
      final vc  = vf.length ~/ 12;
      final ic  = ii.length;
      final vp  = calloc<ffi.Float>(vf.length);
      final ip  = calloc<ffi.Uint16>(ic);
      for (var i = 0; i < vf.length; i++) { vp[i] = vf[i]; }
      for (var i = 0; i < ic; i++) { ip[i] = ii[i]; }
      newBatches.add(_Batch(vp, ip, vc, ic));
      vf = [];
      ii = [];
    }

    BlockType adj(int x, int y, int z) {
      if (y < 0)        return BlockType.bedrock;
      if (y >= kChunkH) return BlockType.air;
      if (x < 0)        return west?.get(kChunkW + x, y, z)  ?? BlockType.stone;
      if (x >= kChunkW) return east?.get(x - kChunkW, y, z)  ?? BlockType.stone;
      if (z < 0)        return north?.get(x, y, kChunkD + z) ?? BlockType.stone;
      if (z >= kChunkD) return south?.get(x, y, z - kChunkD) ?? BlockType.stone;
      return get(x, y, z);
    }

    final ox = cx * kChunkW.toDouble();
    final oz = cz * kChunkD.toDouble();

    // AO: for each vertex corner of a face sample up to 3 solid neighbours.
    // sideA/sideB are the two tangent-axis steps per vertex, derived from _fo.
    // Returns a shade factor in [0.75, 1.0] (1.0 = fully lit corner).
    double ao(int x, int y, int z, int face, int v) {
      const sideA = [
        [-1,0,0, 1,0,0, 1,0,0, -1,0,0], // face 0 +Y
        [-1,0,0, 1,0,0, 1,0,0, -1,0,0], // face 1 -Y
        [-1,0,0, 1,0,0, 1,0,0, -1,0,0], // face 2 +Z
        [ 1,0,0,-1,0,0,-1,0,0,  1,0,0], // face 3 -Z (winding flipped)
        [0,0, 1, 0,0,-1, 0,0,-1, 0,0,1], // face 4 +X
        [0,0,-1, 0,0, 1, 0,0, 1, 0,0,-1], // face 5 -X
      ];
      const sideB = [
        [0,0, 1, 0,0, 1, 0,0,-1, 0,0,-1], // face 0 +Y
        [0,0,-1, 0,0,-1, 0,0, 1, 0,0, 1], // face 1 -Y
        [0,-1,0, 0,-1,0, 0,1,0,  0, 1,0], // face 2 +Z
        [0,-1,0, 0,-1,0, 0,1,0,  0, 1,0], // face 3 -Z
        [0,-1,0, 0,-1,0, 0,1,0,  0, 1,0], // face 4 +X
        [0,-1,0, 0,-1,0, 0,1,0,  0, 1,0], // face 5 -X
      ];
      final nx = _ndx[face], ny = _ndy[face], nz = _ndz[face];
      final ax = sideA[face][v * 3], ay = sideA[face][v * 3 + 1], az = sideA[face][v * 3 + 2];
      final bx = sideB[face][v * 3], by = sideB[face][v * 3 + 1], bz = sideB[face][v * 3 + 2];
      final s1 = adj(x + nx + ax, y + ny + ay, z + nz + az).isOpaque ? 1 : 0;
      final s2 = adj(x + nx + bx, y + ny + by, z + nz + bz).isOpaque ? 1 : 0;
      final s3 = adj(x + nx + ax + bx, y + ny + ay + by, z + nz + az + bz).isOpaque ? 1 : 0;
      return 1.0 - (s1 + s2 + s3) * 0.083; // max darkening 25% (3 * 0.083)
    }

    for (var y = 0; y < kChunkH; y++) {
      for (var z = 0; z < kChunkD; z++) {
        for (var x = 0; x < kChunkW; x++) {
          final bt = get(x, y, z);
          if (bt == BlockType.air) continue;

          final wx = ox + x;
          final wy = y.toDouble();
          final wz = oz + z;

          for (var face = 0; face < 6; face++) {
            final neighbor = adj(x + _ndx[face], y + _ndy[face], z + _ndz[face]);
            if (!bt.needsFaceToward(neighbor)) continue;

            // Split batch when near the uint16 vertex index limit
            if (vf.length >= 65532 * 12) { flush(); }

            final base = vf.length ~/ 12;
            final fo   = _fo[face];
            final fn0  = _fn[face * 3];
            final fn1  = _fn[face * 3 + 1];
            final fn2  = _fn[face * 3 + 2];
            final col  = bt.faceColor(face);

            for (var v = 0; v < 4; v++) {
              final shade = ao(x, y, z, face, v);
              vf.add(wx + fo[v * 3]);
              vf.add(wy + fo[v * 3 + 1]);
              vf.add(wz + fo[v * 3 + 2]);
              vf.add(fn0); vf.add(fn1); vf.add(fn2);
              vf.add(col.r * shade);
              vf.add(col.g * shade);
              vf.add(col.b * shade);
              vf.add(col.a);
              final tid  = _tileId(bt, face);
              final uv   = tileUV(tid);
              // uv = [u0, v0, u1, v1]
              // vertex winding: 0=bottom-left, 1=bottom-right, 2=top-right, 3=top-left
              final pu = v == 0 || v == 3 ? uv[0] : uv[2];
              final pv = v < 2            ? uv[3] : uv[1];
              vf.add(pu); vf.add(pv);
            }
            ii.addAll([base, base + 1, base + 2, base + 2, base + 3, base]);
          }
        }
      }
    }

    flush();
    _batches = newBatches;
    dirty    = false;
  }
}
