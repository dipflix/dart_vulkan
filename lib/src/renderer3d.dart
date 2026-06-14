import 'dart:ffi' as ffi;
import 'dart:typed_data' as dart_typed;
import 'package:ffi/ffi.dart';

import 'ffi/renderer3d_bindings.dart';
import 'math/mat4.dart';
import 'mesh.dart';
import 'package:vulkan_bridge/vulkan_bridge.dart'
    show VulkanException, VulkanDeviceType;

/// Information about a GPU available on the current system.
class GpuInfo {
  /// Zero-based index matching the order returned by [Renderer3D.enumerateGpus].
  final int index;

  /// Human-readable device name (e.g. "NVIDIA GeForce RTX 4070").
  final String name;

  /// Device type (discrete, integrated, virtual, cpu, other).
  final VulkanDeviceType deviceType;

  /// PCI vendor ID.
  final int vendorId;

  const GpuInfo({
    required this.index,
    required this.name,
    required this.deviceType,
    required this.vendorId,
  });

  @override
  String toString() =>
      'GpuInfo(index: $index, name: $name, type: $deviceType, vendor: 0x${vendorId.toRadixString(16)})';
}

/// Persistent CPU-side array of model matrices used by instanced draws.
class InstanceBuffer {
  final int capacity;
  final ffi.Pointer<VkbInstance3D> _data;
  bool _disposed = false;

  InstanceBuffer(this.capacity)
    : assert(capacity > 0),
      _data = calloc<VkbInstance3D>(capacity);

  void setMatrix(int index, Mat4 matrix) {
    RangeError.checkValidIndex(index, this, 'index', capacity);
    final source = matrix.data;
    final target = (_data + index).ref.model;
    for (var i = 0; i < 16; i++) {
      target[i] = source[i];
    }
  }

  /// Fast path for static instances that only need translation.
  void setTranslation(int index, double x, double y, double z) {
    RangeError.checkValidIndex(index, this, 'index', capacity);
    final target = (_data + index).ref.model;
    for (var i = 0; i < 16; i++) {
      target[i] = 0;
    }
    target[0] = 1;
    target[5] = 1;
    target[10] = 1;
    target[12] = x;
    target[13] = y;
    target[14] = z;
    target[15] = 1;
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    calloc.free(_data);
  }
}

/// High-level 3-D renderer backed by [VkbRenderer3D].
///
/// Typical per-frame usage:
/// ```dart
/// renderer.beginFrame();
/// renderer.drawMesh(cubeMesh, mvp: camera.viewProjection(aspect) * model);
/// renderer.endFrame();
/// ```
class Renderer3D {
  final Renderer3DBindings _b;
  final VkbRenderer3DPtr _handle;
  final Expando<_PreparedMesh> _meshCache = Expando<_PreparedMesh>(
    'Renderer3D mesh cache',
  );
  final List<_PreparedMesh> _preparedMeshes = [];

  Renderer3D._(this._b, this._handle);

  factory Renderer3D.create(
    Renderer3DBindings bindings,
    ffi.Pointer<ffi.Void> glfwWindow, {
    required String vertSpvPath,
    required String fragSpvPath,
  }) {
    final vp = vertSpvPath.toNativeUtf8();
    final fp = fragSpvPath.toNativeUtf8();
    final out = calloc<VkbRenderer3DPtr>();
    try {
      VulkanException.check(
        bindings.create(glfwWindow, vp.cast(), fp.cast(), out),
        'vkb_renderer3d_create',
      );
      return Renderer3D._(bindings, out.value);
    } finally {
      malloc.free(vp);
      malloc.free(fp);
      calloc.free(out);
    }
  }

