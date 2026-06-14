/*
 * vkb_imgui.cpp
 *
 * Implements the C widget API declared in vkb_imgui.h.
 * Compiled into vkb_game.dll — shares ImGui context with vkb_renderer3d.cpp.
 */

#include "../include/vkb_imgui.h"
#include "imgui.h"
#include "ImGuizmo.h"

#include <cstring>

extern "C" {

/* --------------------------------------------------------------------------
 * I/O
 * -------------------------------------------------------------------------- */

int32_t vkb_igui_want_capture_mouse(void) {
  return ImGui::GetIO().WantCaptureMouse ? 1 : 0;
}
int32_t vkb_igui_want_capture_keyboard(void) {
  return ImGui::GetIO().WantCaptureKeyboard ? 1 : 0;
}

/* --------------------------------------------------------------------------
 * Windows
 * -------------------------------------------------------------------------- */

int32_t vkb_igui_begin(const char* name, int32_t* open, int32_t flags) {
  bool b = open ? (*open != 0) : true;
  bool vis = ImGui::Begin(name, open ? &b : nullptr, (ImGuiWindowFlags)flags);
  if (open) *open = b ? 1 : 0;
  return vis ? 1 : 0;
}
void vkb_igui_end(void)             { ImGui::End(); }

/* --------------------------------------------------------------------------
 * Layout
 * -------------------------------------------------------------------------- */

void vkb_igui_separator(void)           { ImGui::Separator(); }
void vkb_igui_separator_text(const char* l) { ImGui::SeparatorText(l); }
void vkb_igui_same_line(float ox, float sp) { ImGui::SameLine(ox, sp); }
void vkb_igui_spacing(void)             { ImGui::Spacing(); }
void vkb_igui_new_line(void)            { ImGui::NewLine(); }
void vkb_igui_dummy(float w, float h)   { ImGui::Dummy({w, h}); }

/* --------------------------------------------------------------------------
 * Text
 * -------------------------------------------------------------------------- */

void vkb_igui_text(const char* t) { ImGui::TextUnformatted(t); }

void vkb_igui_text_colored(float r, float g, float b, float a, const char* t) {
  ImGui::TextColored({r,g,b,a}, "%s", t);
}
void vkb_igui_text_disabled(const char* t) { ImGui::TextDisabled("%s", t); }

/* --------------------------------------------------------------------------
 * Interactive widgets
 * -------------------------------------------------------------------------- */

int32_t vkb_igui_button(const char* lbl, float w, float h) {
  return ImGui::Button(lbl, {w, h}) ? 1 : 0;
}
int32_t vkb_igui_small_button(const char* lbl) {
  return ImGui::SmallButton(lbl) ? 1 : 0;
}
int32_t vkb_igui_selectable(const char* lbl, int32_t sel, int32_t flags,
                              float w, float h) {
  return ImGui::Selectable(lbl, sel != 0,
    (ImGuiSelectableFlags)flags, {w, h}) ? 1 : 0;
}
int32_t vkb_igui_checkbox(const char* lbl, int32_t* v) {
  bool b = (*v != 0);
  bool changed = ImGui::Checkbox(lbl, &b);
  *v = b ? 1 : 0;
  return changed ? 1 : 0;
}
int32_t vkb_igui_drag_float3(const char* lbl, float* xyz,
                               float speed, float vmin, float vmax) {
  return ImGui::DragFloat3(lbl, xyz, speed, vmin, vmax, "%.3f") ? 1 : 0;
}
int32_t vkb_igui_color_edit4(const char* lbl, float* rgba, int32_t flags) {
  return ImGui::ColorEdit4(lbl, rgba, (ImGuiColorEditFlags)flags) ? 1 : 0;
}
int32_t vkb_igui_input_text(const char* lbl, char* buf, int32_t sz, int32_t flags) {
  return ImGui::InputText(lbl, buf, (size_t)sz,
    (ImGuiInputTextFlags)flags) ? 1 : 0;
}
int32_t vkb_igui_combo(const char* lbl, int32_t* cur,
                        const char** items, int32_t n) {
  return ImGui::Combo(lbl, cur, items, n) ? 1 : 0;
}

/* --------------------------------------------------------------------------
 * Style / layout hints
 * -------------------------------------------------------------------------- */

void vkb_igui_push_style_color(int32_t idx, float r, float g, float b, float a) {
  ImGui::PushStyleColor((ImGuiCol)idx, {r,g,b,a});
}
void vkb_igui_pop_style_color(int32_t n) { ImGui::PopStyleColor(n); }
void vkb_igui_push_item_width(float w)   { ImGui::PushItemWidth(w); }
void vkb_igui_pop_item_width(void)       { ImGui::PopItemWidth(); }

void vkb_igui_set_next_window_pos(float x, float y, int32_t cond) {
  ImGui::SetNextWindowPos({x, y}, (ImGuiCond)cond);
}
void vkb_igui_set_next_window_size(float w, float h, int32_t cond) {
  ImGui::SetNextWindowSize({w, h}, (ImGuiCond)cond);
}
void vkb_igui_set_next_window_bg_alpha(float a) {
  ImGui::SetNextWindowBgAlpha(a);
}

/* --------------------------------------------------------------------------
 * ImGuizmo
 * -------------------------------------------------------------------------- */

void vkb_guizmo_set_rect(float x, float y, float w, float h) {
  ImGuizmo::SetRect(x, y, w, h);
}

int32_t vkb_guizmo_manipulate(const float* view, const float* proj,
                                int32_t op, int32_t mode, float* matrix) {
  return ImGuizmo::Manipulate(
    view, proj,
    (ImGuizmo::OPERATION)op,
    (ImGuizmo::MODE)mode,
    matrix) ? 1 : 0;
}

int32_t vkb_guizmo_is_using(void) { return ImGuizmo::IsUsing()  ? 1 : 0; }
int32_t vkb_guizmo_is_over(void)  { return ImGuizmo::IsOver()   ? 1 : 0; }

void vkb_guizmo_decompose(const float* matrix,
                           float* translation, float* rotation, float* scale) {
  ImGuizmo::DecomposeMatrixToComponents(matrix, translation, rotation, scale);
}

void vkb_guizmo_recompose(const float* translation, const float* rotation,
                           const float* scale, float* matrix) {
  ImGuizmo::RecomposeMatrixFromComponents(translation, rotation, scale, matrix);
}

} // extern "C"
