import 'dart:math' as math;
import 'color.dart';
import 'math/vec2.dart';
import 'math/vec3.dart';

/// A single 3-D vertex: position, normal, colour, UV.
class Vertex3D {
  final Vec3  position;
  final Vec3  normal;
  final Color color;
  final Vec2  uv;

  const Vertex3D({
    required this.position,
    this.normal  = const Vec3(0, 1, 0),
    this.color   = Color.white,
    this.uv      = const Vec2(0, 0),
  });
}

/// Triangle-list mesh.
class Mesh {
  final List<Vertex3D> vertices;
  final List<int>      indices;   // uint16 values

  const Mesh({required this.vertices, required this.indices});

  // ---- Transformations & combinators -----------------------------------

  /// Returns a copy with every vertex translated by [offset].
  Mesh translated(Vec3 offset) => Mesh(
    vertices: vertices.map((v) => Vertex3D(
      position: v.position + offset,
      normal:   v.normal,
      color:    v.color,
      uv:       v.uv,
    )).toList(),
    indices: List.of(indices),
  );

  /// Returns a copy with every vertex colour replaced by [c].
  Mesh withColor(Color c) => Mesh(
    vertices: vertices.map((v) => Vertex3D(
      position: v.position,
      normal:   v.normal,
      color:    c,
      uv:       v.uv,
    )).toList(),
    indices: List.of(indices),
  );

  /// Returns a copy with every triangle's winding order reversed.
  /// Used for the inverted-hull outline: draw at slightly larger scale
  /// with back-face culling → only the silhouette shell is rendered.
  Mesh invertedWinding() {
    final idx = List<int>.from(indices);
    for (var i = 0; i < idx.length; i += 3) {
      final tmp = idx[i + 1];
      idx[i + 1] = idx[i + 2];
      idx[i + 2] = tmp;
    }
    return Mesh(vertices: vertices, indices: idx);
  }

  /// Merges a list of meshes into a single draw call.
  static Mesh merge(List<Mesh> parts) {
    final verts = <Vertex3D>[];
    final idx   = <int>[];
    for (final m in parts) {
      final base = verts.length;
      verts.addAll(m.vertices);
      idx.addAll(m.indices.map((i) => i + base));
    }
    return Mesh(vertices: verts, indices: idx);
  }

  // ---- Built-in primitives -----------------------------------------------

  /// Axis-aligned box with independent width / height / depth.
  static Mesh box({
    double w    = 1.0,
    double h    = 1.0,
    double d    = 1.0,
    Color  color = Color.white,
  }) {
    final hw = w / 2, hh = h / 2, hd = d / 2;

    Vec3 p(double x, double y, double z) => Vec3(x * hw, y * hh, z * hd);

    final faces = [
      // normal,   tangent dirs for u/v,  face colour multiplier
      (Vec3(0,0,1),  [p(-1,-1,1),p(1,-1,1),p(1,1,1),p(-1,1,1)]),   // +Z
      (Vec3(0,0,-1), [p(1,-1,-1),p(-1,-1,-1),p(-1,1,-1),p(1,1,-1)]),// -Z
      (Vec3(1,0,0),  [p(1,-1,1),p(1,-1,-1),p(1,1,-1),p(1,1,1)]),    // +X
      (Vec3(-1,0,0), [p(-1,-1,-1),p(-1,-1,1),p(-1,1,1),p(-1,1,-1)]),// -X
      (Vec3(0,1,0),  [p(-1,1,1),p(1,1,1),p(1,1,-1),p(-1,1,-1)]),    // +Y
      (Vec3(0,-1,0), [p(-1,-1,-1),p(1,-1,-1),p(1,-1,1),p(-1,-1,1)]),// -Y
    ];

    final uvs = [Vec2(0,1), Vec2(1,1), Vec2(1,0), Vec2(0,0)];
    final verts = <Vertex3D>[];
    final idx   = <int>[];

    for (var f = 0; f < faces.length; f++) {
      final (normal, corners) = faces[f];
      for (var i = 0; i < 4; i++) {
        verts.add(Vertex3D(position: corners[i], normal: normal,
                           color: color, uv: uvs[i]));
      }
      final base = f * 4;
      idx.addAll([base, base+1, base+2, base+2, base+3, base]);
    }
    return Mesh(vertices: verts, indices: idx);
  }

