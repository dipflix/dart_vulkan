import '../editor_state.dart';
import '../editor_controller.dart';

class HierarchyPanel {
  final EditorState      state;
  final EditorController ctrl;

  HierarchyPanel(this.state, this.ctrl);

  void draw(double H) {
    ImGui.setNextWindowPos(0, kToolbarH, cond: ImGuiCond.always);
    ImGui.setNextWindowSize(kHierarchyW, H - kToolbarH, cond: ImGuiCond.always);
    ImGui.begin('Hierarchy',
        flags: ImGuiWinFlags.noMove | ImGuiWinFlags.noResize |
               ImGuiWinFlags.noBringToFront | ImGuiWinFlags.noNav |
               ImGuiWinFlags.noCollapse);

    final total = state.scene.nodes.length;
    final sel   = state.selection.count;
    ImGui.textDisabled(sel == 0
        ? '$total objects'
        : '$total objects  ($sel selected)');
    ImGui.separator();

    for (final root in state.scene.rootNodes) {
      _drawNode(root, 0);
    }

    ImGui.separator();
    if (ImGui.button('+  Cube',   width: 78)) ctrl.addNodeOfType(MeshType.cube);
    ImGui.sameLine();
    if (ImGui.button('+  Sphere', width: 80)) ctrl.addNodeOfType(MeshType.sphere);
    ImGui.sameLine();
    if (ImGui.button('+  Plane',  width: 74)) ctrl.addNodeOfType(MeshType.plane);

    ImGui.end();
  }

  void _drawNode(SceneNode node, int depth) {
    final isSel  = state.selection.contains(node.id);
    final kids   = state.scene.children(node.id);
    final prefix = kids.isNotEmpty ? '▶ ' : '  ';

    if (depth > 0) {
      ImGui.dummy(depth * 14.0, 0.001);
      ImGui.sameLine();
    }

    if (isSel) {
      ImGui.pushStyleColor(ImGuiCol.header,        0.20, 0.45, 0.80, 0.80);
      ImGui.pushStyleColor(ImGuiCol.headerHovered, 0.25, 0.55, 0.90, 0.90);
    }
    final clicked = ImGui.selectable(
        '$prefix${_icon(node.meshType)} ${node.name}', isSel,
        width: kHierarchyW - 20 - depth * 14);
    if (isSel) ImGui.popStyleColor(count: 2);

    if (clicked) {
      final shift = RxInput.currentKeys.contains(Key.leftShift);
      if (shift) { ctrl.toggleSelection(node.id); }
      else       { ctrl.select(node.id); }
    }

    for (final child in kids) { _drawNode(child, depth + 1); }
  }

  static String _icon(MeshType t) => switch (t) {
    MeshType.cube   => '[C]',
    MeshType.sphere => '[S]',
    MeshType.plane  => '[P]',
  };
}
