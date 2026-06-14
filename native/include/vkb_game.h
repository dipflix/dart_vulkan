#pragma once
/*
 * vkb_game.h
 *
 * High-level game API: GLFW-based window, input callbacks, and a Vulkan 2-D
 * quad-batcher.  Desktop only (Windows / Linux / macOS).
 * Mobile (Android / iOS) uses the Flutter plugin path instead.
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
 * Opaque types
 * -------------------------------------------------------------------------- */
typedef struct VkbWindow_T*     VkbWindow;
typedef struct VkbRenderer2D_T* VkbRenderer2D;

/* --------------------------------------------------------------------------
 * Key codes — mirrors GLFW values so Dart can compare directly
 * -------------------------------------------------------------------------- */
#define VKB_KEY_UNKNOWN    -1
#define VKB_KEY_SPACE      32
#define VKB_KEY_APOSTROPHE 39
#define VKB_KEY_COMMA      44
#define VKB_KEY_MINUS      45
#define VKB_KEY_PERIOD     46
#define VKB_KEY_SLASH      47
#define VKB_KEY_0          48
#define VKB_KEY_1          49
#define VKB_KEY_9          57
#define VKB_KEY_A          65
#define VKB_KEY_B          66
#define VKB_KEY_C          67
#define VKB_KEY_D          68
#define VKB_KEY_E          69
#define VKB_KEY_F          70
#define VKB_KEY_G          71
#define VKB_KEY_H          72
#define VKB_KEY_I          73
#define VKB_KEY_J          74
#define VKB_KEY_K          75
#define VKB_KEY_L          76
#define VKB_KEY_M          77
#define VKB_KEY_N          78
#define VKB_KEY_O          79
#define VKB_KEY_P          80
#define VKB_KEY_Q          81
#define VKB_KEY_R          82
#define VKB_KEY_S          83
#define VKB_KEY_T          84
#define VKB_KEY_U          85
#define VKB_KEY_V          86
#define VKB_KEY_W          87
#define VKB_KEY_X          88
#define VKB_KEY_Y          89
#define VKB_KEY_Z          90
#define VKB_KEY_ESCAPE     256
#define VKB_KEY_ENTER      257
#define VKB_KEY_TAB        258
#define VKB_KEY_BACKSPACE  259
#define VKB_KEY_RIGHT      262
#define VKB_KEY_LEFT       263
#define VKB_KEY_DOWN       264
#define VKB_KEY_UP         265
#define VKB_KEY_F1         290
#define VKB_KEY_F12        301
#define VKB_KEY_LEFT_SHIFT 340
#define VKB_KEY_LEFT_CTRL  341
#define VKB_KEY_LEFT_ALT   342
#define VKB_KEY_LEFT_SUPER 343

/* Action values (matching GLFW) */
#define VKB_RELEASE 0
#define VKB_PRESS   1
#define VKB_REPEAT  2

/* Mouse buttons */
#define VKB_MOUSE_BUTTON_LEFT   0
#define VKB_MOUSE_BUTTON_RIGHT  1
#define VKB_MOUSE_BUTTON_MIDDLE 2

/* --------------------------------------------------------------------------
 * Callback function pointer types.
 * Dart registers a NativeCallable pointing at a @pragma('vm:entry-point')
 * Dart function, then passes the pointer here.
 * -------------------------------------------------------------------------- */
typedef void (*VkbKeyCb)(int32_t key, int32_t action);
typedef void (*VkbMouseMoveCb)(double x, double y);
typedef void (*VkbMouseButtonCb)(int32_t button, int32_t action);
typedef void (*VkbScrollCb)(double dx, double dy);
typedef void (*VkbResizeCb)(int32_t width, int32_t height);

/* --------------------------------------------------------------------------
 * Window
 * -------------------------------------------------------------------------- */
VKB_EXPORT int32_t vkb_window_create(
    const char* title, int32_t width, int32_t height,
    VkbWindow* out_window);

VKB_EXPORT void    vkb_window_destroy(VkbWindow w);
VKB_EXPORT int32_t vkb_window_should_close(VkbWindow w);
VKB_EXPORT void    vkb_window_poll_events(VkbWindow w);
VKB_EXPORT void    vkb_window_get_size(VkbWindow w, int32_t* out_w, int32_t* out_h);
VKB_EXPORT void    vkb_window_set_title(VkbWindow w, const char* title);
/* Returns the underlying GLFWwindow* (desktop only, nullptr on mobile) */
VKB_EXPORT void*   vkb_window_get_glfw_handle(VkbWindow w);

