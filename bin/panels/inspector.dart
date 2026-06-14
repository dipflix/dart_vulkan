import '../editor_state.dart';
import '../editor_controller.dart';

class InspectorPanel {
  final EditorState      state;
  final EditorController ctrl;

  InspectorPanel(this.state, this.ctrl);

  void draw(double H) {
    ImGui.setNextWindowPos(
        state.window.width - kInspectorW, kToolbarH, cond: ImGuiCond.always);
    ImGui.setNextWindowSize(kInspectorW, H - kToolbarH, cond: ImGuiCond.always);
    ImGui.begin('Inspector',
        flags: ImGuiWinFlags.noMove | ImGuiWinFlags.noResize |
               ImGuiWinFlags.noBringToFront | ImGuiWinFlags.noNav |
               ImGuiWinFlags.noCollapse);

    final primId = state.selection.primaryId;
    final sel    = primId != null ? state.scene.find(primId) : null;

    if (sel == null) {
      ImGui.textDisabled('Nothing selected.');
      ImGui.textDisabled('Click an object or press Tab.');
      ImGui.end();
      return;
    }

    _drawIdentity(sel);
    _drawTransform(sel);
    _drawAppearance(sel);
    _drawParenting(sel);
    _drawActions();

    ImGui.end();
  }

  // ---- Identity ------------------------------------------------------------

  void _drawIdentity(SceneNode sel) {
    ImGui.separatorText('Identity');
    ImGui.pushItemWidth(kInspectorW - 16);

    state.nameBuf.sync(sel.id, sel.name);
    final nameChanged = ImGui.inputText('##name', state.nameBuf.asUtf8, NameBuffer.capacity);
    if (nameChanged) {
      final v = state.nameBuf.value;
      if (v.isNotEmpty && v != sel.name) { sel.name = v; }
    }

    ImGui.text('Mesh: ${sel.meshType.name}');
    ImGui.popItemWidth();
  }

  // ---- Transform -----------------------------------------------------------

  void _drawTransform(SceneNode sel) {
    ImGui.separatorText('Transform');
    ImGui.pushItemWidth(kInspectorW - 16);

    final pos = ImGui.dragFloat3(
        'Position', sel.position.x, sel.position.y, sel.position.z,
        speed: 0.05);
    if (pos.changed) {
      ctrl.pushUndoTransform(sel);
      sel.position = Vec3(pos.x, pos.y, pos.z);
      state.origY[sel.id] = pos.y;
    }

    final rot = ImGui.dragFloat3(
        'Rotation', sel.rotationDeg.x, sel.rotationDeg.y, sel.rotationDeg.z,
        speed: 0.5);
    if (rot.changed) {
      ctrl.pushUndoTransform(sel);
      sel.rotationDeg = Vec3(rot.x, rot.y, rot.z);
    }

    final scl = ImGui.dragFloat3(
        'Scale', sel.scale.x, sel.scale.y, sel.scale.z,
        speed: 0.02, min: 0.001);
    if (scl.changed) {
      ctrl.pushUndoTransform(sel);
      sel.scale = Vec3(scl.x, scl.y, scl.z);
    }

    ImGui.popItemWidth();
  }

  // ---- Appearance ----------------------------------------------------------

  void _drawAppearance(SceneNode sel) {
    ImGui.separatorText('Appearance');
    ImGui.pushItemWidth(kInspectorW - 16);

    final col = ImGui.colorEdit4(
        'Color', sel.color.r, sel.color.g, sel.color.b, sel.color.a);
    if (col.changed) { sel.color = Color(col.r, col.g, col.b, col.a); }

    final vis = ImGui.checkbox('Visible', sel.visible);
    if (vis != sel.visible) { sel.visible = vis; }

    ImGui.popItemWidth();
  }

  // ---- Parenting -----------------------------------------------------------

  void _drawParenting(SceneNode sel) {
    ImGui.separatorText('Parenting');

    final parentName = sel.parentId != null
        ? (state.scene.find(sel.parentId!)?.name ?? '(missing)')
        : '(none)';
    ImGui.text('Parent: $parentName');

    // When exactly 2 nodes are selected, offer to make the primary a child
    // of the other selected node.
    if (state.selection.count == 2) {
      final otherId = state.selection.ids
          .firstWhere((id) => id != sel.id, orElse: () => '');
      final other = otherId.isNotEmpty ? state.scene.find(otherId) : null;
      if (other != null) {
        if (ImGui.button('Set Parent → ${other.name}', width: kInspectorW - 16)) {
          sel.parentId = otherId;
        }
      }
    }

    if (sel.parentId != null) {
      if (ImGui.button('Clear Parent', width: kInspectorW - 16)) {
        sel.parentId = null;
      }
    }
  }

  // ---- Actions -------------------------------------------------------------

  void _drawActions() {
    ImGui.separatorText('Actions');
    if (ImGui.button('Duplicate  Ctrl+D', width: kInspectorW - 16)) {
      ctrl.duplicateSelected();
    }
    ImGui.spacing();
    ImGui.pushStyleColor(ImGuiCol.button,        0.55, 0.15, 0.15, 1.0);
    ImGui.pushStyleColor(ImGuiCol.buttonHovered, 0.75, 0.20, 0.20, 1.0);
    if (ImGui.button('Delete  Del', width: kInspectorW - 16)) {
      ctrl.deleteSelected();
    }
    ImGui.popStyleColor(count: 2);
  }
}
