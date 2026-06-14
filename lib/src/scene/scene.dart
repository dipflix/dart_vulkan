import 'dart:convert';
import 'dart:io';

import '../color.dart';
import '../math/mat4.dart';
import '../math/vec3.dart';
import 'scene_node.dart';

class Scene {
  String name;
  final List<SceneNode> nodes;

  Scene({this.name = 'scene', List<SceneNode>? nodes})
      : nodes = nodes ?? [];

  /// Appends [node] only if no node with the same id already exists.
  void add(SceneNode node) {
    if (find(node.id) == null) nodes.add(node);
  }

  bool remove(String id) {
    // Orphan any children of the removed node.
    for (final n in nodes) {
      if (n.parentId == id) n.parentId = null;
    }
    final i = nodes.indexWhere((n) => n.id == id);
    if (i < 0) return false;
    nodes.removeAt(i);
    return true;
  }

  SceneNode? find(String id) {
    for (final n in nodes) {
      if (n.id == id) return n;
    }
    return null;
  }

  // ---- Hierarchy ----------------------------------------------------------

  /// Recursively computes the world matrix for [id] by chaining parent
  /// transforms. Returns identity if the node does not exist. Guards against
  /// cycles so bad scene files cannot cause infinite recursion.
  Mat4 worldMatrix(String id, [Set<String>? visited]) {
    final node = find(id);
    if (node == null) return Mat4.identity();
    if (node.parentId == null) return node.localModelMatrix();
    visited ??= {};
    if (visited.contains(id)) return node.localModelMatrix(); // cycle guard
    visited.add(id);
    return worldMatrix(node.parentId!, visited) * node.localModelMatrix();
  }

  /// Direct children of [parentId].
  List<SceneNode> children(String parentId) =>
      nodes.where((n) => n.parentId == parentId).toList();

  /// Nodes with no parent.
  List<SceneNode> get rootNodes =>
      nodes.where((n) => n.parentId == null).toList();

  // ---- Serialisation -------------------------------------------------------

  String toJsonString() => const JsonEncoder.withIndent('  ').convert({
    'name':  name,
    'nodes': nodes.map((n) => n.toJson()).toList(),
  });

  static Scene fromJsonString(String json) {
    final j = jsonDecode(json) as Map<String, dynamic>;
    return Scene(
      name:  j['name'] as String? ?? 'scene',
      nodes: (j['nodes'] as List)
          .map<SceneNode>((n) => SceneNode.fromJson(n as Map<String, dynamic>))
          .toList(),
    );
  }

  void save(String path) => File(path).writeAsStringSync(toJsonString());

  static Scene? tryLoad(String path) {
    final f = File(path);
    if (!f.existsSync()) return null;
    return fromJsonString(f.readAsStringSync());
  }

  factory Scene.defaultScene() {
    var id = 0;
    SceneNode mk(String name, MeshType type, Vec3 pos, Vec3 scale, Color color) =>
        SceneNode(id: 'node_${id++}', name: name, meshType: type,
            position: pos, scale: scale, color: color);

    return Scene(name: 'default_scene', nodes: [
      mk('Floor',   MeshType.plane,  Vec3( 0, 0,  0), Vec3(12, 1, 12), Color(0.28, 0.44, 0.28)),
      mk('RedCube', MeshType.cube,   Vec3( 0, 0.5, 0), const Vec3.one(), Color(0.80, 0.28, 0.28)),
      mk('BlueSph', MeshType.sphere, Vec3( 3, 0.5, 0), const Vec3.one(), Color(0.28, 0.45, 0.85)),
      mk('BigCube', MeshType.cube,   Vec3(-3, 1.0, 0), Vec3(2, 2, 2),  Color(0.82, 0.70, 0.20)),
      mk('Tower',   MeshType.cube,   Vec3( 6, 2.5, 4), Vec3(1, 5, 1),  Color(0.50, 0.50, 0.62)),
    ]);
  }
}
