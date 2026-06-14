/*
 * vkb_window.cpp
 *
 * GLFW-based window and input for desktop platforms.
 * On Android / iOS window creation is handled by the platform runtime.
 */

#include "../include/vkb_game.h"

#if !defined(__ANDROID__) && !defined(__APPLE_IOS__)
  #define GLFW_INCLUDE_NONE
  #define GLFW_INCLUDE_VULKAN
  #include <GLFW/glfw3.h>
  #if defined(_WIN32)
    #define GLFW_EXPOSE_NATIVE_WIN32
  #elif defined(__APPLE__)
    #define GLFW_EXPOSE_NATIVE_COCOA
  #else
    #define GLFW_EXPOSE_NATIVE_X11
    #define GLFW_EXPOSE_NATIVE_WAYLAND
  #endif
  #include <GLFW/glfw3native.h>
#endif

#include <cstdio>
#include <cstring>

struct VkbWindow_T {
#if !defined(__ANDROID__) && !defined(__APPLE_IOS__)
  GLFWwindow*      glfw_window = nullptr;
#endif
  VkbKeyCb         key_cb          = nullptr;
  VkbMouseMoveCb   mouse_move_cb   = nullptr;
  VkbMouseButtonCb mouse_button_cb = nullptr;
  VkbScrollCb      scroll_cb       = nullptr;
  VkbResizeCb      resize_cb       = nullptr;
  int32_t          width           = 0;
  int32_t          height          = 0;
};

#if !defined(__ANDROID__) && !defined(__APPLE_IOS__)

static void s_key_callback(GLFWwindow* glfw, int key, int /*scancode*/,
                            int action, int /*mods*/) {
  auto* w = (VkbWindow_T*)glfwGetWindowUserPointer(glfw);
  if (w && w->key_cb) w->key_cb((int32_t)key, (int32_t)action);
}

static void s_cursor_pos_callback(GLFWwindow* glfw, double x, double y) {
  auto* w = (VkbWindow_T*)glfwGetWindowUserPointer(glfw);
  if (w && w->mouse_move_cb) w->mouse_move_cb(x, y);
}

static void s_mouse_button_callback(GLFWwindow* glfw, int button,
                                     int action, int /*mods*/) {
  auto* w = (VkbWindow_T*)glfwGetWindowUserPointer(glfw);
  if (w && w->mouse_button_cb) w->mouse_button_cb((int32_t)button, (int32_t)action);
}

static void s_scroll_callback(GLFWwindow* glfw, double xoff, double yoff) {
  auto* w = (VkbWindow_T*)glfwGetWindowUserPointer(glfw);
  if (w && w->scroll_cb) w->scroll_cb(xoff, yoff);
}

static void s_framebuffer_resize_callback(GLFWwindow* glfw, int w, int h) {
  auto* win = (VkbWindow_T*)glfwGetWindowUserPointer(glfw);
  if (win) {
    win->width  = w;
    win->height = h;
    if (win->resize_cb) win->resize_cb(w, h);
  }
}