  /// Android path: pass [nativeWindow] as `ANativeWindow*` address (from
  /// [FlutterVulkanContext.nativeWindow]) and raw SPIR-V bytes loaded from the
  /// Flutter asset bundle.
  ///
  /// [gpuIndex] selects a specific GPU by index (from [enumerateGpus]).
  /// Defaults to -1 (automatic selection).
  factory Renderer3D.createForAndroid(
    ffi.DynamicLibrary lib, {
    required int nativeWindow,
    required int width,
    required int height,
    required dart_typed.Uint8List vertSpv,
    required dart_typed.Uint8List fragSpv,
    int gpuIndex = -1,
  }) {
    final bindings = Renderer3DBindings(lib);
    final vp = calloc<ffi.Uint8>(vertSpv.length);
    final fp = calloc<ffi.Uint8>(fragSpv.length);
    final out = calloc<VkbRenderer3DPtr>();
    try {
      for (var i = 0; i < vertSpv.length; i++) {
        vp[i] = vertSpv[i];
      }
      for (var i = 0; i < fragSpv.length; i++) {
        fp[i] = fragSpv[i];
      }
      if (gpuIndex >= 0) {
        VulkanException.check(
          bindings.createAndroidGpu(
            ffi.Pointer.fromAddress(nativeWindow),
            width,
            height,
            vp,
            vertSpv.length,
            fp,
            fragSpv.length,
            gpuIndex,
            out,
          ),
          'vkb_renderer3d_create_android_gpu',
        );
      } else {
        VulkanException.check(
          bindings.createAndroid(
            ffi.Pointer.fromAddress(nativeWindow),
            width,
            height,
            vp,
            vertSpv.length,
            fp,
            fragSpv.length,
            out,
          ),
          'vkb_renderer3d_create_android',
        );
      }
      return Renderer3D._(bindings, out.value);
    } finally {
      calloc.free(vp);
      calloc.free(fp);
      calloc.free(out);
    }
  }

  /// Wrap an already-created renderer pointer (e.g. returned via MethodChannel
  /// from the Windows Flutter plugin).
  factory Renderer3D.fromPointer(ffi.DynamicLibrary lib, int ptr) {
    final bindings = Renderer3DBindings(lib);
    return Renderer3D._(bindings, ffi.Pointer.fromAddress(ptr));
  }

  /// Returns the list of Vulkan-capable GPUs available on this system.
  ///
  /// Use the returned [GpuInfo.index] values to select a specific GPU when
  /// creating a renderer with [gpuIndex].
  static List<GpuInfo> enumerateGpus(ffi.DynamicLibrary lib) {
    final bindings = Renderer3DBindings(lib);
    final countPtr = calloc<ffi.Uint32>();
    try {
      if (bindings.enumerateGpus(ffi.nullptr, countPtr) != 0) return [];
      final count = countPtr.value;
      if (count == 0) return [];
      final infosPtr = calloc<VkbGpuInfo>(count);
      try {
        bindings.enumerateGpus(infosPtr, countPtr);
        return List.generate(countPtr.value, (i) {
          final info = (infosPtr + i).ref;
          final name = (infosPtr + i)
              .cast<Utf8>()
              .toDartString(length: 255)
              .replaceAll('\x00', '');
          return GpuInfo(
            index: i,
            name: name,
            deviceType: VulkanDeviceType.fromInt(info.deviceType),
            vendorId: info.vendorId,
          );
        });
      } finally {
        calloc.free(infosPtr);
      }
    } finally {
      calloc.free(countPtr);
    }
  }

  /// Offscreen path: creates a headless Vulkan renderer that renders into a
  /// host-visible buffer readable via [readPixels]. Available on Windows and
  /// Linux desktop; not on Android.
  ///
  /// [gpuIndex] selects a specific GPU by index (from [enumerateGpus]).
  /// Defaults to -1 (automatic selection).
  factory Renderer3D.createOffscreen(
    ffi.DynamicLibrary lib, {
    required int width,
    required int height,
    required dart_typed.Uint8List vertSpv,
    required dart_typed.Uint8List fragSpv,
    int gpuIndex = -1,
  }) {
    final bindings = Renderer3DBindings(lib);
    final vp = calloc<ffi.Uint8>(vertSpv.length);
    final fp = calloc<ffi.Uint8>(fragSpv.length);
    final out = calloc<VkbRenderer3DPtr>();
    try {
      for (var i = 0; i < vertSpv.length; i++) {
        vp[i] = vertSpv[i];
      }
      for (var i = 0; i < fragSpv.length; i++) {
        fp[i] = fragSpv[i];
      }
      if (gpuIndex >= 0) {
        VulkanException.check(
          bindings.createOffscreenGpu(
            width,
            height,
            vp,
            vertSpv.length,
            fp,
            fragSpv.length,
            gpuIndex,
            out,
          ),
          'vkb_renderer3d_create_offscreen_gpu',
        );
      } else {
        VulkanException.check(
          bindings.createOffscreen(
            width,
            height,
            vp,
            vertSpv.length,
            fp,
            fragSpv.length,
            out,
          ),
          'vkb_renderer3d_create_offscreen',
        );
      }
      return Renderer3D._(bindings, out.value);
    } finally {
      calloc.free(vp);
      calloc.free(fp);
      calloc.free(out);
    }
  }

