import 'dart:ffi' as ffi;

// ---------------------------------------------------------------------------
// Opaque handle
// ---------------------------------------------------------------------------
final class VkbRenderer3DOpaque extends ffi.Opaque {}

typedef VkbRenderer3DPtr = ffi.Pointer<VkbRenderer3DOpaque>;

// ---------------------------------------------------------------------------
// VkbGpuInfo — mirrors the C struct exactly (name[256] + deviceType + vendorId)
// ---------------------------------------------------------------------------
final class VkbGpuInfo extends ffi.Struct {
  @ffi.Array.multi([256])
  external ffi.Array<ffi.Char> name;

  @ffi.Uint32()
  external int deviceType;

  @ffi.Uint32()
  external int vendorId;
}

// ---------------------------------------------------------------------------
// VkbVertex3D — 12 floats = 48 bytes
// ---------------------------------------------------------------------------
final class VkbVertex3D extends ffi.Struct {
  @ffi.Float()
  external double x;
  @ffi.Float()
  external double y;
  @ffi.Float()
  external double z;
  @ffi.Float()
  external double nx;
  @ffi.Float()
  external double ny;
  @ffi.Float()
  external double nz;
  @ffi.Float()
  external double r;
  @ffi.Float()
  external double g;
  @ffi.Float()
  external double b;
  @ffi.Float()
  external double a;
  @ffi.Float()
  external double u;
  @ffi.Float()
  external double v;
}

// ---------------------------------------------------------------------------
// VkbPushConst3D — mvp (16 floats) + normal_mat (16 floats) = 128 bytes
// ---------------------------------------------------------------------------
final class VkbPushConst3D extends ffi.Struct {
  @ffi.Array.multi([16])
  external ffi.Array<ffi.Float> mvp;

  @ffi.Array.multi([16])
  external ffi.Array<ffi.Float> normalMat;
}

final class VkbInstance3D extends ffi.Struct {
  @ffi.Array.multi([16])
  external ffi.Array<ffi.Float> model;
}

// ---------------------------------------------------------------------------
// Native function signatures
// ---------------------------------------------------------------------------
typedef _Renderer3DCreateNative =
    ffi.Int32 Function(
      ffi.Pointer<ffi.Void> glfwWindow,
      ffi.Pointer<ffi.Char> vertSpvPath,
      ffi.Pointer<ffi.Char> fragSpvPath,
      ffi.Pointer<VkbRenderer3DPtr> out,
    );
typedef Renderer3DCreate =
    int Function(
      ffi.Pointer<ffi.Void> glfwWindow,
      ffi.Pointer<ffi.Char> vertSpvPath,
      ffi.Pointer<ffi.Char> fragSpvPath,
      ffi.Pointer<VkbRenderer3DPtr> out,
    );

typedef _Renderer3DCreateAndroidNative =
    ffi.Int32 Function(
      ffi.Pointer<ffi.Void> nativeWindow,
      ffi.Int32 width,
      ffi.Int32 height,
      ffi.Pointer<ffi.Uint8> vertSpv,
      ffi.Uint32 vertSpvSize,
      ffi.Pointer<ffi.Uint8> fragSpv,
      ffi.Uint32 fragSpvSize,
      ffi.Pointer<VkbRenderer3DPtr> out,
    );
typedef Renderer3DCreateAndroid =
    int Function(
      ffi.Pointer<ffi.Void> nativeWindow,
      int width,
      int height,
      ffi.Pointer<ffi.Uint8> vertSpv,
      int vertSpvSize,
      ffi.Pointer<ffi.Uint8> fragSpv,
      int fragSpvSize,
      ffi.Pointer<VkbRenderer3DPtr> out,
    );

typedef _Renderer3DDestroyNative = ffi.Void Function(VkbRenderer3DPtr r);
typedef Renderer3DDestroy = void Function(VkbRenderer3DPtr r);
typedef _Renderer3DBeginFrameNative = ffi.Int32 Function(VkbRenderer3DPtr r);
typedef Renderer3DBeginFrame = int Function(VkbRenderer3DPtr r);
typedef _Renderer3DEndFrameNative = ffi.Int32 Function(VkbRenderer3DPtr r);
typedef Renderer3DEndFrame = int Function(VkbRenderer3DPtr r);

typedef _Renderer3DDrawMeshNative =
    ffi.Int32 Function(
      VkbRenderer3DPtr r,
      ffi.Pointer<VkbVertex3D> vertices,
      ffi.Uint32 vertexCount,
      ffi.Pointer<ffi.Uint16> indices,
      ffi.Uint32 indexCount,
      ffi.Pointer<VkbPushConst3D> pushConst,
    );
typedef Renderer3DDrawMesh =
    int Function(
      VkbRenderer3DPtr r,
      ffi.Pointer<VkbVertex3D> vertices,
      int vertexCount,
      ffi.Pointer<ffi.Uint16> indices,
      int indexCount,
      ffi.Pointer<VkbPushConst3D> pushConst,
    );