  /// Checkerboard floor on the XZ plane, centred at origin.
  /// Creates alternating [colorA] / [colorB] tiles — great visual reference
  /// for seeing movement.
  static Mesh checkerboard({
    int   tilesX    = 20,
    int   tilesZ    = 20,
    double tileSize = 2.0,
    Color colorA    = const Color(0.18, 0.18, 0.20),
    Color colorB    = const Color(0.28, 0.28, 0.30),
  }) {
    final hw = tilesX * tileSize / 2;
    final hd = tilesZ * tileSize / 2;
    final verts = <Vertex3D>[];
    final idx   = <int>[];

    for (var z = 0; z < tilesZ; z++) {
      for (var x = 0; x < tilesX; x++) {
        final color = ((x + z) % 2 == 0) ? colorA : colorB;
        final x0 = x * tileSize - hw;
        final z0 = z * tileSize - hd;
        final x1 = x0 + tileSize;
        final z1 = z0 + tileSize;
        final base = verts.length;
        const n = Vec3(0, 1, 0);
        verts.add(Vertex3D(position: Vec3(x0,0,z0), normal: n, color: color, uv: Vec2(0,0)));
        verts.add(Vertex3D(position: Vec3(x1,0,z0), normal: n, color: color, uv: Vec2(1,0)));
        verts.add(Vertex3D(position: Vec3(x1,0,z1), normal: n, color: color, uv: Vec2(1,1)));
        verts.add(Vertex3D(position: Vec3(x0,0,z1), normal: n, color: color, uv: Vec2(0,1)));
        idx.addAll([base, base+1, base+2, base+2, base+3, base]);
      }
    }
    return Mesh(vertices: verts, indices: idx);
  }

  /// Unit cube centred at origin, each face a different colour.
  static Mesh cube({double size = 1.0}) {
    final h = size / 2;
    const r = Color.red;
    const g = Color.green;
    const b = Color.blue;
    const y = Color.yellow;
    const c = Color.cyan;
    const m = Color.magenta;

    final verts = <Vertex3D>[
      // +Z face (front)
      Vertex3D(position: Vec3(-h,-h, h), normal: Vec3(0,0,1), color: r, uv: Vec2(0,1)),
      Vertex3D(position: Vec3( h,-h, h), normal: Vec3(0,0,1), color: r, uv: Vec2(1,1)),
      Vertex3D(position: Vec3( h, h, h), normal: Vec3(0,0,1), color: r, uv: Vec2(1,0)),
      Vertex3D(position: Vec3(-h, h, h), normal: Vec3(0,0,1), color: r, uv: Vec2(0,0)),
      // -Z face (back)
      Vertex3D(position: Vec3( h,-h,-h), normal: Vec3(0,0,-1), color: g, uv: Vec2(0,1)),
      Vertex3D(position: Vec3(-h,-h,-h), normal: Vec3(0,0,-1), color: g, uv: Vec2(1,1)),
      Vertex3D(position: Vec3(-h, h,-h), normal: Vec3(0,0,-1), color: g, uv: Vec2(1,0)),
      Vertex3D(position: Vec3( h, h,-h), normal: Vec3(0,0,-1), color: g, uv: Vec2(0,0)),
      // +X face (right)
      Vertex3D(position: Vec3( h,-h, h), normal: Vec3(1,0,0), color: b, uv: Vec2(0,1)),
      Vertex3D(position: Vec3( h,-h,-h), normal: Vec3(1,0,0), color: b, uv: Vec2(1,1)),
      Vertex3D(position: Vec3( h, h,-h), normal: Vec3(1,0,0), color: b, uv: Vec2(1,0)),
      Vertex3D(position: Vec3( h, h, h), normal: Vec3(1,0,0), color: b, uv: Vec2(0,0)),
      // -X face (left)
      Vertex3D(position: Vec3(-h,-h,-h), normal: Vec3(-1,0,0), color: y, uv: Vec2(0,1)),
      Vertex3D(position: Vec3(-h,-h, h), normal: Vec3(-1,0,0), color: y, uv: Vec2(1,1)),
      Vertex3D(position: Vec3(-h, h, h), normal: Vec3(-1,0,0), color: y, uv: Vec2(1,0)),
      Vertex3D(position: Vec3(-h, h,-h), normal: Vec3(-1,0,0), color: y, uv: Vec2(0,0)),
      // +Y face (top)
      Vertex3D(position: Vec3(-h, h, h), normal: Vec3(0,1,0), color: c, uv: Vec2(0,1)),
      Vertex3D(position: Vec3( h, h, h), normal: Vec3(0,1,0), color: c, uv: Vec2(1,1)),
      Vertex3D(position: Vec3( h, h,-h), normal: Vec3(0,1,0), color: c, uv: Vec2(1,0)),
      Vertex3D(position: Vec3(-h, h,-h), normal: Vec3(0,1,0), color: c, uv: Vec2(0,0)),
      // -Y face (bottom)
      Vertex3D(position: Vec3(-h,-h,-h), normal: Vec3(0,-1,0), color: m, uv: Vec2(0,1)),
      Vertex3D(position: Vec3( h,-h,-h), normal: Vec3(0,-1,0), color: m, uv: Vec2(1,1)),
      Vertex3D(position: Vec3( h,-h, h), normal: Vec3(0,-1,0), color: m, uv: Vec2(1,0)),
      Vertex3D(position: Vec3(-h,-h, h), normal: Vec3(0,-1,0), color: m, uv: Vec2(0,0)),
    ];

    // Two triangles per face × 6 faces
    final idx = <int>[];
    for (var face = 0; face < 6; face++) {
      final base = face * 4;
      idx.addAll([base, base+1, base+2, base+2, base+3, base]);
    }

    return Mesh(vertices: verts, indices: idx);
  }