extern "C" {

int32_t vkb_window_create(const char* title, int32_t width, int32_t height,
                           VkbWindow* out_window) {
  if (!out_window) return VKB_ERROR_INVALID_ARG;

  if (!glfwInit()) {
    fprintf(stderr, "[VKB] glfwInit failed\n");
    return VKB_ERROR_INIT;
  }

  glfwWindowHint(GLFW_CLIENT_API, GLFW_NO_API);
  glfwWindowHint(GLFW_RESIZABLE, GLFW_TRUE);

  GLFWwindow* glfw = glfwCreateWindow(width, height,
                                       title ? title : "dart_vulkan",
                                       nullptr, nullptr);
  if (!glfw) {
    fprintf(stderr, "[VKB] glfwCreateWindow failed\n");
    glfwTerminate();
    return VKB_ERROR_INIT;
  }

  auto* win = new VkbWindow_T();
  win->glfw_window = glfw;
  win->width       = width;
  win->height      = height;

  glfwSetWindowUserPointer(glfw, win);
  glfwSetKeyCallback(glfw,             s_key_callback);
  glfwSetCursorPosCallback(glfw,       s_cursor_pos_callback);
  glfwSetMouseButtonCallback(glfw,     s_mouse_button_callback);
  glfwSetScrollCallback(glfw,          s_scroll_callback);
  glfwSetFramebufferSizeCallback(glfw, s_framebuffer_resize_callback);

  *out_window = win;
  return VKB_SUCCESS;
}

void vkb_window_destroy(VkbWindow w) {
  if (!w) return;
  if (w->glfw_window) {
    glfwDestroyWindow(w->glfw_window);
    glfwTerminate();
  }
  delete w;
}

int32_t vkb_window_should_close(VkbWindow w) {
  return (w && w->glfw_window) ? glfwWindowShouldClose(w->glfw_window) : 1;
}

void vkb_window_poll_events(VkbWindow w) {
  (void)w;
  glfwPollEvents();
}

void vkb_window_get_size(VkbWindow w, int32_t* out_w, int32_t* out_h) {
  if (!w) return;
  if (out_w) *out_w = w->width;
  if (out_h) *out_h = w->height;
}

void vkb_window_set_title(VkbWindow w, const char* title) {
  if (w && w->glfw_window) glfwSetWindowTitle(w->glfw_window, title);
}

void* vkb_window_get_glfw_handle(VkbWindow w) {
  return (w && w->glfw_window) ? (void*)w->glfw_window : nullptr;
}

void vkb_window_set_cursor_mode(VkbWindow w, int32_t mode) {
  if (!w || !w->glfw_window) return;
  int glfw_mode;
  switch (mode) {
    case VKB_CURSOR_HIDDEN:   glfw_mode = GLFW_CURSOR_HIDDEN;   break;
    case VKB_CURSOR_CAPTURED: glfw_mode = GLFW_CURSOR_DISABLED; break;
    default:                  glfw_mode = GLFW_CURSOR_NORMAL;
  }
  glfwSetInputMode(w->glfw_window, GLFW_CURSOR, glfw_mode);
  if (mode == VKB_CURSOR_CAPTURED && glfwRawMouseMotionSupported())
    glfwSetInputMode(w->glfw_window, GLFW_RAW_MOUSE_MOTION, GLFW_TRUE);
  else
    glfwSetInputMode(w->glfw_window, GLFW_RAW_MOUSE_MOTION, GLFW_FALSE);
}

void* vkb_window_get_hwnd(VkbWindow w) {
#if defined(_WIN32)
  return w && w->glfw_window ? (void*)glfwGetWin32Window(w->glfw_window) : nullptr;
#else
  (void)w; return nullptr;
#endif
}

void* vkb_window_get_hinstance(VkbWindow w) {
#if defined(_WIN32)
  (void)w;
  return (void*)GetModuleHandle(nullptr);
#else
  (void)w; return nullptr;
#endif
}

void* vkb_window_get_xcb_connection(VkbWindow w) {
#if defined(__linux__) && !defined(__ANDROID__)
  /* GLFW can give us an X11 Display; convert to XCB connection. */
  if (!w || !w->glfw_window) return nullptr;
  Display* display = glfwGetX11Display();
  if (!display) return nullptr;
  return (void*)XGetXCBConnection(display);
#else
  (void)w; return nullptr;
#endif
}

int32_t vkb_window_get_xcb_window(VkbWindow w) {
#if defined(__linux__) && !defined(__ANDROID__)
  return w && w->glfw_window ? (int32_t)glfwGetX11Window(w->glfw_window) : 0;
#else
  (void)w; return 0;
#endif
}

void* vkb_window_get_metal_layer(VkbWindow w) {
#if defined(__APPLE__)
  /* glfwGetCocoaWindow returns NSWindow*; caller extracts CAMetalLayer from it */
  return w && w->glfw_window ? (void*)glfwGetCocoaWindow(w->glfw_window) : nullptr;
#else
  (void)w; return nullptr;
#endif
}

void vkb_window_set_key_cb(VkbWindow w, VkbKeyCb cb) {
  if (w) w->key_cb = cb;
}
void vkb_window_set_mouse_move_cb(VkbWindow w, VkbMouseMoveCb cb) {
  if (w) w->mouse_move_cb = cb;
}
void vkb_window_set_mouse_button_cb(VkbWindow w, VkbMouseButtonCb cb) {
  if (w) w->mouse_button_cb = cb;
}
void vkb_window_set_scroll_cb(VkbWindow w, VkbScrollCb cb) {
  if (w) w->scroll_cb = cb;
}
void vkb_window_set_resize_cb(VkbWindow w, VkbResizeCb cb) {
  if (w) w->resize_cb = cb;
}

} // extern "C"

#else
/* ---------- Mobile stubs (Android / iOS) --------------------------------- */
extern "C" {
int32_t vkb_window_create(const char*, int32_t, int32_t, VkbWindow*) {
  /* Mobile: window is provided by the platform; call is a no-op. */
  return VKB_ERROR_INIT;
}
void    vkb_window_destroy(VkbWindow)         {}
int32_t vkb_window_should_close(VkbWindow)    { return 0; }
void    vkb_window_poll_events(VkbWindow)     {}
void    vkb_window_get_size(VkbWindow, int32_t*, int32_t*) {}
void    vkb_window_set_title(VkbWindow, const char*) {}
void*   vkb_window_get_hwnd(VkbWindow)        { return nullptr; }
void*   vkb_window_get_hinstance(VkbWindow)   { return nullptr; }
void*   vkb_window_get_xcb_connection(VkbWindow) { return nullptr; }
int32_t vkb_window_get_xcb_window(VkbWindow)  { return 0; }
void*   vkb_window_get_metal_layer(VkbWindow) { return nullptr; }
void vkb_window_set_key_cb(VkbWindow, VkbKeyCb) {}
void vkb_window_set_mouse_move_cb(VkbWindow, VkbMouseMoveCb) {}
void vkb_window_set_mouse_button_cb(VkbWindow, VkbMouseButtonCb) {}
void vkb_window_set_scroll_cb(VkbWindow, VkbScrollCb) {}
void vkb_window_set_resize_cb(VkbWindow, VkbResizeCb) {}
void* vkb_window_get_glfw_handle(VkbWindow)        { return nullptr; }
void  vkb_window_set_cursor_mode(VkbWindow, int32_t) {}
} // extern "C"

#endif