typedef _Renderer3DDrawMeshInstancedNative =
    ffi.Int32 Function(
      VkbRenderer3DPtr r,
      ffi.Pointer<VkbVertex3D> vertices,
      ffi.Uint32 vertexCount,
      ffi.Pointer<ffi.Uint16> indices,
      ffi.Uint32 indexCount,
      ffi.Pointer<VkbPushConst3D> pushConst,
      ffi.Pointer<VkbInstance3D> instances,
      ffi.Uint32 instanceCount,
    );
typedef Renderer3DDrawMeshInstanced =
    int Function(
      VkbRenderer3DPtr r,
      ffi.Pointer<VkbVertex3D> vertices,
      int vertexCount,
      ffi.Pointer<ffi.Uint16> indices,
      int indexCount,
      ffi.Pointer<VkbPushConst3D> pushConst,
      ffi.Pointer<VkbInstance3D> instances,
      int instanceCount,
    );

typedef _Renderer3DResizeNative =
    ffi.Int32 Function(VkbRenderer3DPtr r, ffi.Int32 w, ffi.Int32 h);
typedef Renderer3DResize = int Function(VkbRenderer3DPtr r, int w, int h);

typedef _UploadTextureNative =
    ffi.Int32 Function(
      VkbRenderer3DPtr r,
      ffi.Pointer<ffi.Uint8> pixels,
      ffi.Int32 width,
      ffi.Int32 height,
    );
typedef UploadTexture =
    int Function(
      VkbRenderer3DPtr r,
      ffi.Pointer<ffi.Uint8> pixels,
      int width,
      int height,
    );

typedef _Renderer3DCreateOffscreenNative =
    ffi.Int32 Function(
      ffi.Int32 width,
      ffi.Int32 height,
      ffi.Pointer<ffi.Uint8> vertSpv,
      ffi.Uint32 vertSpvSize,
      ffi.Pointer<ffi.Uint8> fragSpv,
      ffi.Uint32 fragSpvSize,
      ffi.Pointer<VkbRenderer3DPtr> out,
    );
typedef Renderer3DCreateOffscreen =
    int Function(
      int width,
      int height,
      ffi.Pointer<ffi.Uint8> vertSpv,
      int vertSpvSize,
      ffi.Pointer<ffi.Uint8> fragSpv,
      int fragSpvSize,
      ffi.Pointer<VkbRenderer3DPtr> out,
    );

typedef _Renderer3DReadPixelsNative =
    ffi.Int32 Function(
      VkbRenderer3DPtr r,
      ffi.Pointer<ffi.Pointer<ffi.Uint8>> outPixels,
    );
typedef Renderer3DReadPixels =
    int Function(
      VkbRenderer3DPtr r,
      ffi.Pointer<ffi.Pointer<ffi.Uint8>> outPixels,
    );

typedef _EnumerateGpusNative =
    ffi.Int32 Function(
      ffi.Pointer<VkbGpuInfo> outInfos,
      ffi.Pointer<ffi.Uint32> outCount,
    );
typedef EnumerateGpus =
    int Function(
      ffi.Pointer<VkbGpuInfo> outInfos,
      ffi.Pointer<ffi.Uint32> outCount,
    );

typedef _Renderer3DCreateOffscreenGpuNative =
    ffi.Int32 Function(
      ffi.Int32 width,
      ffi.Int32 height,
      ffi.Pointer<ffi.Uint8> vertSpv,
      ffi.Uint32 vertSpvSize,
      ffi.Pointer<ffi.Uint8> fragSpv,
      ffi.Uint32 fragSpvSize,
      ffi.Int32 gpuIndex,
      ffi.Pointer<VkbRenderer3DPtr> out,
    );
typedef Renderer3DCreateOffscreenGpu =
    int Function(
      int width,
      int height,
      ffi.Pointer<ffi.Uint8> vertSpv,
      int vertSpvSize,
      ffi.Pointer<ffi.Uint8> fragSpv,
      int fragSpvSize,
      int gpuIndex,
      ffi.Pointer<VkbRenderer3DPtr> out,
    );

typedef _Renderer3DCreateAndroidGpuNative =
    ffi.Int32 Function(
      ffi.Pointer<ffi.Void> nativeWindow,
      ffi.Int32 width,
      ffi.Int32 height,
      ffi.Pointer<ffi.Uint8> vertSpv,
      ffi.Uint32 vertSpvSize,
      ffi.Pointer<ffi.Uint8> fragSpv,
      ffi.Uint32 fragSpvSize,
      ffi.Int32 gpuIndex,
      ffi.Pointer<VkbRenderer3DPtr> out,
    );