  /// Flat grid on the XZ plane (useful as a floor).
  static Mesh grid({
    int   divisions = 10,
    double size     = 10.0,
    Color  color    = Color.white,
  }) {
    final step = size / divisions;
    final half = size / 2;
    final verts = <Vertex3D>[];
    final idx   = <int>[];

    for (var z = 0; z <= divisions; z++) {
      for (var x = 0; x <= divisions; x++) {
        verts.add(Vertex3D(
          position: Vec3(x * step - half, 0, z * step - half),
          normal:   const Vec3(0, 1, 0),
          color:    color,
          uv:       Vec2(x / divisions, z / divisions),
        ));
      }
    }

    for (var z = 0; z < divisions; z++) {
      for (var x = 0; x < divisions; x++) {
        final tl = z * (divisions + 1) + x;
        final tr = tl + 1;
        final bl = tl + (divisions + 1);
        final br = bl + 1;
        idx.addAll([tl, bl, tr, tr, bl, br]);
      }
    }

    return Mesh(vertices: verts, indices: idx);
  }

  /// Flat quad on the XZ plane, centred at origin.
  static Mesh plane({
    double w     = 1.0,
    double d     = 1.0,
    Color  color = Color.white,
  }) {
    final hw = w / 2, hd = d / 2;
    const n = Vec3(0, 1, 0);
    return Mesh(
      vertices: [
        Vertex3D(position: Vec3(-hw, 0, -hd), normal: n, color: color, uv: const Vec2(0, 0)),
        Vertex3D(position: Vec3( hw, 0, -hd), normal: n, color: color, uv: const Vec2(1, 0)),
        Vertex3D(position: Vec3( hw, 0,  hd), normal: n, color: color, uv: const Vec2(1, 1)),
        Vertex3D(position: Vec3(-hw, 0,  hd), normal: n, color: color, uv: const Vec2(0, 1)),
      ],
      indices: [0, 1, 2, 2, 3, 0],
    );
  }

  /// UV sphere.
  static Mesh sphere({
    double radius   = 0.5,
    int    rings    = 16,
    int    segments = 32,
    Color  color    = Color.white,
  }) {
    final verts = <Vertex3D>[];
    final idx   = <int>[];

    for (var r = 0; r <= rings; r++) {
      final phi = math.pi * r / rings;
      for (var s = 0; s <= segments; s++) {
        final theta = 2 * math.pi * s / segments;
        final x = math.sin(phi) * math.cos(theta);
        final y = math.cos(phi);
        final z = math.sin(phi) * math.sin(theta);
        verts.add(Vertex3D(
          position: Vec3(x * radius, y * radius, z * radius),
          normal:   Vec3(x, y, z),
          color:    color,
          uv:       Vec2(s / segments, r / rings),
        ));
      }
    }

    for (var r = 0; r < rings; r++) {
      for (var s = 0; s < segments; s++) {
        final row  = r * (segments + 1) + s;
        final next = row + (segments + 1);
        idx.addAll([row, next, row + 1, row + 1, next, next + 1]);
      }
    }

    return Mesh(vertices: verts, indices: idx);
  }
}
