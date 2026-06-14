import 'dart:ffi' as ffi;

// ---------------------------------------------------------------------------
// Opaque handle types
// ---------------------------------------------------------------------------
final class VkbWindowOpaque extends ffi.Opaque {}
final class VkbRenderer2DOpaque extends ffi.Opaque {}

typedef VkbWindowPtr      = ffi.Pointer<VkbWindowOpaque>;
typedef VkbRenderer2DPtr  = ffi.Pointer<VkbRenderer2DOpaque>;

// ---------------------------------------------------------------------------
// VkbVertex2D — mirrors the C struct (32 bytes)
// ---------------------------------------------------------------------------
final class VkbVertex2D extends ffi.Struct {
  @ffi.Float() external double x;
  @ffi.Float() external double y;
  @ffi.Float() external double r;
  @ffi.Float() external double g;
  @ffi.Float() external double b;
  @ffi.Float() external double a;
  @ffi.Float() external double u;
  @ffi.Float() external double v;
}

// ---------------------------------------------------------------------------
// VkbMat4 — 16 column-major floats
// ---------------------------------------------------------------------------
final class VkbMat4 extends ffi.Struct {
  @ffi.Array.multi([16])
  external ffi.Array<ffi.Float> m;
}

// ---------------------------------------------------------------------------
// Callback function types
// ---------------------------------------------------------------------------
typedef VkbKeyCbDart         = ffi.Void Function(ffi.Int32 key, ffi.Int32 action);
typedef VkbMouseMoveCbDart   = ffi.Void Function(ffi.Double x, ffi.Double y);
typedef VkbMouseButtonCbDart = ffi.Void Function(ffi.Int32 button, ffi.Int32 action);
typedef VkbScrollCbDart      = ffi.Void Function(ffi.Double dx, ffi.Double dy);
typedef VkbResizeCbDart      = ffi.Void Function(ffi.Int32 w, ffi.Int32 h);

// ---------------------------------------------------------------------------
// Window native function signatures
// ---------------------------------------------------------------------------
typedef _WindowCreateNative = ffi.Int32 Function(
  ffi.Pointer<ffi.Char> title,
  ffi.Int32 width,
  ffi.Int32 height,
  ffi.Pointer<VkbWindowPtr> out,
);
typedef WindowCreate = int Function(
  ffi.Pointer<ffi.Char> title,
  int width,
  int height,
  ffi.Pointer<VkbWindowPtr> out,
);

typedef _WindowDestroyNative     = ffi.Void Function(VkbWindowPtr w);
typedef WindowDestroy            = void Function(VkbWindowPtr w);
typedef _WindowShouldCloseNative = ffi.Int32 Function(VkbWindowPtr w);
typedef WindowShouldClose        = int Function(VkbWindowPtr w);
typedef _WindowPollEventsNative  = ffi.Void Function(VkbWindowPtr w);
typedef WindowPollEvents         = void Function(VkbWindowPtr w);

typedef _WindowGetSizeNative = ffi.Void Function(
  VkbWindowPtr w,
  ffi.Pointer<ffi.Int32> outW,
  ffi.Pointer<ffi.Int32> outH,
);
typedef WindowGetSize = void Function(
  VkbWindowPtr w,
  ffi.Pointer<ffi.Int32> outW,
  ffi.Pointer<ffi.Int32> outH,
);

typedef _WindowSetTitleNative = ffi.Void Function(
  VkbWindowPtr w,
  ffi.Pointer<ffi.Char> title,
);
typedef WindowSetTitle = void Function(
  VkbWindowPtr w,
  ffi.Pointer<ffi.Char> title,
);

typedef _WindowSetKeyCbNative = ffi.Void Function(
  VkbWindowPtr w,
  ffi.Pointer<ffi.NativeFunction<VkbKeyCbDart>> cb,
);
typedef WindowSetKeyCb = void Function(
  VkbWindowPtr w,
  ffi.Pointer<ffi.NativeFunction<VkbKeyCbDart>> cb,
);

typedef _WindowSetMouseMoveCbNative = ffi.Void Function(
  VkbWindowPtr w,
  ffi.Pointer<ffi.NativeFunction<VkbMouseMoveCbDart>> cb,
);
typedef WindowSetMouseMoveCb = void Function(
  VkbWindowPtr w,
  ffi.Pointer<ffi.NativeFunction<VkbMouseMoveCbDart>> cb,
);

typedef _WindowSetMouseButtonCbNative = ffi.Void Function(
  VkbWindowPtr w,
  ffi.Pointer<ffi.NativeFunction<VkbMouseButtonCbDart>> cb,
);
typedef WindowSetMouseButtonCb = void Function(
  VkbWindowPtr w,
  ffi.Pointer<ffi.NativeFunction<VkbMouseButtonCbDart>> cb,
);

typedef _WindowSetScrollCbNative = ffi.Void Function(
  VkbWindowPtr w,
  ffi.Pointer<ffi.NativeFunction<VkbScrollCbDart>> cb,
);
typedef WindowSetScrollCb = void Function(
  VkbWindowPtr w,
  ffi.Pointer<ffi.NativeFunction<VkbScrollCbDart>> cb,
);

typedef _WindowSetResizeCbNative = ffi.Void Function(
  VkbWindowPtr w,
  ffi.Pointer<ffi.NativeFunction<VkbResizeCbDart>> cb,
);
typedef WindowSetResizeCb = void Function(
  VkbWindowPtr w,
  ffi.Pointer<ffi.NativeFunction<VkbResizeCbDart>> cb,
);

