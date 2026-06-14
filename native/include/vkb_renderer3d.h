#pragma once
/*
 * vkb_renderer3d.h
 *
 * Minimal Vulkan 3-D renderer.
 * Features: depth buffer, perspective projection, per-draw MVP push constant,
 *           vertex colours + normals, basic Lambertian lighting in the shader.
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

/* Opaque handle */
typedef struct VkbRenderer3D_T* VkbRenderer3D;

/* --------------------------------------------------------------------------
 * 3-D vertex — matches the GLSL vertex shader input layout.
 * 12 floats = 48 bytes per vertex.
 * -------------------------------------------------------------------------- */
typedef struct {
  float x, y, z;      /* object-space position */
  float nx, ny, nz;   /* object-space normal   */
  float r, g, b, a;   /* vertex colour (linear) */
  float u, v;         /* texture UV             */
} VkbVertex3D;

/* Column-major 4×4 matrix (same as for 2-D renderer) */
typedef struct { float m[16]; } VkbMat4_3D;

/* --------------------------------------------------------------------------
 * Push constant layout (vertex shader)
 *   offset 0  : mat4 mvp        (64 bytes)
 *   offset 64 : mat4 normal_mat (64 bytes)  — transpose(inverse(model))
 *   Total: 128 bytes
 * -------------------------------------------------------------------------- */
typedef struct {
  float mvp[16];
  float normal_mat[16];
} VkbPushConst3D;

/* Per-instance model matrix, column-major. */
typedef struct {
  float model[16];
} VkbInstance3D;

/* --------------------------------------------------------------------------
 * Lifecycle
 * -------------------------------------------------------------------------- */
/* Desktop (GLFW): vert_spv_path / frag_spv_path are filesystem paths */
VKB_EXPORT int32_t vkb_renderer3d_create(
    void*           glfw_window,       /* GLFWwindow* */
    const char*     vert_spv_path,
    const char*     frag_spv_path,
    VkbRenderer3D*  out_renderer);

/* Android: native_window is ANativeWindow*; SPIR-V passed as raw bytes */
VKB_EXPORT int32_t vkb_renderer3d_create_android(
    void*           native_window,     /* ANativeWindow* */
    int32_t         width,
    int32_t         height,
    const void*     vert_spv,
    uint32_t        vert_spv_size,
    const void*     frag_spv,
    uint32_t        frag_spv_size,
    VkbRenderer3D*  out_renderer);

/* Offscreen (no window / surface): SPIR-V passed as raw bytes */
VKB_EXPORT int32_t vkb_renderer3d_create_offscreen(
    int32_t         width,
    int32_t         height,
    const void*     vert_spv,
    uint32_t        vert_spv_size,
    const void*     frag_spv,
    uint32_t        frag_spv_size,
    VkbRenderer3D*  out_renderer);

/* Returns a pointer to the persistently-mapped readback buffer (width*height*4 bytes, RGBA8).
 * Valid only after a successful end_frame on an offscreen renderer. */
VKB_EXPORT int32_t vkb_renderer3d_read_pixels(VkbRenderer3D r, uint8_t** out_pixels);

VKB_EXPORT void vkb_renderer3d_destroy(VkbRenderer3D r);

/* --------------------------------------------------------------------------
 * Per-frame API
 * -------------------------------------------------------------------------- */
VKB_EXPORT int32_t vkb_renderer3d_begin_frame(VkbRenderer3D r);

/* Draw one mesh batch.
 * vertices     — array of VkbVertex3D
 * vertex_count — number of vertices
 * indices      — uint16_t index array; NULL → draw as triangle list directly
 * index_count  — number of indices (0 if indices == NULL)
 * push_const   — MVP + normal matrix for this draw call
 */
VKB_EXPORT int32_t vkb_renderer3d_draw_mesh(
    VkbRenderer3D        r,
    const VkbVertex3D*   vertices,
    uint32_t             vertex_count,
    const uint16_t*      indices,
    uint32_t             index_count,
    const VkbPushConst3D* push_const);

/* Draw many copies of one mesh in a single Vulkan draw call. */
VKB_EXPORT int32_t vkb_renderer3d_draw_mesh_instanced(
    VkbRenderer3D         r,
    const VkbVertex3D*    vertices,
    uint32_t              vertex_count,
    const uint16_t*       indices,
    uint32_t              index_count,
    const VkbPushConst3D* push_const,
    const VkbInstance3D*  instances,
    uint32_t              instance_count);

VKB_EXPORT int32_t vkb_renderer3d_end_frame(VkbRenderer3D r);

/* Rebuild swapchain + depth buffer after a window resize */
VKB_EXPORT int32_t vkb_renderer3d_resize(VkbRenderer3D r, int32_t w, int32_t h);

/* Upload an RGBA8 texture atlas. Call once before the first draw.
 * width / height must be powers of two.
 * pixels: row-major RGBA8 data, width*height*4 bytes.
 */
VKB_EXPORT int32_t vkb_renderer3d_upload_texture(
    VkbRenderer3D r,
    const uint8_t* pixels,
    int32_t        width,
    int32_t        height);

/* --------------------------------------------------------------------------
 * GPU enumeration
 * -------------------------------------------------------------------------- */
typedef struct {
  char     name[256];
  uint32_t device_type; /* VkPhysicalDeviceType: 0=other 1=integrated 2=discrete 3=virtual 4=cpu */
  uint32_t vendor_id;
} VkbGpuInfo;

/* Fill *out_count with the number of available GPUs.
 * Pass out_infos=NULL for a count-only query; otherwise fills up to *out_count entries
 * and writes the actual count back into *out_count.
 * Returns VKB_SUCCESS or VKB_ERROR_INIT if Vulkan is unavailable. */
VKB_EXPORT int32_t vkb_enumerate_gpus(VkbGpuInfo* out_infos, uint32_t* out_count);

/* Like vkb_renderer3d_create_offscreen but selects a specific GPU by index
 * (0-based, matching the order from vkb_enumerate_gpus).
 * gpu_index == -1 → automatic selection identical to vkb_renderer3d_create_offscreen. */
VKB_EXPORT int32_t vkb_renderer3d_create_offscreen_gpu(
    int32_t         width,
    int32_t         height,
    const void*     vert_spv,
    uint32_t        vert_spv_size,
    const void*     frag_spv,
    uint32_t        frag_spv_size,
    int32_t         gpu_index,
    VkbRenderer3D*  out_renderer);

/* Like vkb_renderer3d_create_android but selects a specific GPU by index.
 * gpu_index == -1 → automatic selection. */
VKB_EXPORT int32_t vkb_renderer3d_create_android_gpu(
    void*           native_window,
    int32_t         width,
    int32_t         height,
    const void*     vert_spv,
    uint32_t        vert_spv_size,
    const void*     frag_spv,
    uint32_t        frag_spv_size,
    int32_t         gpu_index,
    VkbRenderer3D*  out_renderer);

/* --------------------------------------------------------------------------
 * Result codes (shared)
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