typedef Renderer3DCreateAndroidGpu =
    int Function(
      ffi.Pointer<ffi.Void> nativeWindow,
      int width,
      int height,
      ffi.Pointer<ffi.Uint8> vertSpv,
      int vertSpvSize,
      ffi.Pointer<ffi.Uint8> fragSpv,
      int fragSpvSize,
      int gpuIndex,
      ffi.Pointer<VkbRenderer3DPtr> out,
    );

// ---------------------------------------------------------------------------
// Binding container
// ---------------------------------------------------------------------------
class Renderer3DBindings {
  late final Renderer3DCreate create;
  late final Renderer3DCreateAndroid createAndroid;
  late final Renderer3DCreateOffscreen createOffscreen;
  late final Renderer3DCreateOffscreenGpu createOffscreenGpu;
  late final Renderer3DCreateAndroidGpu createAndroidGpu;
  late final EnumerateGpus enumerateGpus;
  late final Renderer3DReadPixels readPixels;
  late final Renderer3DDestroy destroy;
  late final Renderer3DBeginFrame beginFrame;
  late final Renderer3DDrawMesh drawMesh;
  late final Renderer3DDrawMeshInstanced drawMeshInstanced;
  late final Renderer3DEndFrame endFrame;
  late final Renderer3DResize resize;
  late final UploadTexture uploadTexture;

  Renderer3DBindings(ffi.DynamicLibrary lib) {
    destroy = lib.lookupFunction<_Renderer3DDestroyNative, Renderer3DDestroy>(
      'vkb_renderer3d_destroy',
    );
    beginFrame = lib
        .lookupFunction<_Renderer3DBeginFrameNative, Renderer3DBeginFrame>(
          'vkb_renderer3d_begin_frame',
        );
    drawMesh = lib
        .lookupFunction<_Renderer3DDrawMeshNative, Renderer3DDrawMesh>(
          'vkb_renderer3d_draw_mesh',
        );
    drawMeshInstanced = lib
        .lookupFunction<
          _Renderer3DDrawMeshInstancedNative,
          Renderer3DDrawMeshInstanced
        >('vkb_renderer3d_draw_mesh_instanced');
    endFrame = lib
        .lookupFunction<_Renderer3DEndFrameNative, Renderer3DEndFrame>(
          'vkb_renderer3d_end_frame',
        );
    resize = lib.lookupFunction<_Renderer3DResizeNative, Renderer3DResize>(
      'vkb_renderer3d_resize',
    );
    uploadTexture = lib.lookupFunction<_UploadTextureNative, UploadTexture>(
      'vkb_renderer3d_upload_texture',
    );

    // Desktop (GLFW) — not present in the Flutter Windows plugin DLL.
    try {
      create = lib.lookupFunction<_Renderer3DCreateNative, Renderer3DCreate>(
        'vkb_renderer3d_create',
      );
    } catch (_) {
      create = (_, p, q, r) => -5;
    }
    // Android path — not present on desktop.
    try {
      createAndroid = lib
          .lookupFunction<
            _Renderer3DCreateAndroidNative,
            Renderer3DCreateAndroid
          >('vkb_renderer3d_create_android');
    } catch (_) {
      createAndroid = (_, a, b, c, d, e, f, g) => -5;
    }
    // Offscreen path — present on Windows plugin and standalone desktop lib.
    try {
      createOffscreen = lib
          .lookupFunction<
            _Renderer3DCreateOffscreenNative,
            Renderer3DCreateOffscreen
          >('vkb_renderer3d_create_offscreen');
    } catch (_) {
      createOffscreen = (a, b, c, d, e, f, g) => -5;
    }
    // Offscreen with explicit GPU index.
    try {
      createOffscreenGpu = lib
          .lookupFunction<
            _Renderer3DCreateOffscreenGpuNative,
            Renderer3DCreateOffscreenGpu
          >('vkb_renderer3d_create_offscreen_gpu');
    } catch (_) {
      createOffscreenGpu = (a, b, c, d, e, f, g, h) => -5;
    }
    // Android with explicit GPU index.
    try {
      createAndroidGpu = lib
          .lookupFunction<
            _Renderer3DCreateAndroidGpuNative,
            Renderer3DCreateAndroidGpu
          >('vkb_renderer3d_create_android_gpu');
    } catch (_) {
      createAndroidGpu = (_, a, b, c, d, e, f, g, h) => -5;
    }
    // GPU enumeration — desktop only.
    try {
      enumerateGpus = lib.lookupFunction<_EnumerateGpusNative, EnumerateGpus>(
        'vkb_enumerate_gpus',
      );
    } catch (_) {
      enumerateGpus = (_, p) => -5;
    }
    // readPixels — offscreen only.
    try {
      readPixels = lib
          .lookupFunction<_Renderer3DReadPixelsNative, Renderer3DReadPixels>(
            'vkb_renderer3d_read_pixels',
          );
    } catch (_) {
      readPixels = (_, p) => -5;
    }
  }
}
