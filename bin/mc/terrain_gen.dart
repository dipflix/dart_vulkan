import 'chunk.dart';
import 'block.dart';

const kWaterLevel = 10; // y-coordinate of the water surface

class TerrainGenerator {
  final int seed;
  TerrainGenerator(this.seed);

  int _hash(int x, int z) {
    var h = x * 374761393 + z * 668265263 + seed;
    h ^= h >> 13;
    h *= 1274126177;
    h ^= h >> 16;
    return h & 0x7fffffff;
  }

  int _hash3(int x, int y, int z) {
    var h = x * 374761393 + y * 1057459993 + z * 668265263 + seed;
    h ^= h >> 13;
    h *= 1274126177;
    h ^= h >> 16;
    return h & 0x7fffffff;
  }

  double _rand(int x, int z) => _hash(x, z) / 2147483647.0;

  double _smooth(double x, double z) {
    final xi = x.floor(), zi = z.floor();
    final fx = x - xi, fz = z - zi;
    final tx = fx * fx * (3 - 2 * fx);
    final tz = fz * fz * (3 - 2 * fz);
    final a = _rand(xi, zi);
    final b = _rand(xi + 1, zi);
    final c = _rand(xi, zi + 1);
    final d = _rand(xi + 1, zi + 1);
    return (a + (b - a) * tx) * (1 - tz) + (c + (d - c) * tx) * tz;
  }

  double _noise(double x, double z) {
    double v = 0, amp = 1, freq = 1, total = 0;
    for (var i = 0; i < 4; i++) {
      v += _smooth(x * freq, z * freq) * amp;
      total += amp;
      amp *= 0.5;
      freq *= 2.0;
    }
    return v / total;
  }

  // 3D value noise — used for caves
  double _smooth3(double x, double y, double z) {
    final xi = x.floor(), yi = y.floor(), zi = z.floor();
    final fx = x - xi, fy = y - yi, fz = z - zi;
    final tx = fx * fx * (3 - 2 * fx);
    final ty = fy * fy * (3 - 2 * fy);
    final tz = fz * fz * (3 - 2 * fz);
    double r(int a, int b, int c) => _hash3(a, b, c) / 2147483647.0;
    double lerp(double a, double b, double t) => a + (b - a) * t;
    return lerp(
      lerp(lerp(r(xi,yi,zi), r(xi+1,yi,zi), tx), lerp(r(xi,yi+1,zi), r(xi+1,yi+1,zi), tx), ty),
      lerp(lerp(r(xi,yi,zi+1), r(xi+1,yi,zi+1), tx), lerp(r(xi,yi+1,zi+1), r(xi+1,yi+1,zi+1), tx), ty),
      tz,
    );
  }

  double _noise3(double x, double y, double z) {
    double v = 0, amp = 1, freq = 1, total = 0;
    for (var i = 0; i < 3; i++) {
      v += _smooth3(x * freq, y * freq, z * freq) * amp;
      total += amp;
      amp *= 0.5;
      freq *= 2.0;
    }
    return v / total;
  }

  bool _isCave(int wx, int wy, int wz) {
    if (wy <= 1) return false;
    final n = _noise3(wx / 18.0, wy / 10.0, wz / 18.0);
    // Two thresholds create worm-like tunnels
    return n > 0.72 || n < 0.28;
  }

  void generateChunk(Chunk chunk) {
    final ox = chunk.cx * kChunkW;
    final oz = chunk.cz * kChunkD;

    for (var lx = 0; lx < kChunkW; lx++) {
      for (var lz = 0; lz < kChunkD; lz++) {
        final wx = ox + lx;
        final wz = oz + lz;
        final n  = _noise(wx / 80.0, wz / 80.0);
        final h  = (n * 40 + 4).round().clamp(3, kChunkH - 10);

        final nearWater = h <= kWaterLevel + 3;
        final highPeak  = h >= 40;

        chunk.set(lx, 0, lz, BlockType.bedrock);

        for (var y = 1; y < h; y++) {
          if (_isCave(wx, y, wz)) continue;
          if (y < h - 4) {
            chunk.set(lx, y, lz, BlockType.stone);
          } else {
            chunk.set(lx, y, lz,
                nearWater ? BlockType.sand : BlockType.dirt);
          }
        }

        // Surface
        if (!_isCave(wx, h, wz)) {
          if (nearWater) {
            chunk.set(lx, h, lz, BlockType.sand);
          } else if (highPeak) {
            chunk.set(lx, h, lz, BlockType.stone);
          } else {
            chunk.set(lx, h, lz, BlockType.grass);
          }
        }

        // Water fill
        for (var y = h + 1; y <= kWaterLevel; y++) {
          chunk.set(lx, y, lz, BlockType.water);
        }

        // Gravel on seafloor
        if (h < kWaterLevel - 2 && _rand(wx + 531, wz + 723) > 0.6) {
          chunk.set(lx, h, lz, BlockType.gravel);
        }

        // Trees
        if (!nearWater && !highPeak && h < kChunkH - 10 &&
            _rand(wx + 997, wz + 1031) > 0.965) {
          _tree(chunk, lx, h + 1, lz);
        }
      }
    }

    chunk.dirty = true;
  }

  void _tree(Chunk chunk, int x, int y, int z) {
    final height = 4 + (_rand(x * 7, z * 11) * 3).floor();
    for (var dy = 0; dy < height; dy++) {
      chunk.set(x, y + dy, z, BlockType.wood);
    }
    for (var dx = -2; dx <= 2; dx++) {
      for (var dz = -2; dz <= 2; dz++) {
        for (var dy = -1; dy <= 2; dy++) {
          if (dx == 0 && dz == 0 && dy < 0) continue;
          if (dy >= 1 && dx.abs() == 2 && dz.abs() == 2) continue; // trim corners
          chunk.set(x + dx, y + height + dy, z + dz, BlockType.leaves);
        }
      }
    }
  }
}
