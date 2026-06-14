import 'package:dart_vulkan/dart_vulkan.dart';
import 'chunk.dart';
import 'block.dart';
import 'terrain_gen.dart';

const kRenderDist = 4;

// Max chunk mesh rebuilds per frame — prevents multi-frame hitching.
const _kMaxRebuildsPerFrame = 3;

class World {
  final Map<(int, int), Chunk> _chunks = {};
  final TerrainGenerator _gen;

  World({required int seed}) : _gen = TerrainGenerator(seed);

  Chunk? _chunk(int cx, int cz) => _chunks[(cx, cz)];

  Chunk _loadChunk(int cx, int cz) => _chunks.putIfAbsent((cx, cz), () {
        final c = Chunk(cx, cz);
        _gen.generateChunk(c);
        return c;
      });

  // --- Block access ----------------------------------------------------------

  BlockType getBlock(int wx, int wy, int wz) {
    if (wy < 0)        return BlockType.bedrock;
    if (wy >= kChunkH) return BlockType.air;
    final cx = wx >> 4;
    final cz = wz >> 4;
    return _chunk(cx, cz)?.get(wx & 15, wy, wz & 15) ?? BlockType.air;
  }

  void setBlock(int wx, int wy, int wz, BlockType type) {
    if (wy < 0 || wy >= kChunkH) return;
    final cx = wx >> 4;
    final cz = wz >> 4;
    final lx = wx & 15;
    final lz = wz & 15;
    final c  = _chunk(cx, cz);
    if (c == null) return;
    c.set(lx, wy, lz, type);
    if (lx == 0)           _chunk(cx - 1, cz)?.dirty = true;
    if (lx == kChunkW - 1) _chunk(cx + 1, cz)?.dirty = true;
    if (lz == 0)           _chunk(cx, cz - 1)?.dirty = true;
    if (lz == kChunkD - 1) _chunk(cx, cz + 1)?.dirty = true;
  }

  // --- Chunk streaming -------------------------------------------------------

  void updateChunks(double px, double pz) {
    final pcx = (px / kChunkW).floor();
    final pcz = (pz / kChunkD).floor();

    // Load extra ring so neighbours are ready for mesh building
    for (var dz = -(kRenderDist + 1); dz <= kRenderDist + 1; dz++) {
      for (var dx = -(kRenderDist + 1); dx <= kRenderDist + 1; dx++) {
        _loadChunk(pcx + dx, pcz + dz);
      }
    }

    // Unload far chunks
    final toRemove = <(int, int)>[];
    for (final key in _chunks.keys) {
      final (cx, cz) = key;
      if ((cx - pcx).abs() > kRenderDist + 2 ||
          (cz - pcz).abs() > kRenderDist + 2) {
        toRemove.add(key);
      }
    }
    for (final k in toRemove) {
      _chunks.remove(k)?.dispose();
    }

    // Rate-limited dirty chunk rebuilds
    var rebuilt = 0;
    for (final chunk in _chunks.values) {
      if (!chunk.dirty) continue;
      chunk.buildMesh(
        north: _chunk(chunk.cx, chunk.cz - 1),
        south: _chunk(chunk.cx, chunk.cz + 1),
        east:  _chunk(chunk.cx + 1, chunk.cz),
        west:  _chunk(chunk.cx - 1, chunk.cz),
      );
      if (++rebuilt >= _kMaxRebuildsPerFrame) break;
    }
  }

  void dispose() {
    for (final c in _chunks.values) { c.dispose(); }
    _chunks.clear();
  }

  // --- Rendering -------------------------------------------------------------

  // Gribb/Hartmann frustum planes from a column-major VP matrix.
  // Each plane [a,b,c,d]: point P is inside if a*Px + b*Py + c*Pz + d >= 0.
  static List<List<double>> _frustumPlanes(Mat4 vp) {
    final d = vp.data;
    // Row i of a column-major matrix: [d[i], d[4+i], d[8+i], d[12+i]]
    return [
      [d[3]+d[0], d[7]+d[4], d[11]+d[8],  d[15]+d[12]], // left
      [d[3]-d[0], d[7]-d[4], d[11]-d[8],  d[15]-d[12]], // right
      [d[3]+d[1], d[7]+d[5], d[11]+d[9],  d[15]+d[13]], // bottom
      [d[3]-d[1], d[7]-d[5], d[11]-d[9],  d[15]-d[13]], // top
      [d[3]+d[2], d[7]+d[6], d[11]+d[10], d[15]+d[14]], // near
      [d[3]-d[2], d[7]-d[6], d[11]-d[10], d[15]-d[14]], // far
    ];
  }

  // AABB vs frustum: returns false if the box is fully outside any plane.
  static bool _aabbVisible(List<List<double>> planes,
      double x0, double y0, double z0,
      double x1, double y1, double z1) {
    for (final p in planes) {
      final a = p[0], b = p[1], c = p[2], w = p[3];
      // Positive vertex — corner most aligned with the plane normal
      final px = a >= 0 ? x1 : x0;
      final py = b >= 0 ? y1 : y0;
      final pz = c >= 0 ? z1 : z0;
      if (a * px + b * py + c * pz + w < 0) return false;
    }
    return true;
  }

  /// Returns only chunks within [kRenderDist] that pass the camera frustum test.
  Iterable<Chunk> visibleChunks(double px, double pz, Mat4 vp) {
    final pcx = (px / kChunkW).floor();
    final pcz = (pz / kChunkD).floor();
    final planes = _frustumPlanes(vp);
    final result = <Chunk>[];
    for (var dz = -kRenderDist; dz <= kRenderDist; dz++) {
      for (var dx = -kRenderDist; dx <= kRenderDist; dx++) {
        final chunk = _chunks[(pcx + dx, pcz + dz)];
        if (chunk == null) continue;
        final cx0 = (pcx + dx) * kChunkW.toDouble();
        final cz0 = (pcz + dz) * kChunkD.toDouble();
        if (_aabbVisible(planes,
            cx0, 0.0, cz0,
            cx0 + kChunkW, kChunkH.toDouble(), cz0 + kChunkD)) {
          result.add(chunk);
        }
      }
    }
    return result;
  }
}
