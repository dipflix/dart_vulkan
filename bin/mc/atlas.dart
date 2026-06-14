import 'dart:typed_data';

// Atlas layout: 16×16 grid of 16×16 pixel tiles in a 256×256 RGBA8 image.
const int kAtlasTiles = 16;
const int kTileSize   = 16;
const int kAtlasSize  = kAtlasTiles * kTileSize; // 256 px

// Tile IDs (column in atlas row 0)
const int kTileDirt      = 0;
const int kTileGrassTop  = 1;
const int kTileGrassSide = 2;
const int kTileStone     = 3;
const int kTileWoodTop   = 4;
const int kTileWoodSide  = 5;
const int kTileLeaves    = 6;
const int kTileSand      = 7;
const int kTileGravel    = 8;
const int kTileWater     = 9;
const int kTileBedrock   = 10;

// UV range for a tile ID: returns [u0, v0, u1, v1]
List<double> tileUV(int tileId) {
  final tx = tileId % kAtlasTiles;
  final ty = tileId ~/ kAtlasTiles;
  const s  = 1.0 / kAtlasTiles;
  return [tx * s, ty * s, (tx + 1) * s, (ty + 1) * s];
}

// Simple integer hash — produces pseudo-random bytes
int _hash(int x, int y, int seed) {
  int h = x * 1664525 + y * 22695477 + seed * 1013904223 + 0x27D4EB2D;
  h ^= h >> 13;
  h = (h * 0x27D4EB2D) & 0x7FFFFFFF;
  h ^= h >> 17;
  return h & 0xFF;
}

void _setPixel(Uint8List p, int x, int y, int r, int g, int b, int a) {
  final i = (y * kAtlasSize + x) * 4;
  p[i]     = r.clamp(0, 255);
  p[i + 1] = g.clamp(0, 255);
  p[i + 2] = b.clamp(0, 255);
  p[i + 3] = a.clamp(0, 255);
}

void _tile(Uint8List p, int tileId, void Function(int lx, int ly) fill) {
  final ox = (tileId % kAtlasTiles) * kTileSize;
  final oy = (tileId ~/ kAtlasTiles) * kTileSize;
  for (var ly = 0; ly < kTileSize; ly++) {
    for (var lx = 0; lx < kTileSize; lx++) {
      _currentPixel = (ox + lx, oy + ly, p);
      fill(lx, ly);
    }
  }
}

// Current pixel context (set inside _tile loop)
(int, int, Uint8List) _currentPixel = (0, 0, Uint8List(0));

void _px(int r, int g, int b, [int a = 255]) {
  final (x, y, p) = _currentPixel;
  _setPixel(p, x, y, r, g, b, a);
}

