import '../color.dart';
import '../math/mat4.dart';
import '../math/vec3.dart';
import '../mesh.dart';
import '../renderer3d.dart';
import '../scene/scene_node.dart';
import '../transform3d.dart';

// alpha > 1.5 triggers the unlit/emissive branch in mesh3d.frag
const _kUnlit = 2.0; // sentinel value for alpha

const _kSelectColor = Color(1.0, 0.82, 0.0, _kUnlit); // emissive yellow

/// Pre-built editor gizmo meshes: selection outline, axis arrows, grid.
class EditorGizmos {
  /// Axis arrows (emissive colours — unaffected by Lambert lighting).
  late final Mesh axisX; // red   +X
  late final Mesh axisY; // green +Y
  late final Mesh axisZ; // blue  +Z
  /// Editor grid (20 × 20 m, 1 m cells).
  late final Mesh grid;

  EditorGizmos() {
    // Arrow: thin elongated box + small cube tip — fully emissive
    axisX = _arrow(const Color(0.95, 0.22, 0.22, _kUnlit), const Vec3(1, 0, 0));
    axisY = _arrow(const Color(0.22, 0.90, 0.22, _kUnlit), const Vec3(0, 1, 0));
    axisZ = _arrow(const Color(0.22, 0.45, 1.00, _kUnlit), const Vec3(0, 0, 1));
    grid  = _editorGrid(20, 1.0, const Color(0.24, 0.24, 0.28, 1.0));
  }

  // ---- Selection outline --------------------------------------------------

  /// Draw a smooth emissive outline around [node] using the inverted-hull
  /// technique: same mesh, winding reversed, drawn at +4 % scale.
  /// Relies on VK_CULL_MODE_BACK_BIT in the 3-D pipeline.
  void drawSelection(Renderer3D r, Mat4 vp, SceneNode node, Mesh mesh) {
    const expand = 1.042;
    final outline = mesh.invertedWinding().withColor(_kSelectColor);
    final t = Transform3D(
      position:    node.position,
      rotationDeg: node.rotationDeg,
      scale: Vec3(node.scale.x * expand,
                  node.scale.y * expand,
                  node.scale.z * expand),
    );
    r.drawMesh(outline, mvp: vp * t.modelMatrix());
  }

  // ---- Transform gizmo ----------------------------------------------------

  /// Draw X / Y / Z axis arrows at [position] with a small white origin sphere.
  void drawAxes(Renderer3D r, Mat4 vp, Vec3 position) {
    final m = Transform3D(position: position).modelMatrix();
    r.drawMesh(axisX, mvp: vp * m);
    r.drawMesh(axisY, mvp: vp * m);
    r.drawMesh(axisZ, mvp: vp * m);
    // tiny white sphere at origin
    r.drawMesh(_originDot, mvp: vp * m);
  }

  // ---- Grid ---------------------------------------------------------------

  void drawGrid(Renderer3D r, Mat4 vp) {
    r.drawMesh(grid, mvp: vp);
  }
}

// ---------------------------------------------------------------------------
// Private builders
// ---------------------------------------------------------------------------

/// Arrow: shaft + arrowhead cube, both emissive.
Mesh _arrow(Color color, Vec3 axis) {
  // shaft: 0.05 × 0.05 × 1.6, centred at axis * 0.8
  final shaft = Mesh.box(
    w: axis.x > 0.5 ? 1.6 : 0.05,
    h: axis.y > 0.5 ? 1.6 : 0.05,
    d: axis.z > 0.5 ? 1.6 : 0.05,
    color: color,
  ).translated(axis * 0.8);

  // arrowhead: 0.14 cube at tip
  final head = Mesh.box(w: 0.14, h: 0.14, d: 0.14, color: color)
      .translated(axis * 1.68);

  return Mesh.merge([shaft, head]);
}

/// Tiny white sphere to mark the gizmo origin.
final _originDot = Mesh.sphere(
    radius: 0.055, rings: 6, segments: 8,
    color: const Color(1.0, 1.0, 1.0, _kUnlit));

/// Flat grid of emissive thin lines on the XZ plane.
Mesh _editorGrid(int lines, double spacing, Color color) {
  const t    = 0.012;
  final half = lines * spacing / 2;
  final len  = lines * spacing;
  final parts = <Mesh>[];

  // draw the centre lines slightly brighter
  for (var i = 0; i <= lines; i++) {
    final pos = -half + i * spacing;
    final c   = (i == lines ~/ 2)
        ? Color(0.38, 0.38, 0.42, 1.0)
        : color;
    parts.add(Mesh.box(w: len, h: t, d: t, color: c).translated(Vec3(0,   0, pos)));
    parts.add(Mesh.box(w: t,   h: t, d: len, color: c).translated(Vec3(pos, 0, 0)));
  }
  return Mesh.merge(parts);
}
