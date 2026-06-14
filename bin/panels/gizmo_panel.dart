import 'dart:math' as math;
import '../editor_state.dart';
import '../editor_controller.dart';

class GizmoPanel {
  final EditorState      state;
  final EditorController ctrl;

  GizmoPanel(this.state, this.ctrl);

  void draw(double W, double H) {
    final vpX = kHierarchyW;
    final vpY = kToolbarH;
    final vpW = W - kHierarchyW - kInspectorW;
    final vpH = H - kToolbarH;

    ImGuizmo.setRect(vpX, vpY, vpW, vpH);

    final cam    = state.camera.toCamera(fovDegrees: 70, near: 0.05, far: 500);
    // Full-window aspect ratio — must match onRender's projection matrix.
    final aspect = W / H;
    final view   = cam.viewMatrix();
    final proj   = cam.projectionMatrix(aspect);

    final primId = state.selection.primaryId!;
    final sel    = state.scene.find(primId)!;
    final worldMat = state.scene.worldMatrix(primId);

    // Push exactly one undo entry at the start of each drag session.
    if (ImGuizmo.isUsing && !state.gizmoDragActive) {
      ctrl.pushUndoTransform(sel);
      state.gizmoDragActive = true;
    }
    if (!ImGuizmo.isUsing) {
      state.gizmoDragActive = false;
      state.lastTransformUndoId = null; // allow fresh undo on next drag
    }

    final changed = ImGuizmo.manipulate(
      view: view, proj: proj,
      operation: state.gizmoOp,
      matrix: worldMat,
    );

    if (changed) {
      final newMat = ImGuizmo.lastMatrix;
      final d      = ImGuizmo.decompose(newMat);

      if (sel.parentId != null) {
        // Convert world transform back to parent-local space.
        final parentWorld = state.scene.worldMatrix(sel.parentId!);
        final localMat    = _invertTRS(parentWorld) * newMat;
        final ld          = ImGuizmo.decompose(localMat);
        sel.position    = ld.translation;
        sel.rotationDeg = ld.rotation;
        sel.scale       = ld.scale;
      } else {
        sel.position    = d.translation;
        sel.rotationDeg = d.rotation;
        sel.scale       = d.scale;
      }

      // Dart-level snap applied after gizmo writes.
      if (state.snapEnabled) {
        final s = kSnapPresets[state.snapPreset];
        if (state.gizmoOp == GuizmoOp.translate) {
          sel.position = Vec3(
            _snap(sel.position.x, s),
            _snap(sel.position.y, s),
            _snap(sel.position.z, s),
          );
        } else if (state.gizmoOp == GuizmoOp.rotate) {
          final ds = s * 10; // snap degrees (e.g. 5°)
          sel.rotationDeg = Vec3(
            _snap(sel.rotationDeg.x, ds),
            _snap(sel.rotationDeg.y, ds),
            _snap(sel.rotationDeg.z, ds),
          );
        } else if (state.gizmoOp == GuizmoOp.scale) {
          sel.scale = Vec3(
            _snap(sel.scale.x, s),
            _snap(sel.scale.y, s),
            _snap(sel.scale.z, s),
          );
        }
      }

      state.origY[sel.id] = sel.position.y;
    }
  }

  // ---- Math helpers --------------------------------------------------------

  static double _snap(double v, double step) =>
      (v / step).roundToDouble() * step;

  /// Approximate inverse of a TRS matrix (no shear assumed).
  static Mat4 _invertTRS(Mat4 m) {
    final d = m.data;
    final sx = math.sqrt(d[0]*d[0] + d[1]*d[1] + d[2]*d[2]);
    final sy = math.sqrt(d[4]*d[4] + d[5]*d[5] + d[6]*d[6]);
    final sz = math.sqrt(d[8]*d[8] + d[9]*d[9] + d[10]*d[10]);

    // Transposed (= inverse) rotation block, column-scaled by 1/scale.
    final r00 = d[0]/sx;  final r10 = d[1]/sx;  final r20 = d[2]/sx;
    final r01 = d[4]/sy;  final r11 = d[5]/sy;  final r21 = d[6]/sy;
    final r02 = d[8]/sz;  final r12 = d[9]/sz;  final r22 = d[10]/sz;

    final tx = d[12], ty = d[13], tz = d[14];
    final itx = -(r00*tx + r10*ty + r20*tz) / sx;
    final ity = -(r01*tx + r11*ty + r21*tz) / sy;
    final itz = -(r02*tx + r12*ty + r22*tz) / sz;

    return Mat4.fromList([
      r00/sx, r10/sx, r20/sx, 0,
      r01/sy, r11/sy, r21/sy, 0,
      r02/sz, r12/sz, r22/sz, 0,
      itx,    ity,    itz,    1,
    ]);
  }
}