  // ---- Frame lifecycle ----------------------------------------------------

  /// `true` when the last begin/end detected a stale swapchain.
  /// The game loop should call [onResize] when this is set.
  bool needsResize = false;

  /// Returns `true` if the frame was started successfully.
  /// Sets [needsResize] when the swapchain is out of date.
  bool beginFrame() {
    needsResize = false;
    final rc = _b.beginFrame(_handle);
    if (rc == -4) {
      needsResize = true;
      return false;
    }
    VulkanException.check(rc, 'vkb_renderer3d_begin_frame');
    return true;
  }

  void endFrame() {
    final rc = _b.endFrame(_handle);
    if (rc == -4) {
      needsResize = true;
      return;
    }
    if (rc != 0) VulkanException.check(rc, 'vkb_renderer3d_end_frame');
  }

  // ---- Draw calls ---------------------------------------------------------

  // Reusable 128-byte push-constant buffer.
  late final _pcBuf = calloc<VkbPushConst3D>();

  /// Zero-allocation draw using pre-allocated FFI vertex/index buffers.
  ///
  /// [vertFloats] — flat float buffer: 12 floats per vertex in order
  ///               x,y,z, nx,ny,nz, r,g,b,a, u,v (matches VkbVertex3D).
  /// [vertCount]  — number of vertices.
  /// [idxData]    — uint16 index buffer.
  /// [idxCount]   — number of indices.
  /// [mvp]        — model-view-projection matrix.
  void drawRaw(
    ffi.Pointer<ffi.Float> vertFloats,
    int vertCount,
    ffi.Pointer<ffi.Uint16> idxData,
    int idxCount,
    Mat4 mvp, {
    Mat4? normalMat,
  }) {
    final md = mvp.data;
    final nd = (normalMat ?? mvp).data;
    for (var i = 0; i < 16; i++) {
      _pcBuf.ref.mvp[i] = md[i];
      _pcBuf.ref.normalMat[i] = nd[i];
    }
    VulkanException.check(
      _b.drawMesh(
        _handle,
        vertFloats.cast<VkbVertex3D>(),
        vertCount,
        idxData,
        idxCount,
        _pcBuf,
      ),
      'vkb_renderer3d_draw_mesh',
    );
  }

  /// Draws [mesh] with the given MVP and normal matrices.
  ///
  /// [mvp]       — model-view-projection matrix (clip-space transform).
  /// [normalMat] — transpose(inverse(model)); defaults to [mvp] rotation part.
  void drawMesh(Mesh mesh, {required Mat4 mvp, Mat4? normalMat}) {
    var prepared = _meshCache[mesh];
    if (prepared == null) {
      prepared = _PreparedMesh.fromMesh(mesh);
      _meshCache[mesh] = prepared;
      _preparedMeshes.add(prepared);
    }

    drawRaw(
      prepared.vertices.cast<ffi.Float>(),
      prepared.vertexCount,
      prepared.indices,
      prepared.indexCount,
      mvp,
      normalMat: normalMat,
    );
  }