Uint8List buildAtlas() {
  final p = Uint8List(kAtlasSize * kAtlasSize * 4);

  // ── dirt ──────────────────────────────────────────────────────────────────
  _tile(p, kTileDirt, (x, y) {
    final n = _hash(x, y, 1);
    _px(115 + (n % 28), 78 + (n % 22), 48 + (n % 16));
  });

  // ── grass top ─────────────────────────────────────────────────────────────
  _tile(p, kTileGrassTop, (x, y) {
    final n = _hash(x, y, 2);
    _px(65 + (n % 35), 120 + (n % 30), 30 + (n % 20));
  });

  // ── grass side ────────────────────────────────────────────────────────────
  _tile(p, kTileGrassSide, (x, y) {
    final n = _hash(x, y, 3);
    if (y < 3) {
      // Green band at top
      _px(65 + (n % 30), 120 + (n % 28), 30 + (n % 18));
    } else if (y == 3) {
      // Transition
      _px(90 + (n % 20), 100 + (n % 18), 40 + (n % 14));
    } else {
      // Dirt below
      _px(115 + (n % 28), 78 + (n % 22), 48 + (n % 16));
    }
  });

  // ── stone ─────────────────────────────────────────────────────────────────
  _tile(p, kTileStone, (x, y) {
    final n  = _hash(x, y, 4);
    final n2 = _hash(x + 7, y + 3, 4);
    final base = 108 + (n % 30);
    // Subtle crack lines
    final crack = ((x == 4 || x == 11) && y > 2 && y < 12) ||
                  ((y == 5 || y == 12) && x > 2 && x < 12);
    _px(crack ? base - 20 : base,
        crack ? base - 20 : base,
        crack ? base - 15 : base + (n2 % 8));
  });

  // ── wood top (annual rings) ────────────────────────────────────────────────
  _tile(p, kTileWoodTop, (x, y) {
    final dx = x - 7.5;
    final dy = y - 7.5;
    final dist = (dx * dx + dy * dy).sqrt();
    final ring = (dist * 0.8).floor() % 2;
    final n    = _hash(x, y, 5);
    if (ring == 0) {
      _px(185 + (n % 20), 140 + (n % 18), 75 + (n % 15));
    } else {
      _px(155 + (n % 20), 110 + (n % 18), 55 + (n % 15));
    }
  });

  // ── wood side (vertical bark) ─────────────────────────────────────────────
  _tile(p, kTileWoodSide, (x, y) {
    final n  = _hash(x, y, 6);
    final n2 = _hash(x, y * 3, 6);
    // Vertical grain with darker edges
    final edge = (x == 0 || x == 15);
    _px(edge ? 120 + (n % 15) : 155 + (n % 25),
        edge ? 85  + (n % 12) : 110 + (n2 % 20),
        edge ? 45  + (n % 10) : 60  + (n % 15));
  });

  // ── leaves ────────────────────────────────────────────────────────────────
  _tile(p, kTileLeaves, (x, y) {
    final n = _hash(x, y, 7);
    // Some pixels are more transparent for a leafy look
    final alpha = (n < 40) ? 0 : (n < 80 ? 140 : 220);
    _px(35 + (n % 40), 100 + (n % 35), 25 + (n % 25), alpha);
  });

  // ── sand ──────────────────────────────────────────────────────────────────
  _tile(p, kTileSand, (x, y) {
    final n = _hash(x, y, 8);
    _px(200 + (n % 22), 178 + (n % 20), 110 + (n % 18));
  });

  // ── gravel ────────────────────────────────────────────────────────────────
  _tile(p, kTileGravel, (x, y) {
    final n  = _hash(x, y, 9);
    final n2 = _hash(x + 3, y + 5, 9);
    final stone = n2 > 160;
    _px(stone ? 145 + (n % 20) : 110 + (n % 25),
        stone ? 140 + (n % 18) : 108 + (n % 22),
        stone ? 138 + (n % 15) : 106 + (n % 20));
  });

  // ── water ─────────────────────────────────────────────────────────────────
  _tile(p, kTileWater, (x, y) {
    final n    = _hash(x, y, 10);
    final wave = ((x + y * 2) % 5 < 2) ? 20 : 0;
    _px(40  + wave + (n % 15),
        120 + wave + (n % 20),
        200 + (n % 30), 185);
  });

  // ── bedrock ───────────────────────────────────────────────────────────────
  _tile(p, kTileBedrock, (x, y) {
    final n  = _hash(x, y, 11);
    final n2 = _hash(x + 2, y + 4, 11);
    final dark = n2 < 80;
    _px(dark ? 25 + (n % 12) : 45 + (n % 18),
        dark ? 25 + (n % 10) : 44 + (n % 16),
        dark ? 28 + (n % 10) : 50 + (n % 15));
  });

  return p;
}

// Extension for sqrt on num since dart:math isn't imported here
extension on double {
  double sqrt() {
    // Newton-Raphson approximation (fast, no math import needed)
    if (this <= 0) return 0;
    double x = this;
    double y = 1;
    double e = 0.001;
    while (x - y > e) { x = (x + y) / 2; y = this / x; }
    return x;
  }
}