// ---------------------------------------------------------------------------
// Renderer2D native function signatures
// ---------------------------------------------------------------------------
typedef _Renderer2DCreateNative = ffi.Int32 Function(
  VkbWindowPtr window,
  ffi.Pointer<ffi.Char> vertSpvPath,
  ffi.Pointer<ffi.Char> fragSpvPath,
  ffi.Pointer<VkbRenderer2DPtr> out,
);
typedef Renderer2DCreate = int Function(
  VkbWindowPtr window,
  ffi.Pointer<ffi.Char> vertSpvPath,
  ffi.Pointer<ffi.Char> fragSpvPath,
  ffi.Pointer<VkbRenderer2DPtr> out,
);

typedef _Renderer2DDestroyNative     = ffi.Void  Function(VkbRenderer2DPtr r);
typedef Renderer2DDestroy            = void       Function(VkbRenderer2DPtr r);
typedef _Renderer2DBeginFrameNative  = ffi.Int32  Function(VkbRenderer2DPtr r);
typedef Renderer2DBeginFrame         = int        Function(VkbRenderer2DPtr r);
typedef _Renderer2DEndFrameNative    = ffi.Int32  Function(VkbRenderer2DPtr r);
typedef Renderer2DEndFrame           = int        Function(VkbRenderer2DPtr r);

typedef _Renderer2DSubmitNative = ffi.Int32 Function(
  VkbRenderer2DPtr r,
  ffi.Pointer<VkbVertex2D> vertices,
  ffi.Uint32 vertexCount,
  ffi.Pointer<VkbMat4> projection,
);
typedef Renderer2DSubmit = int Function(
  VkbRenderer2DPtr r,
  ffi.Pointer<VkbVertex2D> vertices,
  int vertexCount,
  ffi.Pointer<VkbMat4> projection,
);

typedef _Renderer2DResizeNative = ffi.Int32 Function(
  VkbRenderer2DPtr r,
  ffi.Int32 width,
  ffi.Int32 height,
);
typedef Renderer2DResize = int Function(
  VkbRenderer2DPtr r,
  int width,
  int height,
);

// ---------------------------------------------------------------------------
// Binding container
// ---------------------------------------------------------------------------
class GameBindings {
  // Window
  late final WindowCreate         windowCreate;
  late final WindowDestroy        windowDestroy;
  late final WindowShouldClose    windowShouldClose;
  late final WindowPollEvents     windowPollEvents;
  late final WindowGetSize        windowGetSize;
  late final WindowSetTitle       windowSetTitle;
  late final WindowSetKeyCb       windowSetKeyCb;
  late final WindowSetMouseMoveCb windowSetMouseMoveCb;
  late final WindowSetMouseButtonCb windowSetMouseButtonCb;
  late final WindowSetScrollCb    windowSetScrollCb;
  late final WindowSetResizeCb    windowSetResizeCb;

  // Renderer2D
  late final Renderer2DCreate     renderer2dCreate;
  late final Renderer2DDestroy    renderer2dDestroy;
  late final Renderer2DBeginFrame renderer2dBeginFrame;
  late final Renderer2DSubmit     renderer2dSubmit;
  late final Renderer2DEndFrame   renderer2dEndFrame;
  late final Renderer2DResize     renderer2dResize;

  GameBindings(ffi.DynamicLibrary lib) {
    windowCreate    = lib.lookupFunction<_WindowCreateNative,    WindowCreate>   ('vkb_window_create');
    windowDestroy   = lib.lookupFunction<_WindowDestroyNative,   WindowDestroy>  ('vkb_window_destroy');
    windowShouldClose = lib.lookupFunction<_WindowShouldCloseNative, WindowShouldClose>('vkb_window_should_close');
    windowPollEvents = lib.lookupFunction<_WindowPollEventsNative, WindowPollEvents>('vkb_window_poll_events');
    windowGetSize   = lib.lookupFunction<_WindowGetSizeNative,   WindowGetSize>  ('vkb_window_get_size');
    windowSetTitle  = lib.lookupFunction<_WindowSetTitleNative,  WindowSetTitle> ('vkb_window_set_title');
    windowSetKeyCb  = lib.lookupFunction<_WindowSetKeyCbNative,  WindowSetKeyCb> ('vkb_window_set_key_cb');
    windowSetMouseMoveCb = lib.lookupFunction<_WindowSetMouseMoveCbNative, WindowSetMouseMoveCb>('vkb_window_set_mouse_move_cb');
    windowSetMouseButtonCb = lib.lookupFunction<_WindowSetMouseButtonCbNative, WindowSetMouseButtonCb>('vkb_window_set_mouse_button_cb');
    windowSetScrollCb = lib.lookupFunction<_WindowSetScrollCbNative, WindowSetScrollCb>('vkb_window_set_scroll_cb');
    windowSetResizeCb = lib.lookupFunction<_WindowSetResizeCbNative, WindowSetResizeCb>('vkb_window_set_resize_cb');

    renderer2dCreate      = lib.lookupFunction<_Renderer2DCreateNative,     Renderer2DCreate>    ('vkb_renderer2d_create');
    renderer2dDestroy     = lib.lookupFunction<_Renderer2DDestroyNative,    Renderer2DDestroy>   ('vkb_renderer2d_destroy');
    renderer2dBeginFrame  = lib.lookupFunction<_Renderer2DBeginFrameNative, Renderer2DBeginFrame>('vkb_renderer2d_begin_frame');
    renderer2dSubmit      = lib.lookupFunction<_Renderer2DSubmitNative,     Renderer2DSubmit>    ('vkb_renderer2d_submit_vertices');
    renderer2dEndFrame    = lib.lookupFunction<_Renderer2DEndFrameNative,   Renderer2DEndFrame>  ('vkb_renderer2d_end_frame');
    renderer2dResize      = lib.lookupFunction<_Renderer2DResizeNative,     Renderer2DResize>    ('vkb_renderer2d_resize');
  }
}