/* Raw platform handles needed to create a VkSurface */
VKB_EXPORT void*   vkb_window_get_hwnd(VkbWindow w);        /* Windows: HWND   */
VKB_EXPORT void*   vkb_window_get_hinstance(VkbWindow w);   /* Windows: HINSTANCE */
VKB_EXPORT void*   vkb_window_get_xcb_connection(VkbWindow w); /* Linux XCB */
VKB_EXPORT int32_t vkb_window_get_xcb_window(VkbWindow w);  /* Linux XCB window id */
VKB_EXPORT void*   vkb_window_get_metal_layer(VkbWindow w); /* macOS: CAMetalLayer* */

/* Input callbacks */
/* Cursor modes */
#define VKB_CURSOR_NORMAL   0  /* visible, free */
#define VKB_CURSOR_HIDDEN   1  /* hidden, free  */
#define VKB_CURSOR_CAPTURED 2  /* locked + raw motion (FPS mode) */

VKB_EXPORT void vkb_window_set_cursor_mode(VkbWindow w, int32_t mode);

VKB_EXPORT void vkb_window_set_key_cb(VkbWindow w,          VkbKeyCb cb);
VKB_EXPORT void vkb_window_set_mouse_move_cb(VkbWindow w,   VkbMouseMoveCb cb);
VKB_EXPORT void vkb_window_set_mouse_button_cb(VkbWindow w, VkbMouseButtonCb cb);
VKB_EXPORT void vkb_window_set_scroll_cb(VkbWindow w,       VkbScrollCb cb);
VKB_EXPORT void vkb_window_set_resize_cb(VkbWindow w,       VkbResizeCb cb);

/* --------------------------------------------------------------------------
 * 2-D Renderer
 *
 * Batches up to VKB_MAX_QUADS_PER_FRAME axis-aligned colored/textured quads.
 * A single Vulkan pipeline is used; the MVP orthographic matrix is passed as
 * a push constant so no descriptor sets are needed for the base case.
 * -------------------------------------------------------------------------- */
#define VKB_MAX_QUADS_PER_FRAME 4096

/* One vertex: position, RGBA colour, texture UV */
typedef struct {
  float x, y;
  float r, g, b, a;
  float u, v;
} VkbVertex2D;

typedef struct {
  float m[16]; /* column-major 4×4 */
} VkbMat4;

/* paths_vert / paths_frag: file system paths to compiled .spv shader files */
VKB_EXPORT int32_t vkb_renderer2d_create(
    VkbWindow           window,
    const char*         vert_spv_path,
    const char*         frag_spv_path,
    VkbRenderer2D*      out_renderer);

VKB_EXPORT void vkb_renderer2d_destroy(VkbRenderer2D r);

/* Call every frame before any draw calls */
VKB_EXPORT int32_t vkb_renderer2d_begin_frame(VkbRenderer2D r);

/* Submit a batch of quads (6 indices per quad, vertices already triangulated) */
VKB_EXPORT int32_t vkb_renderer2d_submit_vertices(
    VkbRenderer2D       r,
    const VkbVertex2D*  vertices,
    uint32_t            vertex_count,   /* must be multiple of 4 (one quad = 4 verts) */
    const VkbMat4*      projection);

/* Call after all draw calls to present */
VKB_EXPORT int32_t vkb_renderer2d_end_frame(VkbRenderer2D r);

/* Must be called when the window is resized */
VKB_EXPORT int32_t vkb_renderer2d_resize(VkbRenderer2D r, int32_t width, int32_t height);

/* --------------------------------------------------------------------------
 * Result codes (shared with vulkan_bridge.h)
 * -------------------------------------------------------------------------- */
#define VKB_SUCCESS            0
#define VKB_ERROR_INIT        -1
#define VKB_ERROR_NO_DEVICE   -2
#define VKB_ERROR_SURFACE     -3
#define VKB_ERROR_SWAPCHAIN   -4
#define VKB_ERROR_INVALID_ARG -5
#define VKB_ERROR_IO          -6

#ifdef __cplusplus
}
#endif
