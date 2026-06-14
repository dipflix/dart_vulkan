import 'dart:io';
import 'editor_state.dart';

/// All editor operations that mutate scene / selection / undo state.
///
/// Panels hold a reference to this controller and call its methods on user
/// interaction. EditorGame is the single place that creates the controller.
class EditorController {
  final EditorState state;

  EditorController(this.state);

  // ---- Selection -----------------------------------------------------------

  void select(String id) {
    state.selection.select(id);
    state.nameBuf.invalidate();
    state.lastTransformUndoId = null;
  }

  void toggleSelection(String id) {
    state.selection.toggle(id);
    state.nameBuf.invalidate();
    state.lastTransformUndoId = null;
  }

  void clearSelection() {
    state.selection.clear();
    state.nameBuf.invalidate();
    state.lastTransformUndoId = null;
  }

  void cycleSelection(int dir) {
    final nodes = state.scene.nodes;
    if (nodes.isEmpty) return;
    final cur = state.selection.primaryId;
    if (cur == null) {
      select(nodes.first.id);
    } else {
      final idx  = nodes.indexWhere((n) => n.id == cur);
      final next = (idx + dir + nodes.length) % nodes.length;
      select(nodes[next].id);
    }
  }

  // ---- Scene operations ----------------------------------------------------

  void addNodeOfType(MeshType type) {
    final id  = 'node_${state.nextId++}';
    final pos = state.camera.position + state.camera.forward * 6;
    const names = {
      MeshType.cube: 'Cube', MeshType.sphere: 'Sphere', MeshType.plane: 'Plane',
    };
    final n = SceneNode(
      id: id, name: '${names[type]}_${state.nextId}',
      meshType: type, position: pos,
    );
    state.scene.add(n);
    state.origY[id] = pos.y;
    state.undo.push(UndoKind.add, n.copyWith());
    select(id);
  }

  void deleteSelected() {
    for (final id in List.of(state.selection.ids)) {
      final node = state.scene.find(id);
      if (node == null) continue;
      state.undo.push(UndoKind.delete, node.copyWith());
      state.origY.remove(id);
      state.scene.remove(id);
    }
    clearSelection();
  }

  void duplicateSelected() {
    final primId = state.selection.primaryId;
    final orig   = primId != null ? state.scene.find(primId) : null;
    if (orig == null) return;
    final id  = 'node_${state.nextId++}';
    final dup = SceneNode(
      id: id, name: '${orig.name}_copy',
      parentId:    orig.parentId,
      position:    orig.position + const Vec3(1, 0, 1),
      rotationDeg: orig.rotationDeg, scale: orig.scale,
      meshType:    orig.meshType,    color: orig.color,
    );
    state.scene.add(dup);
    state.origY[id] = dup.position.y;
    state.undo.push(UndoKind.add, dup.copyWith());
    select(id);
  }

  void undo() {
    final entry = state.undo.pop();
    if (entry == null) return;
    state.lastTransformUndoId = null;
    final snap = entry.snapshot;
    switch (entry.kind) {
      case UndoKind.add:
        state.origY.remove(snap.id);
        state.scene.remove(snap.id);
        if (state.selection.primaryId == snap.id) clearSelection();
      case UndoKind.delete:
        state.scene.add(snap);
        state.origY[snap.id] = snap.position.y;
        select(snap.id);
      case UndoKind.transform:
        final node = state.scene.find(snap.id);
        if (node != null) {
          node.position    = snap.position;
          node.rotationDeg = snap.rotationDeg;
          node.scale       = snap.scale;
          state.origY[node.id] = node.position.y;
        }
    }
  }

  /// Push one transform undo entry per drag/edit session for [node].
  /// Subsequent calls for the same node are de-duplicated until
  /// [lastTransformUndoId] is reset (selection change, undo, gizmo drag end).
  void pushUndoTransform(SceneNode node) {
    if (state.lastTransformUndoId == node.id) return;
    state.lastTransformUndoId = node.id;
    state.undo.push(UndoKind.transform, node.copyWith());
  }

  void focusCamera() {
    final id  = state.selection.primaryId;
    final pos = id != null ? state.scene.find(id)?.position : null;
    if (pos == null) return;
    state.camera.position = pos - state.camera.forward * 7;
  }

  void saveScene() {
    state.scene.save(state.sceneFile);
    stdout.writeln('[Editor] Saved → ${state.sceneFile}');
  }

  void buildGame() async {
    saveScene();
    stdout.writeln('[Editor] Building…');
    final dir = Directory('build');
    if (!dir.existsSync()) dir.createSync();
    final out = Platform.isWindows ? 'build/game.exe' : 'build/game';
    final r   = await Process.run(
        'dart', ['compile', 'exe', 'bin/editor.dart', '-o', out],
        runInShell: true);
    stdout.writeln(r.exitCode == 0
        ? '[Editor] Build OK → $out'
        : '[Editor] Build FAILED\n${r.stderr}');
  }

  // ---- Navigation ----------------------------------------------------------

  void togglePlay() {
    if (state.nav == NavState.playing) {
      state.nav = NavState.select;
      state.camera.mouseLookEnabled = false;
      state.window.setCursorMode(CursorMode.normal);
      for (final n in state.scene.nodes) {
        n.position = Vec3(n.position.x, state.origY[n.id] ?? n.position.y, n.position.z);
      }
    } else {
      state.nav = NavState.playing;
      state.playTime = 0;
      state.camera.mouseLookEnabled = true;
      state.window.setCursorMode(CursorMode.captured);
    }
  }

  void enterNavigate() {
    if (state.nav == NavState.playing) return;
    state.nav = NavState.navigate;
    state.camera.mouseLookEnabled = true;
    state.window.setCursorMode(CursorMode.captured);
  }

  void exitNavigate() {
    if (state.nav != NavState.navigate) return;
    state.nav = NavState.select;
    state.camera.mouseLookEnabled = false;
    state.window.setCursorMode(CursorMode.normal);
  }
}
