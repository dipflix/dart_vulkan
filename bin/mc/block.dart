import 'package:dart_vulkan/dart_vulkan.dart';

enum BlockType {
  air,
  grass,
  dirt,
  stone,
  wood,
  leaves,
  sand,
  gravel,
  water,
  bedrock,
}

extension BlockTypeX on BlockType {
  bool get isSolid    => this != BlockType.air && this != BlockType.water;
  bool get isOpaque   => isSolid && this != BlockType.leaves;
  bool get transparent => !isSolid || this == BlockType.leaves;

  // Whether a face of [this] block should be drawn toward [neighbor].
  // Properly handles water-water (skip) and leaves-leaves (skip) internal faces.
  bool needsFaceToward(BlockType neighbor) {
    if (!neighbor.transparent) return false;         // solid wall hides face
    if (!isOpaque && this == neighbor) return false; // same non-opaque type: internal face
    return true;
  }

  // Per-face brightness: 0=+Y top, 1=-Y bottom, 2=+Z, 3=-Z, 4=+X, 5=-X
  static const _bright = [1.0, 0.55, 0.80, 0.80, 0.70, 0.70];

  Color faceColor(int face) {
    final b = _bright[face];
    final Color c = switch (this) {
      BlockType.grass   => face == 0
          ? const Color(0.34, 0.68, 0.18)
          : const Color(0.44, 0.32, 0.18),
      BlockType.dirt    => const Color(0.44, 0.32, 0.18),
      BlockType.stone   => const Color(0.54, 0.54, 0.54),
      BlockType.wood    => const Color(0.52, 0.35, 0.16),
      BlockType.leaves  => const Color(0.18, 0.55, 0.12, 0.85),
      BlockType.sand    => const Color(0.87, 0.82, 0.52),
      BlockType.gravel  => const Color(0.55, 0.52, 0.50),
      BlockType.water   => const Color(0.22, 0.45, 0.88, 0.72),
      BlockType.bedrock => const Color(0.16, 0.16, 0.18),
      _                 => Color.white,
    };
    return Color(c.r * b, c.g * b, c.b * b, c.a);
  }
}

// Selectable block types for the hotbar (ordered by slot)
const kHotbar = [
  BlockType.grass,
  BlockType.dirt,
  BlockType.stone,
  BlockType.wood,
  BlockType.leaves,
  BlockType.sand,
  BlockType.gravel,
];
