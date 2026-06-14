import 'dart:ffi' as ffi;
import 'package:ffi/ffi.dart';

import 'ffi/game_bindings.dart';
import 'input.dart';
import 'input_rx.dart';
import 'package:vulkan_bridge/vulkan_bridge.dart' show VulkanException;

enum CursorMode {
  normal(0),    // visible, can leave window
  hidden(1),    // hidden, can leave window
  captured(2);  // locked + raw motion (FPS mode)

  const CursorMode(this.value);
  final int value;
}

/// Manages the native GLFW window and wires input callbacks to
/// both the legacy [Input] singleton and the reactive [RxInput] system.
class GameWindow {
  final GameBindings _b;
  final VkbWindowPtr _handle;
  final ffi.DynamicLibrary _lib;

  int _width;
  int _height;

  // NativeCallable holders — kept alive so GC doesn't collect them.
  late final ffi.NativeCallable<VkbKeyCbDart>         _keyCb;
  late final ffi.NativeCallable<VkbMouseMoveCbDart>   _mouseMoveCb;
  late final ffi.NativeCallable<VkbMouseButtonCbDart> _mouseButtonCb;
  late final ffi.NativeCallable<VkbScrollCbDart>      _scrollCb;
  late final ffi.NativeCallable<VkbResizeCbDart>      _resizeCb;

  GameWindow._(this._b, this._lib, this._handle, this._width, this._height) {
    _keyCb = ffi.NativeCallable<VkbKeyCbDart>.isolateLocal((int key, int action) {
      Input.onKey(key, action);
      RxInput.dispatchKey(key, action);
    });
    _mouseMoveCb = ffi.NativeCallable<VkbMouseMoveCbDart>.isolateLocal(
        (double x, double y) {
      Input.onMouseMove(x, y);
      RxInput.dispatchMouseMove(x, y);
    });
    _mouseButtonCb = ffi.NativeCallable<VkbMouseButtonCbDart>.isolateLocal(
        (int button, int action) {
      Input.onMouseButton(button, action);
      RxInput.dispatchMouseButton(button, action);
    });
    _scrollCb = ffi.NativeCallable<VkbScrollCbDart>.isolateLocal(
        (double dx, double dy) {
      Input.onScroll(dx, dy);
      RxInput.dispatchScroll(dx, dy);
    });
    _resizeCb = ffi.NativeCallable<VkbResizeCbDart>.isolateLocal((int w, int h) {
      _width  = w;
      _height = h;
    });

    _b.windowSetKeyCb(_handle,         _keyCb.nativeFunction);
    _b.windowSetMouseMoveCb(_handle,   _mouseMoveCb.nativeFunction);
    _b.windowSetMouseButtonCb(_handle, _mouseButtonCb.nativeFunction);
    _b.windowSetScrollCb(_handle,      _scrollCb.nativeFunction);
    _b.windowSetResizeCb(_handle,      _resizeCb.nativeFunction);
  }

  factory GameWindow.create(
    GameBindings bindings,
    ffi.DynamicLibrary lib, {
    required String title,
    required int width,
    required int height,
  }) {
    final titlePtr = title.toNativeUtf8();
    final outPtr   = calloc<VkbWindowPtr>();
    try {
      VulkanException.check(
        bindings.windowCreate(titlePtr.cast(), width, height, outPtr),
        'vkb_window_create',
      );
      return GameWindow._(bindings, lib, outPtr.value, width, height);
    } finally {
      malloc.free(titlePtr);
      calloc.free(outPtr);
    }
  }

  VkbWindowPtr get handle     => _handle;
  int          get width      => _width;
  int          get height     => _height;
  bool         get shouldClose => _b.windowShouldClose(_handle) != 0;

  void pollEvents() => _b.windowPollEvents(_handle);

  void setTitle(String title) {
    final p = title.toNativeUtf8();
    try { _b.windowSetTitle(_handle, p.cast()); }
    finally { malloc.free(p); }
  }

  /// Change cursor visibility / capture mode.
  /// After calling with [CursorMode.captured], call [RxInput.skipNextDelta]
  /// to discard the position-jump delta.
  void setCursorMode(CursorMode mode) {
    final fn = _lib.lookupFunction<
      ffi.Void Function(VkbWindowPtr, ffi.Int32),
      void Function(VkbWindowPtr, int)
    >('vkb_window_set_cursor_mode');
    fn(_handle, mode.value);
    if (mode == CursorMode.captured) RxInput.skipNextDelta();
  }

  void dispose() {
    _keyCb.close();
    _mouseMoveCb.close();
    _mouseButtonCb.close();
    _scrollCb.close();
    _resizeCb.close();
    _b.windowDestroy(_handle);
  }
}
