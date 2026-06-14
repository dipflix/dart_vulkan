import 'package:dart_vulkan/dart_vulkan.dart';

export 'package:dart_vulkan/dart_vulkan.dart';

enum NavState { select, navigate, playing }

// ---- Layout constants -------------------------------------------------------
const double kHierarchyW = 260;
const double kInspectorW = 280;
const double kToolbarH   = 34;

// ---- Snap presets (metres / degrees) ----------------------------------------
const List<double> kSnapPresets = [0.1, 0.25, 0.5, 1.0, 5.0];

// ---------------------------------------------------------------------------
// All shared mutable editor state in one place.
// ---------------------------------------------------------------------------
class EditorState {
  // ---- scene ----------------------------------------------------------------
  late Scene  scene;
  final sceneFile = 'scene.json';

  // ---- window (set by EditorGame before first panel draw) -------------------
  late GameWindow window;

  // ---- navigation -----------------------------------------------------------
  NavState nav = NavState.select;

  // ---- camera ---------------------------------------------------------------
  final camera = FpsCamera(position: Vec3(5, 6, 14));

  // ---- selection + undo + name edit -----------------------------------------
  final selection = EditorSelection();
  final undo      = UndoStack();
  final nameBuf   = NameBuffer();

  // ---- gizmo ----------------------------------------------------------------
  int  gizmoOp         = GuizmoOp.translate;
  bool snapEnabled     = false;
  int  snapPreset      = 2; // index into kSnapPresets
  bool gizmoDragActive = false;

  // Prevents pushing multiple consecutive undo entries for the same drag.
  // Reset when selection changes, undo is performed, or gizmo drag ends.
  String? lastTransformUndoId;

  // ---- meshes / gizmo widgets -----------------------------------------------
  late Map<MeshType, Mesh> baseMeshes;
  late EditorGizmos gizmos;

  // ---- play mode ------------------------------------------------------------
  double playTime = 0;
  final Map<String, double> origY = {};

  // ---- id counter -----------------------------------------------------------
  int nextId = 100;

  /// Returns a node-id counter safely above the highest existing id.
  static int safeNextId(Scene scene) {
    var max = 99;
    for (final n in scene.nodes) {
      final m = RegExp(r'node_(\d+)$').firstMatch(n.id);
      if (m != null) {
        final v = int.tryParse(m.group(1)!);
        if (v != null && v > max) max = v;
      }
    }
    return max + 1;
  }
}
