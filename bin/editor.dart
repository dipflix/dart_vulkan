// dart_vulkan minimal game editor — ImGui + ImGuizmo edition
//
// Keyboard shortcuts:
//   Hold RMB + WASD  — fly camera
//   Shift+LMB        — add to / remove from selection
//   Tab / Shift+Tab  — cycle selected object
//   N                — add cube at camera focus point
//   Delete           — remove all selected
//   Ctrl+D           — duplicate primary selected
//   Ctrl+Z           — undo (up to 50 steps)
//   F                — focus camera on primary selected
//   Ctrl+S           — save scene.json
//   F5 / P           — toggle play mode
//   Esc              — stop play / release camera

import 'dart:async';
import 'dart:math' as math;

import 'editor_state.dart';
import 'editor_controller.dart';
import 'panels/toolbar.dart';
import 'panels/hierarchy.dart';
import 'panels/inspector.dart';
import 'panels/gizmo_panel.dart';

// ---------------------------------------------------------------------------

void main() => EditorGame().run(
      title: 'dart_vulkan Editor',
      width: 1280,
      height: 720,
    );

// ---------------------------------------------------------------------------

class EditorGame extends Game {
  late EditorState      _state;
  late EditorController _ctrl;

  // Panels
  late ToolbarPanel   _toolbar;
  late HierarchyPanel _hierarchy;
  late InspectorPanel _inspector;
  late GizmoPanel     _gizmo;

  // Mesh cache for rendering
  late Map<MeshType, Mesh> _baseMeshes;

  // Input subscriptions
  final _subs = <StreamSubscription>[];

  // =========================================================================
  @override
  Future<void> onLoad() async {
    _state = EditorState()
      ..scene      = Scene.tryLoad('scene.json') ?? Scene.defaultScene()
      ..window     = window
      ..gizmos     = EditorGizmos()
      ..baseMeshes = {
          MeshType.cube:   Mesh.box(w: 1, h: 1, d: 1),
          MeshType.sphere: Mesh.sphere(radius: 0.5, rings: 12, segments: 20),
          MeshType.plane:  Mesh.plane(w: 1, d: 1),
        };

    _baseMeshes = _state.baseMeshes;

    for (final n in _state.scene.nodes) { _state.origY[n.id] = n.position.y; }
    _state.nextId = EditorState.safeNextId(_state.scene);

    _state.camera
      ..yaw   = -20
      ..pitch = -22;
    _state.camera.activate();

    _ctrl = EditorController(_state);

    _toolbar   = ToolbarPanel(_state, _ctrl);
    _hierarchy = HierarchyPanel(_state, _ctrl);
    _inspector = InspectorPanel(_state, _ctrl);
    _gizmo     = GizmoPanel(_state, _ctrl);

    _setupInput();
  }

  // =========================================================================
  // Input wiring
  // =========================================================================

  void _setupInput() {
    _subs.add(RxInput.mouseButtons
        .where((e) => e.button == MouseButton.right)
        .listen((e) {
      if (e.action == 1) { _ctrl.enterNavigate(); }
      else               { _ctrl.exitNavigate();  }
    }));

    _subs.add(RxInput.mouseButtons
        .where((e) => e.button == MouseButton.left && e.action == 1)
        .listen((_) {
      if (_state.nav == NavState.select && !ImGui.wantCaptureMouse) {
        _trySelect();
      }
    }));

    _subs.add(RxInput.keyEvents.where((e) => e.isPress).listen(_onKey));
  }

  void _onKey(KeyEvent e) {
    if (ImGui.wantCaptureKeyboard) return;
    final k    = e.key;
    final ctrl = RxInput.currentKeys.contains(Key.leftCtrl);

    if (k == Key.escape) {
      if (_state.nav == NavState.playing)   { _ctrl.togglePlay();    }
      else if (_state.nav == NavState.navigate) { _ctrl.exitNavigate(); }
      return;
    }
    if (k == Key.tab) {
      _ctrl.cycleSelection(
          RxInput.currentKeys.contains(Key.leftShift) ? -1 : 1);
      return;
    }
    if (k == Key.n && !ctrl) { _ctrl.addNodeOfType(MeshType.cube); return; }
    if (k == Key.delete && _state.selection.isNotEmpty) {
      _ctrl.deleteSelected(); return;
    }
    if (k == Key.f && _state.selection.isNotEmpty) {
      _ctrl.focusCamera(); return;
    }
    if (k == Key.f5 || (k == Key.p && !ctrl)) { _ctrl.togglePlay(); return; }
    if (ctrl) {
      if (k == Key.s) { _ctrl.saveScene();         return; }
      if (k == Key.d && _state.selection.isNotEmpty) {
        _ctrl.duplicateSelected(); return;
      }
      if (k == Key.z) { _ctrl.undo(); return; }
      if (k == Key.b) { _ctrl.buildGame(); return; }
    }
  }

