import 'dart:ffi' as ffi;
import 'package:ffi/ffi.dart';

import 'color.dart';
import 'ffi/game_bindings.dart';
import 'game_window.dart';
import 'math/mat4.dart';
import 'math/vec2.dart';
import 'package:vulkan_bridge/vulkan_bridge.dart' show VulkanException;

/// High-level 2-D renderer backed by the Vulkan quad batcher.
///
/// Typical per-frame usage:
/// ```dart
/// renderer.beginFrame();
/// renderer.drawRect(position: Vec2(100, 100), size: Vec2(64, 64), color: Color.red);
/// renderer.endFrame();
/// ```
class Renderer2D {
  final GameBindings    _b;
  final VkbRenderer2DPtr _handle;

  // Batch accumulator — flushed on endFrame().
  final List<_Quad> _quads = [];

  Renderer2D._(this._b, this._handle);

  factory Renderer2D.create(
    GameBindings bindings,
    GameWindow   window, {
    required String vertSpvPath,
    required String fragSpvPath,
  }) {
    final vp  = vertSpvPath.toNativeUtf8();
    final fp  = fragSpvPath.toNativeUtf8();
    final out = calloc<VkbRenderer2DPtr>();
    try {
      VulkanException.check(
        bindings.renderer2dCreate(window.handle, vp.cast(), fp.cast(), out),
        'vkb_renderer2d_create',
      );
      return Renderer2D._(bindings, out.value);
    } finally {
      malloc.free(vp);
      malloc.free(fp);
      calloc.free(out);
    }
  }

  // ---- Draw calls ----------------------------------------------------------

  /// Draws a solid-colour axis-aligned rectangle.
  void drawRect({
    required Vec2  position,
    required Vec2  size,
    Color          color = Color.white,
    double         rotation = 0,
  }) {
    _quads.add(_Quad(
      x: position.x, y: position.y,
      w: size.x,     h: size.y,
      r: color.r,    g: color.g, b: color.b, a: color.a,
    ));
  }

  // ---- Frame lifecycle -----------------------------------------------------

  /// Begins a new frame.  Must be called before any draw calls.
  void beginFrame() {
    _quads.clear();
    final rc = _b.renderer2dBeginFrame(_handle);
    // VKB_ERROR_SWAPCHAIN means the swapchain is out of date — harmless to
    // skip one frame; the next resize callback will rebuild it.
    if (rc != 0 && rc != -4) VulkanException.check(rc, 'vkb_renderer2d_begin_frame');
  }

  /// Submits all queued draw calls and presents the frame.
  void endFrame(Mat4 projection) {
    if (_quads.isEmpty) {
      _b.renderer2dEndFrame(_handle);
      return;
    }

    final vertexCount = _quads.length * 4;
    final vertexPtr   = calloc<VkbVertex2D>(vertexCount);
    final projPtr     = calloc<VkbMat4>();
    try {
      // Fill projection matrix
      final d = projection.data;
      for (var i = 0; i < 16; i++) {
        projPtr.ref.m[i] = d[i];
      }

      // Triangulate quads: each quad → 4 vertices (triangle fan order: TL TR BR BL)
      for (var qi = 0; qi < _quads.length; qi++) {
        final q   = _quads[qi];
        final base = qi * 4;
        _writeVertex(vertexPtr, base + 0, q.x,        q.y,        q.r, q.g, q.b, q.a, 0, 0);
        _writeVertex(vertexPtr, base + 1, q.x + q.w,  q.y,        q.r, q.g, q.b, q.a, 1, 0);
        _writeVertex(vertexPtr, base + 2, q.x + q.w,  q.y + q.h,  q.r, q.g, q.b, q.a, 1, 1);
        _writeVertex(vertexPtr, base + 3, q.x,        q.y + q.h,  q.r, q.g, q.b, q.a, 0, 1);
      }

      VulkanException.check(
        _b.renderer2dSubmit(_handle, vertexPtr, vertexCount, projPtr),
        'vkb_renderer2d_submit_vertices',
      );
    } finally {
      calloc.free(vertexPtr);
      calloc.free(projPtr);
    }

    final rc = _b.renderer2dEndFrame(_handle);
    if (rc != 0 && rc != -4) VulkanException.check(rc, 'vkb_renderer2d_end_frame');
  }

  void onResize(int width, int height) =>
      _b.renderer2dResize(_handle, width, height);

  void dispose() => _b.renderer2dDestroy(_handle);

  // ---- Helpers -------------------------------------------------------------

  static void _writeVertex(
    ffi.Pointer<VkbVertex2D> ptr, int i,
    double x, double y,
    double r, double g, double b, double a,
    double u, double v,
  ) {
    final vert = ptr[i];
    vert.x = x; vert.y = y;
    vert.r = r; vert.g = g; vert.b = b; vert.a = a;
    vert.u = u; vert.v = v;
  }
}

class _Quad {
  final double x, y, w, h, r, g, b, a;
  const _Quad({
    required this.x, required this.y,
    required this.w, required this.h,
    required this.r, required this.g,
    required this.b, required this.a,
  });
}
