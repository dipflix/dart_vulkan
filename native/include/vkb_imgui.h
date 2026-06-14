#pragma once
/*
 * vkb_imgui.h
 *
 * Minimal Dear ImGui + ImGuizmo C API exposed to Dart via FFI.
 * All functions are part of vkb_game.dll — no separate library needed.
 *
 * Widget calls must happen between vkb_renderer3d_begin_frame() and
 * vkb_renderer3d_end_frame(), which drive ImGui::NewFrame / ::Render.
 */

#include <stdint.h>

#ifdef _WIN32
  #define VKB_EXPORT __declspec(dllexport)
#else
  #define VKB_EXPORT __attribute__((visibility("default")))
#endif

#ifdef __cplusplus
extern "C" {
#endif

/* --------------------------------------------------------------------------
 * ImGui I/O queries
 * -------------------------------------------------------------------------- */
VKB_EXPORT int32_t vkb_igui_want_capture_mouse(void);
VKB_EXPORT int32_t vkb_igui_want_capture_keyboard(void);

/* --------------------------------------------------------------------------
 * Window management
 * flags: ImGuiWindowFlags (0 = default)
 * open:  pointer to bool for the close button; pass NULL to hide it
 * -------------------------------------------------------------------------- */
VKB_EXPORT int32_t vkb_igui_begin(const char* name, int32_t* open, int32_t flags);
VKB_EXPORT void    vkb_igui_end(void);

/* --------------------------------------------------------------------------
 * Layout & decorators
 * -------------------------------------------------------------------------- */
VKB_EXPORT void vkb_igui_separator(void);
VKB_EXPORT void vkb_igui_separator_text(const char* label);
VKB_EXPORT void vkb_igui_same_line(float offset_x, float spacing);
VKB_EXPORT void vkb_igui_spacing(void);
VKB_EXPORT void vkb_igui_new_line(void);
VKB_EXPORT void vkb_igui_dummy(float w, float h);

/* --------------------------------------------------------------------------
 * Text
 * -------------------------------------------------------------------------- */
VKB_EXPORT void vkb_igui_text(const char* text);
VKB_EXPORT void vkb_igui_text_colored(float r, float g, float b, float a,
                                       const char* text);
VKB_EXPORT void vkb_igui_text_disabled(const char* text);

/* --------------------------------------------------------------------------
 * Interactive widgets — return 1 if activated / value changed, else 0
 * -------------------------------------------------------------------------- */
VKB_EXPORT int32_t vkb_igui_button(const char* label, float w, float h);
VKB_EXPORT int32_t vkb_igui_small_button(const char* label);
VKB_EXPORT int32_t vkb_igui_selectable(const char* label, int32_t selected,
                                        int32_t flags, float w, float h);
VKB_EXPORT int32_t vkb_igui_checkbox(const char* label, int32_t* v);

/* Drag editors — xyz / rgba are float arrays written in-place */
VKB_EXPORT int32_t vkb_igui_drag_float3(const char* label, float* xyz,
                                          float speed, float vmin, float vmax);
VKB_EXPORT int32_t vkb_igui_color_edit4(const char* label, float* rgba,
                                          int32_t flags);
VKB_EXPORT int32_t vkb_igui_input_text(const char* label, char* buf,
                                         int32_t buf_size, int32_t flags);
VKB_EXPORT int32_t vkb_igui_combo(const char* label, int32_t* current_item,
                                    const char** items, int32_t items_count);

/* --------------------------------------------------------------------------
 * Style / layout hints
 * -------------------------------------------------------------------------- */
VKB_EXPORT void vkb_igui_push_style_color(int32_t idx,
                                           float r, float g, float b, float a);
VKB_EXPORT void vkb_igui_pop_style_color(int32_t count);
VKB_EXPORT void vkb_igui_push_item_width(float w);
VKB_EXPORT void vkb_igui_pop_item_width(void);

VKB_EXPORT void vkb_igui_set_next_window_pos(float x, float y, int32_t cond);
VKB_EXPORT void vkb_igui_set_next_window_size(float w, float h, int32_t cond);
VKB_EXPORT void vkb_igui_set_next_window_bg_alpha(float alpha);

/* --------------------------------------------------------------------------
 * ImGuizmo — 3-D transform handles drawn over the viewport
 *
 * Operations (bitmask):
 *   1  = TRANSLATE_X,  2 = TRANSLATE_Y,  4 = TRANSLATE_Z,  7 = TRANSLATE
 *   8  = ROTATE_X,    16 = ROTATE_Y,    32 = ROTATE_Z,   120 = ROTATE
 *   128= SCALE_X,    256 = SCALE_Y,    512 = SCALE_Z,    896 = SCALE
 *
 * Modes:  0 = LOCAL,  1 = WORLD
 * -------------------------------------------------------------------------- */
VKB_EXPORT void    vkb_guizmo_set_rect(float x, float y, float w, float h);
/* view[16], proj[16] — column-major;  matrix[16] — in/out model matrix */
VKB_EXPORT int32_t vkb_guizmo_manipulate(const float* view, const float* proj,
                                           int32_t operation, int32_t mode,
                                           float* matrix);
VKB_EXPORT int32_t vkb_guizmo_is_using(void);
VKB_EXPORT int32_t vkb_guizmo_is_over(void);

/* Decompose/recompose helpers (mirrors ImGuizmo utilities) */
VKB_EXPORT void vkb_guizmo_decompose(const float* matrix,
                                      float* translation, /* [3] */
                                      float* rotation,    /* [3] degrees */
                                      float* scale);      /* [3] */
VKB_EXPORT void vkb_guizmo_recompose(const float* translation,
                                      const float* rotation,
                                      const float* scale,
                                      float* matrix); /* [16] out */

#ifdef __cplusplus
}
#endif