  /// Draws up to 100,000 copies of [mesh] in one Vulkan draw call.
  void drawMeshInstanced(
    Mesh mesh, {
    required InstanceBuffer instances,
    required int instanceCount,
    required Mat4 mvp,
    Mat4? normalMat,
  }) {
    if (instanceCount <= 0 || instanceCount > instances.capacity) {
      throw RangeError.range(
        instanceCount,
        1,
        instances.capacity,
        'instanceCount',
      );
    }

    var prepared = _meshCache[mesh];
    if (prepared == null) {
      prepared = _PreparedMesh.fromMesh(mesh);
      _meshCache[mesh] = prepared;
      _preparedMeshes.add(prepared);
    }

    final mvpData = mvp.data;
    final normalData = (normalMat ?? Mat4.identity()).data;
    for (var i = 0; i < 16; i++) {
      _pcBuf.ref.mvp[i] = mvpData[i];
      _pcBuf.ref.normalMat[i] = normalData[i];
    }

    VulkanException.check(
      _b.drawMeshInstanced(
        _handle,
        prepared.vertices,
        prepared.vertexCount,
        prepared.indices,
        prepared.indexCount,
        _pcBuf,
        instances._data,
        instanceCount,
      ),
      'vkb_renderer3d_draw_mesh_instanced',
    );
  }

  /// Upload an RGBA8 texture atlas. Call during onLoad, before the first frame.
  /// [pixels] must be [width * height * 4] bytes, row-major RGBA.
  void loadTexture(dart_typed.Uint8List pixels, int width, int height) {
    final ptr = calloc<ffi.Uint8>(pixels.length);
    try {
      for (var i = 0; i < pixels.length; i++) {
        ptr[i] = pixels[i];
      }
      VulkanException.check(
        _b.uploadTexture(_handle, ptr, width, height),
        'vkb_renderer3d_upload_texture',
      );
    } finally {
      calloc.free(ptr);
    }
  }

  void onResize(int width, int height) => _b.resize(_handle, width, height);

  /// Raw pointer address of the underlying C++ renderer object.
  /// Useful when passing the renderer to another API (e.g. the Windows Flutter
  /// plugin's `registerTexture` MethodChannel call).
  int get handleAddress => _handle.address;

  /// Returns the raw pointer to the persistently-mapped readback buffer
  /// (width * height * 4 bytes, RGBA8). Only valid on offscreen renderers
  /// after a completed [endFrame].
  ffi.Pointer<ffi.Uint8> readPixels() {
    final outPtr = calloc<ffi.Pointer<ffi.Uint8>>();
    try {
      VulkanException.check(
        _b.readPixels(_handle, outPtr),
        'vkb_renderer3d_read_pixels',
      );
      return outPtr.value;
    } finally {
      calloc.free(outPtr);
    }
  }

  void dispose() {
    for (final mesh in _preparedMeshes) {
      mesh.dispose();
    }
    _preparedMeshes.clear();
    calloc.free(_pcBuf);
    _b.destroy(_handle);
  }
}

class _PreparedMesh {
  final ffi.Pointer<VkbVertex3D> vertices;
  final int vertexCount;
  final ffi.Pointer<ffi.Uint16> indices;
  final int indexCount;

  _PreparedMesh({
    required this.vertices,
    required this.vertexCount,
    required this.indices,
    required this.indexCount,
  });

  factory _PreparedMesh.fromMesh(Mesh mesh) {
    final vertices = calloc<VkbVertex3D>(mesh.vertices.length);
    final indices = calloc<ffi.Uint16>(mesh.indices.length);

    for (var i = 0; i < mesh.vertices.length; i++) {
      final source = mesh.vertices[i];
      final target = (vertices + i).ref;
      target.x = source.position.x;
      target.y = source.position.y;
      target.z = source.position.z;
      target.nx = source.normal.x;
      target.ny = source.normal.y;
      target.nz = source.normal.z;
      target.r = source.color.r;
      target.g = source.color.g;
      target.b = source.color.b;
      target.a = source.color.a;
      target.u = source.uv.x;
      target.v = source.uv.y;
    }
    for (var i = 0; i < mesh.indices.length; i++) {
      indices[i] = mesh.indices[i];
    }

    return _PreparedMesh(
      vertices: vertices,
      vertexCount: mesh.vertices.length,
      indices: indices,
      indexCount: mesh.indices.length,
    );
  }

  void dispose() {
    calloc.free(vertices);
    calloc.free(indices);
  }
}
