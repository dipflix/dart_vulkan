import '../color.dart';
import '../math/vec3.dart';
import '../math/mat4.dart';
import '../transform3d.dart';
import 'behaviour.dart';

enum MeshType { cube, sphere, plane }

class SceneNode {
  final String id;
  String? parentId;
  String name;
  Vec3 position;
  Vec3 rotationDeg;
  Vec3 scale;
  MeshType meshType;
  Color color;
  bool visible;
  List<Behaviour> behaviours;

  SceneNode({
    required this.id,
    required this.name,
    this.parentId,
    this.position = const Vec3(0, 0, 0),
    this.rotationDeg = const Vec3(0, 0, 0),
    this.scale = const Vec3(1, 1, 1),
    this.meshType = MeshType.cube,
    this.color = Color.white,
    this.visible = true,
    List<Behaviour>? behaviours,
  }) : behaviours = behaviours ?? [];

  /// Local model matrix (position / rotation / scale only, parent not included).
  Mat4 localModelMatrix() => Transform3D(
    position: position,
    rotationDeg: rotationDeg,
    scale: scale,
  ).modelMatrix();

  /// Alias for [localModelMatrix], kept for backward compatibility.
  Mat4 modelMatrix() => localModelMatrix();

  Mat4 normalMatrix() => Transform3D(
    position: position,
    rotationDeg: rotationDeg,
    scale: scale,
  ).normalMatrix();

  void startBehaviours() =>
      _runBehaviours((behaviour, proxy) => behaviour.onStart(proxy));

  void updateBehaviours(double dt) =>
      _runBehaviours((behaviour, proxy) => behaviour.onUpdate(dt, proxy));

  void stopBehaviours() =>
      _runBehaviours((behaviour, proxy) => behaviour.onStop(proxy));

  void _runBehaviours(
    void Function(Behaviour behaviour, NodeProxy proxy) callback,
  ) {
    if (behaviours.isEmpty) return;
    final proxy = NodeProxy(position: position, rotationDeg: rotationDeg);
    for (final behaviour in behaviours) {
      if (behaviour.enabled) callback(behaviour, proxy);
    }
    position = proxy.position;
    rotationDeg = proxy.rotationDeg;
  }

  /// World-space AABB.
  ///
  /// Pass [worldMat] = `scene.worldMatrix(id)` when the node has a parent so
  /// the full parent chain is included. Defaults to the local model matrix.
  ({Vec3 min, Vec3 max}) worldBounds([Mat4? worldMat]) {
    final m = worldMat ?? localModelMatrix();

    // Planes are given a small Y half-extent so they stay clickable edge-on.
    const lx = 0.5, lz = 0.5;
    final ly = meshType == MeshType.plane ? 0.05 : 0.5;

    double tx(double x, double y, double z) =>
        m[0] * x + m[4] * y + m[8] * z + m[12];
    double ty(double x, double y, double z) =>
        m[1] * x + m[5] * y + m[9] * z + m[13];
    double tz(double x, double y, double z) =>
        m[2] * x + m[6] * y + m[10] * z + m[14];

    var mnX = double.infinity, mnY = double.infinity, mnZ = double.infinity;
    var mxX = double.negativeInfinity,
        mxY = double.negativeInfinity,
        mxZ = double.negativeInfinity;

    for (final x in const [-lx, lx]) {
      for (final y in [-ly, ly]) {
        for (final z in const [-lz, lz]) {
          final cx = tx(x, y, z), cy = ty(x, y, z), cz = tz(x, y, z);
          if (cx < mnX) mnX = cx;
          if (cx > mxX) mxX = cx;
          if (cy < mnY) mnY = cy;
          if (cy > mxY) mxY = cy;
          if (cz < mnZ) mnZ = cz;
          if (cz > mxZ) mxZ = cz;
        }
      }
    }
    return (min: Vec3(mnX, mnY, mnZ), max: Vec3(mxX, mxY, mxZ));
  }

  SceneNode copyWith({
    String? name,
    String? parentId,
    bool clearParent = false,
    Vec3? position,
    Vec3? rotationDeg,
    Vec3? scale,
    MeshType? meshType,
    Color? color,
    bool? visible,
    List<Behaviour>? behaviours,
  }) => SceneNode(
    id: id,
    name: name ?? this.name,
    parentId: clearParent ? null : (parentId ?? this.parentId),
    position: position ?? this.position,
    rotationDeg: rotationDeg ?? this.rotationDeg,
    scale: scale ?? this.scale,
    meshType: meshType ?? this.meshType,
    color: color ?? this.color,
    visible: visible ?? this.visible,
    behaviours: behaviours ?? this.behaviours.map((b) => b.copy()).toList(),
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    if (parentId != null) 'parentId': parentId,
    'position': [position.x, position.y, position.z],
    'rotationDeg': [rotationDeg.x, rotationDeg.y, rotationDeg.z],
    'scale': [scale.x, scale.y, scale.z],
    'meshType': meshType.name,
    'color': [color.r, color.g, color.b, color.a],
    'visible': visible,
    if (behaviours.isNotEmpty)
      'behaviours': behaviours.map((b) => b.toJson()).toList(),
  };

  factory SceneNode.fromJson(Map<String, dynamic> j) {
    List<double> v(String k) =>
        (j[k] as List).map<double>((e) => (e as num).toDouble()).toList();
    return SceneNode(
      id: j['id'] as String,
      name: j['name'] as String,
      parentId: j['parentId'] as String?,
      position: Vec3(v('position')[0], v('position')[1], v('position')[2]),
      rotationDeg: Vec3(
        v('rotationDeg')[0],
        v('rotationDeg')[1],
        v('rotationDeg')[2],
      ),
      scale: Vec3(v('scale')[0], v('scale')[1], v('scale')[2]),
      meshType: MeshType.values.firstWhere((e) => e.name == j['meshType']),
      color: Color(v('color')[0], v('color')[1], v('color')[2], v('color')[3]),
      visible: j['visible'] as bool,
      behaviours:
          (j['behaviours'] as List?)
              ?.map<Behaviour?>(
                (b) => Behaviour.fromJson(b as Map<String, dynamic>),
              )
              .whereType<Behaviour>()
              .toList() ??
          [],
    );
  }
}