  // =========================================================================
  // Picking
  // =========================================================================

  void _trySelect() {
    final vpX = kHierarchyW;
    final vpY = kToolbarH;
    final vpW = window.width  - kHierarchyW - kInspectorW;
    final vpH = window.height - kToolbarH;

    final localX = Input.mouseX - vpX;
    final localY = Input.mouseY - vpY;
    if (localX < 0 || localX >= vpW || localY < 0 || localY >= vpH) return;

    final cam    = _state.camera.toCamera(fovDegrees: 70);
    final caster = RayCaster(
      eye: cam.position, forward: _state.camera.forward,
      right: _state.camera.right, up: _state.camera.up, fovDegrees: 70,
    );
    // Full-window coordinates to match the render projection aspect ratio.
    final rayDir = caster.rayDirection(
        Input.mouseX, Input.mouseY, window.width, window.height);

    String? bestId; double bestDist = double.infinity;
    for (final node in _state.scene.nodes) {
      if (!node.visible) continue;
      final wm = _state.scene.worldMatrix(node.id);
      final b  = node.worldBounds(wm);
      final t  = caster.intersectAABB(rayDir, b.min, b.max);
      if (t != null && t < bestDist) { bestDist = t; bestId = node.id; }
    }

    final shift = RxInput.currentKeys.contains(Key.leftShift);
    if (bestId != null) {
      if (shift) { _ctrl.toggleSelection(bestId); }
      else       { _ctrl.select(bestId); }
    } else if (!shift) {
      _ctrl.clearSelection();
    }
  }

  // =========================================================================

  @override
  void onUpdate(double dt) {
    final nav = _state.nav;
    if (nav == NavState.navigate || nav == NavState.playing) {
      _state.camera.update(dt);
    }
    if (nav == NavState.playing) {
      _state.playTime += dt;
      for (final n in _state.scene.nodes) {
        if (n.meshType == MeshType.sphere) {
          final oy = _state.origY[n.id] ?? 0.5;
          n.position = Vec3(n.position.x,
              oy + math.sin(_state.playTime * 2.0 + n.id.hashCode * 0.4) * 0.4,
              n.position.z);
        }
      }
    }
    window.setTitle(nav == NavState.playing
        ? 'dart_vulkan Editor  |  ▶ PLAY — F5/Esc to stop'
        : 'dart_vulkan Editor  |  RMB=fly  Shift+LMB=multisel  N=add  Del  Ctrl+Z  F5=play');
  }

  // =========================================================================

  @override
  void onRender(Renderer3D r, Camera _, double aspect) {
    final cam = _state.camera.toCamera(fovDegrees: 70, near: 0.05, far: 500);
    final vp  = cam.viewProjection(aspect);

    _state.gizmos.drawGrid(r, vp);

    for (final node in _state.scene.nodes) {
      if (!node.visible) continue;
      final wm   = _state.scene.worldMatrix(node.id);
      final mesh = _baseMeshes[node.meshType]!.withColor(node.color);
      // Extract rotation block for the normal matrix (uniform-scale approximation).
      final d  = wm.data;
      final nm = Mat4.fromList([
        d[0], d[1], d[2],  0,
        d[4], d[5], d[6],  0,
        d[8], d[9], d[10], 0,
        0,    0,    0,     1,
      ]);
      r.drawMesh(mesh, mvp: vp * wm, normalMat: nm);
    }

    if (_state.nav != NavState.playing) {
      for (final id in _state.selection.ids) {
        final node = _state.scene.find(id);
        if (node == null || !node.visible) continue;
        _state.gizmos.drawSelection(r, vp, node, _baseMeshes[node.meshType]!);
      }
    }
  }

  // =========================================================================

  @override
  void onImGui() {
    final W = window.width.toDouble();
    final H = window.height.toDouble();

    _toolbar.draw(W);
    _hierarchy.draw(H);
    _inspector.draw(H);

    if (_state.nav != NavState.playing && _state.selection.primaryId != null) {
      _gizmo.draw(W, H);
    }
  }

  // =========================================================================

  @override
  Future<void> run({String title = '', int width = 1280, int height = 720}) async {
    await super.run(title: title, width: width, height: height);
    for (final s in _subs) { await s.cancel(); }
    _state.camera.dispose();
    _state.nameBuf.dispose();
    RxInput.dispose();
  }
}
