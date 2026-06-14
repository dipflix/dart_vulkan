import '../editor_state.dart';
import '../editor_controller.dart';

class ToolbarPanel {
  final EditorState      state;
  final EditorController ctrl;

  ToolbarPanel(this.state, this.ctrl);

  void draw(double W) {
    ImGui.setNextWindowPos(0, 0, cond: ImGuiCond.always);
    ImGui.setNextWindowSize(W, kToolbarH, cond: ImGuiCond.always);
    ImGui.setNextWindowBgAlpha(0.92);
    ImGui.begin('##toolbar',
        flags: ImGuiWinFlags.noDecoration | ImGuiWinFlags.noMove |
               ImGuiWinFlags.noNav | ImGuiWinFlags.noBringToFront);

    // Play / Stop
    if (state.nav == NavState.playing) {
      ImGui.pushStyleColor(0, 0.10, 0.35, 0.10, 1.0);
      if (ImGui.button('■  Stop', width: 80)) ctrl.togglePlay();
      ImGui.popStyleColor();
    } else {
      if (ImGui.button('▶  Play', width: 80)) ctrl.togglePlay();
    }

    // Gizmo op toggle
    ImGui.sameLine(offsetX: 100);
    ImGui.separatorText('Gizmo');
    ImGui.sameLine();
    _gizmoButton('T', GuizmoOp.translate);
    ImGui.sameLine();
    _gizmoButton('R', GuizmoOp.rotate);
    ImGui.sameLine();
    _gizmoButton('S', GuizmoOp.scale);

    // Snap controls
    ImGui.sameLine(offsetX: 0, spacing: 16);
    ImGui.separatorText('Snap');
    ImGui.sameLine();
    final snapOn = ImGui.checkbox('##sn', state.snapEnabled);
    if (snapOn != state.snapEnabled) state.snapEnabled = snapOn;

    if (state.snapEnabled) {
      for (var i = 0; i < kSnapPresets.length; i++) {
        ImGui.sameLine();
        final active = state.snapPreset == i;
        if (active) ImGui.pushStyleColor(0, 0.20, 0.50, 0.88, 1.0);
        if (ImGui.button(kSnapPresets[i].toString(), width: 36, height: 20)) {
          state.snapPreset = i;
        }
        if (active) ImGui.popStyleColor();
      }
    }

    // Right side
    ImGui.sameLine(offsetX: W - kInspectorW - 120);
    if (ImGui.smallButton('Save  Ctrl+S')) ctrl.saveScene();
    ImGui.sameLine();
    if (ImGui.smallButton('Build Ctrl+B')) ctrl.buildGame();

    ImGui.end();
  }

  void _gizmoButton(String label, int op) {
    final active = state.gizmoOp == op;
    if (active) ImGui.pushStyleColor(0, 0.22, 0.50, 0.90, 1.0);
    if (ImGui.button(label, width: 28, height: 20)) state.gizmoOp = op;
    if (active) ImGui.popStyleColor();
  }
}
