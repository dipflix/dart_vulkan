/*
 * vkb_renderer3d.cpp
 *
 * Minimal Vulkan 3-D renderer with depth buffer, index buffer support,
 * and a Lambert lighting model in the shader.
 */

#include "../include/vkb_renderer3d.h"

#include <vulkan/vulkan.h>
#include <cstdio>
#include <cstring>
#include <fstream>
#include <vector>
#include <algorithm>

#if !defined(__ANDROID__)
#define GLFW_INCLUDE_NONE
#define GLFW_INCLUDE_VULKAN
#include <GLFW/glfw3.h>
#include "imgui.h"
#include "imgui_impl_glfw.h"
#include "imgui_impl_vulkan.h"
#include "ImGuizmo.h"  // resolved via target_include_directories on imguizmo_vkb
#endif

/* ---- constants ----------------------------------------------------------- */
static constexpr uint32_t MAX_VERTICES = 1 << 22; // 4 M vertices per frame
static constexpr uint32_t MAX_INDICES  = MAX_VERTICES * 3;
static constexpr uint32_t MAX_INSTANCES = 100000;

/* ---- helpers ------------------------------------------------------------- */
static std::vector<char> read_spv(const char* path) {
  std::ifstream f(path, std::ios::ate | std::ios::binary);
  if (!f.is_open()) { fprintf(stderr,"[VKB3D] Cannot open %s\n",path); return {}; }
  size_t n = (size_t)f.tellg();
  std::vector<char> buf(n);
  f.seekg(0); f.read(buf.data(), (std::streamsize)n);
  return buf;
}

static uint32_t find_memory(VkPhysicalDevice pd, uint32_t filter,
                              VkMemoryPropertyFlags props) {
  VkPhysicalDeviceMemoryProperties mem;
  vkGetPhysicalDeviceMemoryProperties(pd, &mem);
  for (uint32_t i = 0; i < mem.memoryTypeCount; ++i)
    if ((filter & (1u << i)) && (mem.memoryTypes[i].propertyFlags & props) == props)
      return i;
  return UINT32_MAX;
}

static VkResult create_buffer(VkDevice dev, VkPhysicalDevice pd,
                               VkDeviceSize size, VkBufferUsageFlags usage,
                               VkMemoryPropertyFlags props,
                               VkBuffer* buf, VkDeviceMemory* mem) {
  VkBufferCreateInfo bci = { VK_STRUCTURE_TYPE_BUFFER_CREATE_INFO };
  bci.size        = size;
  bci.usage       = usage;
  bci.sharingMode = VK_SHARING_MODE_EXCLUSIVE;
  VkResult r = vkCreateBuffer(dev, &bci, nullptr, buf);
  if (r != VK_SUCCESS) return r;
  VkMemoryRequirements mr;
  vkGetBufferMemoryRequirements(dev, *buf, &mr);
  VkMemoryAllocateInfo mai = { VK_STRUCTURE_TYPE_MEMORY_ALLOCATE_INFO };
  mai.allocationSize  = mr.size;
  mai.memoryTypeIndex = find_memory(pd, mr.memoryTypeBits, props);
  r = vkAllocateMemory(dev, &mai, nullptr, mem);
  if (r != VK_SUCCESS) return r;
  return vkBindBufferMemory(dev, *buf, *mem, 0);
}

static VkResult create_image(VkDevice dev, VkPhysicalDevice pd,
                              uint32_t w, uint32_t h, VkFormat fmt,
                              VkImageUsageFlags usage,
                              VkImage* img, VkDeviceMemory* mem) {
  VkImageCreateInfo ici = { VK_STRUCTURE_TYPE_IMAGE_CREATE_INFO };
  ici.imageType   = VK_IMAGE_TYPE_2D;
  ici.format      = fmt;
  ici.extent      = { w, h, 1 };
  ici.mipLevels   = 1;
  ici.arrayLayers = 1;
  ici.samples     = VK_SAMPLE_COUNT_1_BIT;
  ici.tiling      = VK_IMAGE_TILING_OPTIMAL;
  ici.usage       = usage;
  ici.sharingMode = VK_SHARING_MODE_EXCLUSIVE;
  ici.initialLayout = VK_IMAGE_LAYOUT_UNDEFINED;
  VkResult r = vkCreateImage(dev, &ici, nullptr, img);
  if (r != VK_SUCCESS) return r;
  VkMemoryRequirements mr;
  vkGetImageMemoryRequirements(dev, *img, &mr);
  VkMemoryAllocateInfo mai = { VK_STRUCTURE_TYPE_MEMORY_ALLOCATE_INFO };
  mai.allocationSize  = mr.size;
  mai.memoryTypeIndex = find_memory(pd, mr.memoryTypeBits,
                                    VK_MEMORY_PROPERTY_DEVICE_LOCAL_BIT);
  r = vkAllocateMemory(dev, &mai, nullptr, mem);
  if (r != VK_SUCCESS) return r;
  return vkBindImageMemory(dev, *img, *mem, 0);
}

/* ---- struct -------------------------------------------------------------- */
struct VkbRenderer3D_T {
  VkInstance       instance        = VK_NULL_HANDLE;
  VkPhysicalDevice physical_device = VK_NULL_HANDLE;
  VkDevice         device          = VK_NULL_HANDLE;
  VkSurfaceKHR     surface         = VK_NULL_HANDLE;
  VkQueue          graphics_queue  = VK_NULL_HANDLE;
  VkQueue          present_queue   = VK_NULL_HANDLE;
  uint32_t         gfx_family      = UINT32_MAX;
  uint32_t         prs_family      = UINT32_MAX;

  /* Swapchain */
  VkSwapchainKHR               swapchain      = VK_NULL_HANDLE;
  VkFormat                     sc_format      = VK_FORMAT_UNDEFINED;
  VkExtent2D                   sc_extent      = {0,0};
  std::vector<VkImage>         sc_images;
  std::vector<VkImageView>     sc_image_views;
  std::vector<VkFramebuffer>   framebuffers;

  /* Depth buffer */
  VkFormat         depth_format   = VK_FORMAT_D32_SFLOAT;
  VkImage          depth_image    = VK_NULL_HANDLE;
  VkDeviceMemory   depth_memory   = VK_NULL_HANDLE;
  VkImageView      depth_view     = VK_NULL_HANDLE;

  /* Render pass + pipeline */
  VkRenderPass     render_pass     = VK_NULL_HANDLE;
  VkPipelineLayout pipeline_layout = VK_NULL_HANDLE;
  VkPipeline       pipeline        = VK_NULL_HANDLE;

  /* Dynamic vertex buffer (host-visible, persistently mapped) */
  VkBuffer         vertex_buffer   = VK_NULL_HANDLE;
  VkDeviceMemory   vertex_memory   = VK_NULL_HANDLE;
  void*            vertex_mapped   = nullptr;

  /* Dynamic index buffer */
  VkBuffer         index_buffer    = VK_NULL_HANDLE;
  VkDeviceMemory   index_memory    = VK_NULL_HANDLE;
  void*            index_mapped    = nullptr;

  /* Dynamic instance buffer. Slot zero is a permanent identity matrix. */
  VkBuffer         instance_buffer = VK_NULL_HANDLE;
  VkDeviceMemory   instance_memory = VK_NULL_HANDLE;
  void*            instance_mapped = nullptr;

  /* Command recording */
  VkCommandPool                command_pool;
  std::vector<VkCommandBuffer> command_buffers;

  /* Sync */
  VkSemaphore      image_available = VK_NULL_HANDLE;
  VkSemaphore      render_finished = VK_NULL_HANDLE;
  VkFence          in_flight_fence = VK_NULL_HANDLE;

  /* Frame state */
  uint32_t current_image   = 0;
  bool     in_frame        = false;

  /* Texture atlas */
  VkImage          tex_image     = VK_NULL_HANDLE;
  VkDeviceMemory   tex_memory    = VK_NULL_HANDLE;
  VkImageView      tex_view      = VK_NULL_HANDLE;
  VkSampler        tex_sampler   = VK_NULL_HANDLE;

  /* Descriptor set for texture sampler */
  VkDescriptorSetLayout desc_layout = VK_NULL_HANDLE;
  VkDescriptorPool      tex_pool    = VK_NULL_HANDLE;
  VkDescriptorSet       tex_set     = VK_NULL_HANDLE;

  /* Ring-buffer offsets — reset at begin_frame, advanced per draw_mesh call.
   * This ensures each draw command reads its own data from the shared
   * host-coherent buffer (the GPU executes after vkQueueSubmit when all
   * CPU memcpy operations are already done; without per-draw offsets every
   * draw would see only the last-written data). */
  uint32_t ring_vertex_offset = 0;   // in vertices
  uint32_t ring_index_offset  = 0;   // in uint16s
  uint32_t ring_instance_offset = 1; // slot zero is identity

  /* ImGui / ImGuizmo (desktop only) */
#if !defined(__ANDROID__)
  GLFWwindow*      glfw_window  = nullptr;
#endif
  VkDescriptorPool imgui_pool   = VK_NULL_HANDLE;
  bool             imgui_ready  = false;

  /* Offscreen mode (no surface / swapchain — renders to a host-readable buffer) */
  bool          is_offscreen     = false;
  VkImage       off_image        = VK_NULL_HANDLE;
  VkDeviceMemory off_memory      = VK_NULL_HANDLE;
  VkImageView   off_view         = VK_NULL_HANDLE;
  /* Double-buffered readback: GPU writes buf[write_idx], CPU reads buf[read_idx].
   * After begin_frame waits for the previous frame's fence, read_idx is safe.  */
  VkBuffer      readback_buf[2]  = {};
  VkDeviceMemory readback_mem[2] = {};
  void*         readback_mapped[2] = {};
  uint32_t      readback_write_idx = 0; // which buffer the GPU will write to next
  uint32_t      off_width        = 0;
  uint32_t      off_height       = 0;

  /* Swapchain tuning */
  bool          prefer_low_latency = false; // true → try MAILBOX then FIFO_RELAXED then FIFO
};

/* ---- forward declarations ------------------------------------------------ */
static int32_t build_swapchain(VkbRenderer3D r, int32_t w, int32_t h);
static void    tear_swapchain(VkbRenderer3D r);
static void    tear_offscreen_target(VkbRenderer3D r);
#if !defined(__ANDROID__)
static int32_t build_offscreen_target(VkbRenderer3D r, uint32_t w, uint32_t h);
#endif
static int32_t build_pipeline(VkbRenderer3D r, const char* v, const char* f);
static int32_t build_pipeline_from_bytes(VkbRenderer3D r,
    const void* vs, uint32_t vs_sz, const void* fs, uint32_t fs_sz);
static int32_t finish_renderer_init(VkbRenderer3D r);

/* ---- texture upload helper ----------------------------------------------- */
static VkResult upload_pixels(VkbRenderer3D r,
                               const uint8_t* pixels,
                               uint32_t w, uint32_t h)
{
  /* Destroy previous texture if any */
  if (r->tex_sampler)  { vkDestroySampler  (r->device, r->tex_sampler, nullptr); r->tex_sampler = VK_NULL_HANDLE; }
  if (r->tex_view)     { vkDestroyImageView(r->device, r->tex_view,    nullptr); r->tex_view    = VK_NULL_HANDLE; }
  if (r->tex_image)    { vkDestroyImage    (r->device, r->tex_image,   nullptr); r->tex_image   = VK_NULL_HANDLE; }
  if (r->tex_memory)   { vkFreeMemory      (r->device, r->tex_memory,  nullptr); r->tex_memory  = VK_NULL_HANDLE; }

  VkDeviceSize sz = (VkDeviceSize)w * h * 4;

  /* Staging buffer */
  VkBuffer       stg_buf; VkDeviceMemory stg_mem;
  create_buffer(r->device, r->physical_device, sz,
    VK_BUFFER_USAGE_TRANSFER_SRC_BIT,
    VK_MEMORY_PROPERTY_HOST_VISIBLE_BIT | VK_MEMORY_PROPERTY_HOST_COHERENT_BIT,
    &stg_buf, &stg_mem);

  void* dst; vkMapMemory(r->device, stg_mem, 0, sz, 0, &dst);
  memcpy(dst, pixels, sz);
  vkUnmapMemory(r->device, stg_mem);

  /* Device-local image */
  create_image(r->device, r->physical_device, w, h,
    VK_FORMAT_R8G8B8A8_UNORM,
    VK_IMAGE_USAGE_TRANSFER_DST_BIT | VK_IMAGE_USAGE_SAMPLED_BIT,
    &r->tex_image, &r->tex_memory);

  /* One-time command buffer */
  VkCommandBufferAllocateInfo cbai = { VK_STRUCTURE_TYPE_COMMAND_BUFFER_ALLOCATE_INFO };
  cbai.commandPool = r->command_pool;
  cbai.level = VK_COMMAND_BUFFER_LEVEL_PRIMARY;
  cbai.commandBufferCount = 1;
  VkCommandBuffer cmd;
  vkAllocateCommandBuffers(r->device, &cbai, &cmd);

  VkCommandBufferBeginInfo beg = { VK_STRUCTURE_TYPE_COMMAND_BUFFER_BEGIN_INFO };
  beg.flags = VK_COMMAND_BUFFER_USAGE_ONE_TIME_SUBMIT_BIT;
  vkBeginCommandBuffer(cmd, &beg);

  /* Undefined → TRANSFER_DST */
  VkImageMemoryBarrier bar = { VK_STRUCTURE_TYPE_IMAGE_MEMORY_BARRIER };
  bar.image = r->tex_image;
  bar.oldLayout = VK_IMAGE_LAYOUT_UNDEFINED;
  bar.newLayout = VK_IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL;
  bar.srcQueueFamilyIndex = VK_QUEUE_FAMILY_IGNORED;
  bar.dstQueueFamilyIndex = VK_QUEUE_FAMILY_IGNORED;
  bar.subresourceRange    = { VK_IMAGE_ASPECT_COLOR_BIT, 0,1,0,1 };
  bar.srcAccessMask = 0;
  bar.dstAccessMask = VK_ACCESS_TRANSFER_WRITE_BIT;
  vkCmdPipelineBarrier(cmd,
    VK_PIPELINE_STAGE_TOP_OF_PIPE_BIT, VK_PIPELINE_STAGE_TRANSFER_BIT,
    0, 0,nullptr, 0,nullptr, 1,&bar);

  /* Copy */
  VkBufferImageCopy reg = {};
  reg.imageSubresource = { VK_IMAGE_ASPECT_COLOR_BIT, 0, 0, 1 };
  reg.imageExtent      = { w, h, 1 };
  vkCmdCopyBufferToImage(cmd, stg_buf, r->tex_image,
    VK_IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL, 1, &reg);

  /* TRANSFER_DST → SHADER_READ_ONLY */
  bar.oldLayout     = VK_IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL;
  bar.newLayout     = VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL;
  bar.srcAccessMask = VK_ACCESS_TRANSFER_WRITE_BIT;
  bar.dstAccessMask = VK_ACCESS_SHADER_READ_BIT;
  vkCmdPipelineBarrier(cmd,
    VK_PIPELINE_STAGE_TRANSFER_BIT, VK_PIPELINE_STAGE_FRAGMENT_SHADER_BIT,
    0, 0,nullptr, 0,nullptr, 1,&bar);

  vkEndCommandBuffer(cmd);
  VkSubmitInfo si = { VK_STRUCTURE_TYPE_SUBMIT_INFO };
  si.commandBufferCount = 1; si.pCommandBuffers = &cmd;
  vkQueueSubmit(r->graphics_queue, 1, &si, VK_NULL_HANDLE);
  vkQueueWaitIdle(r->graphics_queue);
  vkFreeCommandBuffers(r->device, r->command_pool, 1, &cmd);

  /* Cleanup staging */
  vkDestroyBuffer(r->device, stg_buf, nullptr);
  vkFreeMemory   (r->device, stg_mem, nullptr);

  /* Image view */
  VkImageViewCreateInfo ivci = { VK_STRUCTURE_TYPE_IMAGE_VIEW_CREATE_INFO };
  ivci.image    = r->tex_image;
  ivci.viewType = VK_IMAGE_VIEW_TYPE_2D;
  ivci.format   = VK_FORMAT_R8G8B8A8_UNORM;
  ivci.subresourceRange = { VK_IMAGE_ASPECT_COLOR_BIT, 0,1,0,1 };
  vkCreateImageView(r->device, &ivci, nullptr, &r->tex_view);

  /* Nearest-neighbor sampler for pixel-art look */
  VkSamplerCreateInfo sci = { VK_STRUCTURE_TYPE_SAMPLER_CREATE_INFO };
  sci.magFilter = VK_FILTER_NEAREST;
  sci.minFilter = VK_FILTER_NEAREST;
  sci.addressModeU = VK_SAMPLER_ADDRESS_MODE_CLAMP_TO_EDGE;
  sci.addressModeV = VK_SAMPLER_ADDRESS_MODE_CLAMP_TO_EDGE;
  sci.addressModeW = VK_SAMPLER_ADDRESS_MODE_CLAMP_TO_EDGE;
  vkCreateSampler(r->device, &sci, nullptr, &r->tex_sampler);

  /* Update descriptor set */
  VkDescriptorImageInfo dii = {};
  dii.imageLayout = VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL;
  dii.imageView   = r->tex_view;
  dii.sampler     = r->tex_sampler;
  VkWriteDescriptorSet wds = { VK_STRUCTURE_TYPE_WRITE_DESCRIPTOR_SET };
  wds.dstSet          = r->tex_set;
  wds.dstBinding      = 0;
  wds.descriptorType  = VK_DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER;
  wds.descriptorCount = 1;
  wds.pImageInfo      = &dii;
  vkUpdateDescriptorSets(r->device, 1, &wds, 0, nullptr);

  return VK_SUCCESS;
}

/* ---- impl ---------------------------------------------------------------- */
extern "C" {

#if !defined(__ANDROID__)
int32_t vkb_renderer3d_create(void*          glfw_window,
                               const char*    vert_path,
                               const char*    frag_path,
                               VkbRenderer3D* out)
{
  if (!glfw_window || !out) return VKB_ERROR_INVALID_ARG;
  auto* r = new VkbRenderer3D_T();
  r->prefer_low_latency = true; // desktop: try MAILBOX
  GLFWwindow* glfw = (GLFWwindow*)glfw_window;

  /* Instance */
  {
    uint32_t n = 0;
    const char** exts = glfwGetRequiredInstanceExtensions(&n);
    std::vector<const char*> ext_list(exts, exts + n);
#if defined(__APPLE__)
    ext_list.push_back(VK_KHR_PORTABILITY_ENUMERATION_EXTENSION_NAME);
    ext_list.push_back(VK_KHR_GET_PHYSICAL_DEVICE_PROPERTIES_2_EXTENSION_NAME);
#endif
    VkApplicationInfo ai = { VK_STRUCTURE_TYPE_APPLICATION_INFO };
    ai.pApplicationName = "dart_vulkan_3d";
    ai.apiVersion       = VK_API_VERSION_1_1;
    VkInstanceCreateInfo ci = { VK_STRUCTURE_TYPE_INSTANCE_CREATE_INFO };
    ci.pApplicationInfo        = &ai;
    ci.enabledExtensionCount   = (uint32_t)ext_list.size();
    ci.ppEnabledExtensionNames = ext_list.data();
#if defined(__APPLE__)
    ci.flags = VK_INSTANCE_CREATE_ENUMERATE_PORTABILITY_BIT_KHR;
#endif
    if (vkCreateInstance(&ci, nullptr, &r->instance) != VK_SUCCESS) {
      delete r; return VKB_ERROR_INIT;
    }
  }

  /* Surface */
  if (glfwCreateWindowSurface(r->instance, glfw, nullptr, &r->surface) != VK_SUCCESS) {
    vkDestroyInstance(r->instance, nullptr); delete r; return VKB_ERROR_SURFACE;
  }

  /* Physical device — prefer discrete */
  {
    uint32_t n = 0;
    vkEnumeratePhysicalDevices(r->instance, &n, nullptr);
    if (!n) { delete r; return VKB_ERROR_NO_DEVICE; }
    std::vector<VkPhysicalDevice> devs(n);
    vkEnumeratePhysicalDevices(r->instance, &n, devs.data());
    r->physical_device = devs[0];
    for (auto d : devs) {
      VkPhysicalDeviceProperties p;
      vkGetPhysicalDeviceProperties(d, &p);
      if (p.deviceType == VK_PHYSICAL_DEVICE_TYPE_DISCRETE_GPU)
        { r->physical_device = d; break; }
    }
  }

  /* Queue families */
  {
    uint32_t n = 0;
    vkGetPhysicalDeviceQueueFamilyProperties(r->physical_device, &n, nullptr);
    std::vector<VkQueueFamilyProperties> qf(n);
    vkGetPhysicalDeviceQueueFamilyProperties(r->physical_device, &n, qf.data());
    for (uint32_t i = 0; i < n; ++i) {
      if ((qf[i].queueFlags & VK_QUEUE_GRAPHICS_BIT) && r->gfx_family == UINT32_MAX)
        r->gfx_family = i;
      VkBool32 ok = VK_FALSE;
      vkGetPhysicalDeviceSurfaceSupportKHR(r->physical_device, i, r->surface, &ok);
      if (ok && r->prs_family == UINT32_MAX) r->prs_family = i;
    }
    if (r->gfx_family == UINT32_MAX) { delete r; return VKB_ERROR_NO_DEVICE; }
  }

  /* Logical device */
  {
    float prio = 1.0f;
    std::vector<VkDeviceQueueCreateInfo> qcis;
    for (uint32_t fam : { r->gfx_family, r->prs_family }) {
      bool dup = false;
      for (auto& q : qcis) if (q.queueFamilyIndex == fam) { dup = true; break; }
      if (dup) continue;
      VkDeviceQueueCreateInfo qci = { VK_STRUCTURE_TYPE_DEVICE_QUEUE_CREATE_INFO };
      qci.queueFamilyIndex = fam; qci.queueCount = 1; qci.pQueuePriorities = &prio;
      qcis.push_back(qci);
    }
    const char* dev_exts[] = {
      VK_KHR_SWAPCHAIN_EXTENSION_NAME,
#if defined(__APPLE__)
      "VK_KHR_portability_subset",
#endif
    };
    VkPhysicalDeviceFeatures features = {};
    features.fillModeNonSolid = VK_TRUE; /* optional, for wireframe */
    VkDeviceCreateInfo dci = { VK_STRUCTURE_TYPE_DEVICE_CREATE_INFO };
    dci.pQueueCreateInfos        = qcis.data();
    dci.queueCreateInfoCount     = (uint32_t)qcis.size();
    dci.enabledExtensionCount    = sizeof(dev_exts)/sizeof(*dev_exts);
    dci.ppEnabledExtensionNames  = dev_exts;
    dci.pEnabledFeatures         = &features;
    if (vkCreateDevice(r->physical_device, &dci, nullptr, &r->device) != VK_SUCCESS) {
      delete r; return VKB_ERROR_INIT;
    }
    vkGetDeviceQueue(r->device, r->gfx_family, 0, &r->graphics_queue);
    vkGetDeviceQueue(r->device, r->prs_family, 0, &r->present_queue);
  }

  /* Initial window size */
  int w = 0, h = 0;
  glfwGetFramebufferSize(glfw, &w, &h);

  int32_t rc = build_swapchain(r, w, h);
  if (rc) { delete r; return rc; }

  rc = build_pipeline(r, vert_path, frag_path);
  if (rc) { tear_swapchain(r); delete r; return rc; }

  rc = finish_renderer_init(r);
  if (rc) { delete r; return rc; }

  /* ImGui initialization */
  r->glfw_window = glfw;
  {
    VkDescriptorPoolSize ps = { VK_DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER, 16 };
    VkDescriptorPoolCreateInfo pci = { VK_STRUCTURE_TYPE_DESCRIPTOR_POOL_CREATE_INFO };
    pci.flags = VK_DESCRIPTOR_POOL_CREATE_FREE_DESCRIPTOR_SET_BIT;
    pci.maxSets = 16; pci.poolSizeCount = 1; pci.pPoolSizes = &ps;
    vkCreateDescriptorPool(r->device, &pci, nullptr, &r->imgui_pool);
  }
  IMGUI_CHECKVERSION();
  ImGui::CreateContext();
  ImGui::StyleColorsDark();
  auto& st = ImGui::GetStyle();
  st.WindowRounding  = 5.0f; st.FrameRounding  = 3.0f;
  st.WindowBorderSize = 1.0f; st.Alpha          = 0.96f;
  /* tweak palette to a dark-editor feel */
  auto* c = st.Colors;
  c[ImGuiCol_WindowBg]     = {0.10f,0.10f,0.12f,0.97f};
  c[ImGuiCol_Header]       = {0.20f,0.40f,0.70f,0.70f};
  c[ImGuiCol_HeaderHovered]= {0.26f,0.50f,0.90f,0.80f};
  c[ImGuiCol_HeaderActive] = {0.26f,0.53f,1.00f,1.00f};
  c[ImGuiCol_FrameBg]      = {0.16f,0.16f,0.20f,1.00f};
  c[ImGuiCol_Button]       = {0.22f,0.40f,0.65f,1.00f};
  c[ImGuiCol_ButtonHovered]= {0.30f,0.52f,0.82f,1.00f};
  c[ImGuiCol_TitleBg]      = {0.08f,0.08f,0.10f,1.00f};
  c[ImGuiCol_TitleBgActive]= {0.14f,0.27f,0.50f,1.00f};
  c[ImGuiCol_Tab]          = {0.14f,0.22f,0.36f,1.00f};
  c[ImGuiCol_TabActive]    = {0.22f,0.40f,0.70f,1.00f};

  ImGui_ImplGlfw_InitForVulkan(glfw, true);
  ImGui_ImplVulkan_InitInfo ii = {};
  ii.Instance = r->instance; ii.PhysicalDevice = r->physical_device;
  ii.Device   = r->device;   ii.QueueFamily    = r->gfx_family;
  ii.Queue    = r->graphics_queue; ii.DescriptorPool = r->imgui_pool;
  ii.RenderPass    = r->render_pass;
  ii.MinImageCount = (uint32_t)r->sc_images.size();
  ii.ImageCount    = (uint32_t)r->sc_images.size();
  ii.MSAASamples   = VK_SAMPLE_COUNT_1_BIT;
  ImGui_ImplVulkan_Init(&ii);
  r->imgui_ready = true;

  *out = r;
  return VKB_SUCCESS;
}
#endif /* !defined(__ANDROID__) */

void vkb_renderer3d_destroy(VkbRenderer3D r) {
  if (!r) return;
  vkDeviceWaitIdle(r->device);
#if !defined(__ANDROID__)
  if (r->imgui_ready) {
    ImGui_ImplVulkan_Shutdown();
    ImGui_ImplGlfw_Shutdown();
    ImGui::DestroyContext();
    r->imgui_ready = false;
  }
#endif
  if (r->imgui_pool != VK_NULL_HANDLE)
    vkDestroyDescriptorPool(r->device, r->imgui_pool, nullptr);
  vkDestroyFence(r->device,     r->in_flight_fence, nullptr);
  vkDestroySemaphore(r->device, r->render_finished,  nullptr);
  vkDestroySemaphore(r->device, r->image_available,  nullptr);
  if (!r->command_buffers.empty())
    vkFreeCommandBuffers(r->device, r->command_pool,
                         (uint32_t)r->command_buffers.size(),
                         r->command_buffers.data());
  vkDestroyCommandPool(r->device, r->command_pool, nullptr);
  if (r->vertex_mapped) vkUnmapMemory(r->device, r->vertex_memory);
  if (r->index_mapped)  vkUnmapMemory(r->device, r->index_memory);
  if (r->instance_mapped) vkUnmapMemory(r->device, r->instance_memory);
  vkDestroyBuffer(r->device, r->vertex_buffer, nullptr);
  vkFreeMemory(r->device,    r->vertex_memory,  nullptr);
  vkDestroyBuffer(r->device, r->index_buffer,  nullptr);
  vkFreeMemory(r->device,    r->index_memory,   nullptr);
  vkDestroyBuffer(r->device, r->instance_buffer, nullptr);
  vkFreeMemory(r->device,    r->instance_memory, nullptr);
  if (r->tex_sampler)  vkDestroySampler  (r->device, r->tex_sampler, nullptr);
  if (r->tex_view)     vkDestroyImageView(r->device, r->tex_view,    nullptr);
  if (r->tex_image)    vkDestroyImage    (r->device, r->tex_image,   nullptr);
  if (r->tex_memory)   vkFreeMemory      (r->device, r->tex_memory,  nullptr);
  if (r->tex_pool)     vkDestroyDescriptorPool   (r->device, r->tex_pool,    nullptr);
  if (r->desc_layout)  vkDestroyDescriptorSetLayout(r->device, r->desc_layout, nullptr);
  vkDestroyPipeline(r->device,       r->pipeline,        nullptr);
  vkDestroyPipelineLayout(r->device, r->pipeline_layout, nullptr);
  tear_swapchain(r);
  if (r->is_offscreen) {
    if (r->off_view)   vkDestroyImageView(r->device, r->off_view,   nullptr);
    if (r->off_image)  vkDestroyImage    (r->device, r->off_image,  nullptr);
    if (r->off_memory) vkFreeMemory      (r->device, r->off_memory, nullptr);
    for (int i = 0; i < 2; ++i) {
      if (r->readback_mapped[i]) vkUnmapMemory(r->device, r->readback_mem[i]);
      if (r->readback_buf[i])    vkDestroyBuffer(r->device, r->readback_buf[i], nullptr);
      if (r->readback_mem[i])    vkFreeMemory   (r->device, r->readback_mem[i], nullptr);
    }
  }
  vkDestroyDevice(r->device, nullptr);
  if (r->surface != VK_NULL_HANDLE)
    vkDestroySurfaceKHR(r->instance, r->surface, nullptr);
  vkDestroyInstance(r->instance, nullptr);
  delete r;
}

int32_t vkb_renderer3d_begin_frame(VkbRenderer3D r) {
  if (!r) return VKB_ERROR_INVALID_ARG;

  if (r->is_offscreen) {
    vkWaitForFences(r->device, 1, &r->in_flight_fence, VK_TRUE, UINT64_MAX);
    vkResetFences  (r->device, 1, &r->in_flight_fence);
    r->current_image = 0;

    VkCommandBuffer cmd = r->command_buffers[0];
    vkResetCommandBuffer(cmd, 0);
    VkCommandBufferBeginInfo begin = { VK_STRUCTURE_TYPE_COMMAND_BUFFER_BEGIN_INFO };
    begin.flags = VK_COMMAND_BUFFER_USAGE_ONE_TIME_SUBMIT_BIT;
    vkBeginCommandBuffer(cmd, &begin);

    VkClearValue clears[2];
    clears[0].color        = { {0.02f, 0.02f, 0.05f, 1.0f} };
    clears[1].depthStencil = { 1.0f, 0 };
    VkRenderPassBeginInfo rpbi = { VK_STRUCTURE_TYPE_RENDER_PASS_BEGIN_INFO };
    rpbi.renderPass        = r->render_pass;
    rpbi.framebuffer       = r->framebuffers[0];
    rpbi.renderArea.extent = r->sc_extent;
    rpbi.clearValueCount   = 2;
    rpbi.pClearValues      = clears;
    vkCmdBeginRenderPass(cmd, &rpbi, VK_SUBPASS_CONTENTS_INLINE);
    vkCmdBindPipeline(cmd, VK_PIPELINE_BIND_POINT_GRAPHICS, r->pipeline);

    VkViewport vp = {};
    vp.x = 0.0f; vp.y = (float)r->sc_extent.height;
    vp.width = (float)r->sc_extent.width; vp.height = -(float)r->sc_extent.height;
    vp.minDepth = 0.0f; vp.maxDepth = 1.0f;
    vkCmdSetViewport(cmd, 0, 1, &vp);
    VkRect2D sc = { {0,0}, r->sc_extent };
    vkCmdSetScissor(cmd, 0, 1, &sc);

    r->ring_vertex_offset = 0;
    r->ring_index_offset  = 0;
    r->ring_instance_offset = 1;
    r->in_frame = true;
    return VKB_SUCCESS;
  }

#ifdef __ANDROID__
  /* Android: acquire first so the display-release stall (up to one vsync)
   * overlaps with any remaining GPU work from the previous frame, then
   * check the fence (usually already signaled by the time acquire returns). */
  VkResult res = vkAcquireNextImageKHR(
      r->device, r->swapchain, UINT64_MAX,
      r->image_available, VK_NULL_HANDLE, &r->current_image);
  if (res == VK_ERROR_OUT_OF_DATE_KHR) return VKB_ERROR_SWAPCHAIN;
  vkWaitForFences(r->device, 1, &r->in_flight_fence, VK_TRUE, UINT64_MAX);
  vkResetFences(r->device, 1, &r->in_flight_fence);
#else
  vkWaitForFences(r->device, 1, &r->in_flight_fence, VK_TRUE, UINT64_MAX);
  vkResetFences(r->device, 1, &r->in_flight_fence);
  VkResult res = vkAcquireNextImageKHR(
      r->device, r->swapchain, UINT64_MAX,
      r->image_available, VK_NULL_HANDLE, &r->current_image);
  if (res == VK_ERROR_OUT_OF_DATE_KHR) return VKB_ERROR_SWAPCHAIN;
#endif

  VkCommandBuffer cmd = r->command_buffers[r->current_image];
  vkResetCommandBuffer(cmd, 0);

  VkCommandBufferBeginInfo begin = { VK_STRUCTURE_TYPE_COMMAND_BUFFER_BEGIN_INFO };
  begin.flags = VK_COMMAND_BUFFER_USAGE_ONE_TIME_SUBMIT_BIT;
  vkBeginCommandBuffer(cmd, &begin);

  VkClearValue clears[2];
  clears[0].color        = { {0.02f, 0.02f, 0.05f, 1.0f} };
  clears[1].depthStencil = { 1.0f, 0 };

  VkRenderPassBeginInfo rpbi = { VK_STRUCTURE_TYPE_RENDER_PASS_BEGIN_INFO };
  rpbi.renderPass        = r->render_pass;
  rpbi.framebuffer       = r->framebuffers[r->current_image];
  rpbi.renderArea.offset = {0, 0};
  rpbi.renderArea.extent = r->sc_extent;
  rpbi.clearValueCount   = 2;
  rpbi.pClearValues      = clears;
  vkCmdBeginRenderPass(cmd, &rpbi, VK_SUBPASS_CONTENTS_INLINE);
  vkCmdBindPipeline(cmd, VK_PIPELINE_BIND_POINT_GRAPHICS, r->pipeline);

  /* Negative height flips Vulkan's +Y-down NDC to match OpenGL-style
     matrices (+Y-up). Requires VK_KHR_maintenance1 (core in Vulkan 1.1). */
  VkViewport vp = {};
  vp.x        = 0.0f;
  vp.y        = (float)r->sc_extent.height;
  vp.width    = (float)r->sc_extent.width;
  vp.height   = -(float)r->sc_extent.height;
  vp.minDepth = 0.0f;
  vp.maxDepth = 1.0f;
  vkCmdSetViewport(cmd, 0, 1, &vp);
  VkRect2D sc = { {0,0}, r->sc_extent };
  vkCmdSetScissor(cmd, 0, 1, &sc);

  r->ring_vertex_offset = 0;
  r->ring_index_offset  = 0;
  r->ring_instance_offset = 1;
  r->in_frame = true;
#if !defined(__ANDROID__)
  if (r->imgui_ready) {
    ImGui_ImplVulkan_NewFrame();
    ImGui_ImplGlfw_NewFrame();
    ImGui::NewFrame();
    ImGuizmo::SetOrthographic(false);
    ImGuizmo::BeginFrame();
  }
#endif
  return VKB_SUCCESS;
}

int32_t vkb_renderer3d_draw_mesh(VkbRenderer3D        r,
                                  const VkbVertex3D*   vertices,
                                  uint32_t             vertex_count,
                                  const uint16_t*      indices,
                                  uint32_t             index_count,
                                  const VkbPushConst3D* push_const)
{
  if (!r || !vertices || !push_const) return VKB_ERROR_INVALID_ARG;
  if (!r->in_frame) return VKB_SUCCESS;
  if (vertex_count == 0 || vertex_count > MAX_VERTICES) return VKB_ERROR_INVALID_ARG;

  VkCommandBuffer cmd = r->command_buffers[r->current_image];
  if (r->ring_vertex_offset + vertex_count > MAX_VERTICES) {
    fprintf(stderr, "[VKB3D] vertex ring buffer overflow\n");
    return VKB_ERROR_INVALID_ARG;
  }

  VkbVertex3D* vdst = (VkbVertex3D*)r->vertex_mapped + r->ring_vertex_offset;
  memcpy(vdst, vertices, sizeof(VkbVertex3D) * vertex_count);

  if (r->tex_set != VK_NULL_HANDLE)
    vkCmdBindDescriptorSets(cmd, VK_PIPELINE_BIND_POINT_GRAPHICS,
                            r->pipeline_layout, 0, 1, &r->tex_set, 0, nullptr);

  vkCmdPushConstants(cmd, r->pipeline_layout,
                     VK_SHADER_STAGE_VERTEX_BIT, 0,
                     sizeof(VkbPushConst3D), push_const);

  VkBuffer vertex_buffers[2] = { r->vertex_buffer, r->instance_buffer };
  VkDeviceSize offsets[2] = {
    r->ring_vertex_offset * sizeof(VkbVertex3D),
    0
  };
  vkCmdBindVertexBuffers(cmd, 0, 2, vertex_buffers, offsets);

  if (indices && index_count > 0) {
    uint32_t clamped = std::min(index_count, MAX_INDICES - r->ring_index_offset);
    if (clamped == 0) return VKB_ERROR_INVALID_ARG;
    uint16_t* idst = (uint16_t*)r->index_mapped + r->ring_index_offset;
    memcpy(idst, indices, sizeof(uint16_t) * clamped);
    VkDeviceSize idx_byte_off = r->ring_index_offset * sizeof(uint16_t);
    vkCmdBindIndexBuffer(cmd, r->index_buffer, idx_byte_off, VK_INDEX_TYPE_UINT16);
    vkCmdDrawIndexed(cmd, clamped, 1, 0, 0, 0);
    r->ring_index_offset += clamped;
  } else {
    vkCmdDraw(cmd, vertex_count, 1, 0, 0);
  }

  r->ring_vertex_offset += vertex_count;
  return VKB_SUCCESS;
}

int32_t vkb_renderer3d_draw_mesh_instanced(
                                  VkbRenderer3D         r,
                                  const VkbVertex3D*    vertices,
                                  uint32_t              vertex_count,
                                  const uint16_t*       indices,
                                  uint32_t              index_count,
                                  const VkbPushConst3D* push_const,
                                  const VkbInstance3D*  instances,
                                  uint32_t              instance_count)
{
  if (!r || !vertices || !push_const || !instances) return VKB_ERROR_INVALID_ARG;
  if (!r->in_frame) return VKB_SUCCESS;
  if (vertex_count == 0 || vertex_count > MAX_VERTICES ||
      instance_count == 0 || instance_count > MAX_INSTANCES) {
    return VKB_ERROR_INVALID_ARG;
  }

  VkCommandBuffer cmd = r->command_buffers[r->current_image];
  if (r->ring_vertex_offset + vertex_count > MAX_VERTICES ||
      r->ring_instance_offset + instance_count > MAX_INSTANCES + 1) {
    fprintf(stderr, "[VKB3D] draw ring buffer overflow\n");
    return VKB_ERROR_INVALID_ARG;
  }

  VkbVertex3D* vdst = (VkbVertex3D*)r->vertex_mapped + r->ring_vertex_offset;
  memcpy(vdst, vertices, sizeof(VkbVertex3D) * vertex_count);
  VkbInstance3D* instance_dst =
      (VkbInstance3D*)r->instance_mapped + r->ring_instance_offset;
  memcpy(instance_dst, instances, sizeof(VkbInstance3D) * instance_count);

  if (r->tex_set != VK_NULL_HANDLE)
    vkCmdBindDescriptorSets(cmd, VK_PIPELINE_BIND_POINT_GRAPHICS,
                            r->pipeline_layout, 0, 1, &r->tex_set, 0, nullptr);

  vkCmdPushConstants(cmd, r->pipeline_layout,
                     VK_SHADER_STAGE_VERTEX_BIT, 0,
                     sizeof(VkbPushConst3D), push_const);

  VkBuffer vertex_buffers[2] = { r->vertex_buffer, r->instance_buffer };
  VkDeviceSize offsets[2] = {
    r->ring_vertex_offset * sizeof(VkbVertex3D),
    r->ring_instance_offset * sizeof(VkbInstance3D)
  };
  vkCmdBindVertexBuffers(cmd, 0, 2, vertex_buffers, offsets);

  if (indices && index_count > 0) {
    uint32_t clamped = std::min(index_count, MAX_INDICES - r->ring_index_offset);
    if (clamped == 0) return VKB_ERROR_INVALID_ARG;
    uint16_t* idst = (uint16_t*)r->index_mapped + r->ring_index_offset;
    memcpy(idst, indices, sizeof(uint16_t) * clamped);
    VkDeviceSize idx_byte_off = r->ring_index_offset * sizeof(uint16_t);
    vkCmdBindIndexBuffer(cmd, r->index_buffer, idx_byte_off, VK_INDEX_TYPE_UINT16);
    vkCmdDrawIndexed(cmd, clamped, instance_count, 0, 0, 0);
    r->ring_index_offset += clamped;
  } else {
    vkCmdDraw(cmd, vertex_count, instance_count, 0, 0);
  }

  r->ring_vertex_offset += vertex_count;
  r->ring_instance_offset += instance_count;
  return VKB_SUCCESS;
}

int32_t vkb_renderer3d_end_frame(VkbRenderer3D r) {
  if (!r) return VKB_ERROR_INVALID_ARG;
  if (!r->in_frame) return VKB_SUCCESS;
  r->in_frame = false;

  if (r->is_offscreen) {
    VkCommandBuffer cmd = r->command_buffers[0];
    vkCmdEndRenderPass(cmd);

    /* Render pass leaves color image in TRANSFER_SRC_OPTIMAL.
     * Insert a barrier so the transfer read sees the attachment write. */
    VkImageMemoryBarrier imgBar = { VK_STRUCTURE_TYPE_IMAGE_MEMORY_BARRIER };
    imgBar.srcAccessMask       = VK_ACCESS_COLOR_ATTACHMENT_WRITE_BIT;
    imgBar.dstAccessMask       = VK_ACCESS_TRANSFER_READ_BIT;
    imgBar.oldLayout           = VK_IMAGE_LAYOUT_TRANSFER_SRC_OPTIMAL;
    imgBar.newLayout           = VK_IMAGE_LAYOUT_TRANSFER_SRC_OPTIMAL;
    imgBar.srcQueueFamilyIndex = VK_QUEUE_FAMILY_IGNORED;
    imgBar.dstQueueFamilyIndex = VK_QUEUE_FAMILY_IGNORED;
    imgBar.image               = r->off_image;
    imgBar.subresourceRange    = { VK_IMAGE_ASPECT_COLOR_BIT, 0,1,0,1 };
    vkCmdPipelineBarrier(cmd,
        VK_PIPELINE_STAGE_COLOR_ATTACHMENT_OUTPUT_BIT,
        VK_PIPELINE_STAGE_TRANSFER_BIT,
        0, 0,nullptr, 0,nullptr, 1,&imgBar);

    const uint32_t widx = r->readback_write_idx;
    VkBufferImageCopy reg = {};
    reg.imageSubresource.aspectMask = VK_IMAGE_ASPECT_COLOR_BIT;
    reg.imageSubresource.layerCount = 1;
    reg.imageExtent = { r->off_width, r->off_height, 1 };
    vkCmdCopyImageToBuffer(cmd, r->off_image, VK_IMAGE_LAYOUT_TRANSFER_SRC_OPTIMAL,
                           r->readback_buf[widx], 1, &reg);

    VkBufferMemoryBarrier bufBar = { VK_STRUCTURE_TYPE_BUFFER_MEMORY_BARRIER };
    bufBar.srcAccessMask       = VK_ACCESS_TRANSFER_WRITE_BIT;
    bufBar.dstAccessMask       = VK_ACCESS_HOST_READ_BIT;
    bufBar.srcQueueFamilyIndex = VK_QUEUE_FAMILY_IGNORED;
    bufBar.dstQueueFamilyIndex = VK_QUEUE_FAMILY_IGNORED;
    bufBar.buffer              = r->readback_buf[widx];
    bufBar.size                = VK_WHOLE_SIZE;
    vkCmdPipelineBarrier(cmd,
        VK_PIPELINE_STAGE_TRANSFER_BIT, VK_PIPELINE_STAGE_HOST_BIT,
        0, 0,nullptr, 1,&bufBar, 0,nullptr);

    vkEndCommandBuffer(cmd);
    VkSubmitInfo si = { VK_STRUCTURE_TYPE_SUBMIT_INFO };
    si.commandBufferCount = 1; si.pCommandBuffers = &cmd;
    /* Submit and return immediately — do NOT wait here so Dart's main isolate
     * is not stalled.  begin_frame on the next iteration waits for this fence
     * before touching the command buffer or reading pixels.                    */
    vkQueueSubmit(r->graphics_queue, 1, &si, r->in_flight_fence);
    r->readback_write_idx ^= 1u; // flip for next frame
    return VKB_SUCCESS;
  }

  VkCommandBuffer cmd = r->command_buffers[r->current_image];
#if !defined(__ANDROID__)
  if (r->imgui_ready) {
    ImGui::Render();
    ImGui_ImplVulkan_RenderDrawData(ImGui::GetDrawData(), cmd);
  }
#endif
  vkCmdEndRenderPass(cmd);
  vkEndCommandBuffer(cmd);

  VkPipelineStageFlags wait_stage = VK_PIPELINE_STAGE_COLOR_ATTACHMENT_OUTPUT_BIT;
  VkSubmitInfo si = { VK_STRUCTURE_TYPE_SUBMIT_INFO };
  si.waitSemaphoreCount   = 1;
  si.pWaitSemaphores      = &r->image_available;
  si.pWaitDstStageMask    = &wait_stage;
  si.commandBufferCount   = 1;
  si.pCommandBuffers      = &cmd;
  si.signalSemaphoreCount = 1;
  si.pSignalSemaphores    = &r->render_finished;
  vkQueueSubmit(r->graphics_queue, 1, &si, r->in_flight_fence);

  VkPresentInfoKHR pi = { VK_STRUCTURE_TYPE_PRESENT_INFO_KHR };
  pi.waitSemaphoreCount = 1;
  pi.pWaitSemaphores    = &r->render_finished;
  pi.swapchainCount     = 1;
  pi.pSwapchains        = &r->swapchain;
  pi.pImageIndices      = &r->current_image;
  VkResult res = vkQueuePresentKHR(r->present_queue, &pi);
  if (res == VK_ERROR_OUT_OF_DATE_KHR || res == VK_SUBOPTIMAL_KHR)
    return VKB_ERROR_SWAPCHAIN;
  return VKB_SUCCESS;
}

int32_t vkb_renderer3d_resize(VkbRenderer3D r, int32_t w, int32_t h) {
  if (!r || w <= 0 || h <= 0) return VKB_ERROR_INVALID_ARG;
  vkDeviceWaitIdle(r->device);
#if !defined(__ANDROID__)
  if (r->is_offscreen) {
    tear_offscreen_target(r);
    return build_offscreen_target(r, (uint32_t)w, (uint32_t)h);
  }
#endif
  tear_swapchain(r);
  int32_t rc = build_swapchain(r, w, h);
#if !defined(__ANDROID__)
  if (rc == VKB_SUCCESS && r->imgui_ready)
    ImGui_ImplVulkan_SetMinImageCount((uint32_t)r->sc_images.size());
#endif
  return rc;
}

int32_t vkb_renderer3d_upload_texture(VkbRenderer3D r,
                                       const uint8_t* pixels,
                                       int32_t width, int32_t height)
{
  if (!r || !pixels || width <= 0 || height <= 0) return VKB_ERROR_INVALID_ARG;
  vkDeviceWaitIdle(r->device);
  return upload_pixels(r, pixels, (uint32_t)width, (uint32_t)height) == VK_SUCCESS
    ? VKB_SUCCESS : VKB_ERROR_INIT;
}

} // extern "C"

/* ---- private helpers ----------------------------------------------------- */

static int32_t build_swapchain(VkbRenderer3D r, int32_t width, int32_t height) {
  VkSurfaceCapabilitiesKHR caps;
  vkGetPhysicalDeviceSurfaceCapabilitiesKHR(r->physical_device, r->surface, &caps);

  uint32_t fc = 0;
  vkGetPhysicalDeviceSurfaceFormatsKHR(r->physical_device, r->surface, &fc, nullptr);
  std::vector<VkSurfaceFormatKHR> fmts(fc);
  vkGetPhysicalDeviceSurfaceFormatsKHR(r->physical_device, r->surface, &fc, fmts.data());
  VkSurfaceFormatKHR fmt = fmts[0];
  for (auto& f : fmts)
    if (f.format == VK_FORMAT_B8G8R8A8_SRGB &&
        f.colorSpace == VK_COLOR_SPACE_SRGB_NONLINEAR_KHR) { fmt = f; break; }
  r->sc_format = fmt.format;

  if (caps.currentExtent.width != UINT32_MAX) {
    r->sc_extent = caps.currentExtent;
  } else {
    r->sc_extent.width  = std::max(caps.minImageExtent.width,
                           std::min(caps.maxImageExtent.width,  (uint32_t)width));
    r->sc_extent.height = std::max(caps.minImageExtent.height,
                           std::min(caps.maxImageExtent.height, (uint32_t)height));
  }

  /* On Android request two extra images so FIFO acquire never blocks the
   * Flutter UI thread waiting for the display to release a buffer.       */
#ifdef __ANDROID__
  uint32_t desired_count = caps.minImageCount + 2;
#else
  uint32_t desired_count = caps.minImageCount + 1;
#endif
  uint32_t img_count = (caps.maxImageCount > 0)
      ? std::min(desired_count, caps.maxImageCount)
      : desired_count;

  uint32_t families[2] = { r->gfx_family, r->prs_family };
  bool     same = (r->gfx_family == r->prs_family);

  /* Present mode: MAILBOX (non-blocking acquire) preferred everywhere when
   * prefer_low_latency is set. Fall back to FIFO_RELAXED (late frames present
   * immediately without waiting for the next vsync) then plain FIFO.     */
  VkPresentModeKHR present_mode = VK_PRESENT_MODE_FIFO_KHR;
  if (r->prefer_low_latency) {
    uint32_t pm_count = 0;
    vkGetPhysicalDeviceSurfacePresentModesKHR(r->physical_device, r->surface, &pm_count, nullptr);
    std::vector<VkPresentModeKHR> pmodes(pm_count);
    vkGetPhysicalDeviceSurfacePresentModesKHR(r->physical_device, r->surface, &pm_count, pmodes.data());
    bool has_mailbox = false, has_relaxed = false;
    for (auto m : pmodes) {
      if (m == VK_PRESENT_MODE_MAILBOX_KHR)       has_mailbox = true;
      if (m == VK_PRESENT_MODE_FIFO_RELAXED_KHR)  has_relaxed = true;
    }
    if      (has_mailbox) present_mode = VK_PRESENT_MODE_MAILBOX_KHR;
    else if (has_relaxed) present_mode = VK_PRESENT_MODE_FIFO_RELAXED_KHR;
  }

  /* compositeAlpha: OPAQUE is preferred; fall back to INHERIT if unsupported
   * (common on some Android devices).                                        */
  VkCompositeAlphaFlagBitsKHR composite_alpha = VK_COMPOSITE_ALPHA_OPAQUE_BIT_KHR;
  for (auto flag : { VK_COMPOSITE_ALPHA_OPAQUE_BIT_KHR,
                     VK_COMPOSITE_ALPHA_INHERIT_BIT_KHR,
                     VK_COMPOSITE_ALPHA_PRE_MULTIPLIED_BIT_KHR,
                     VK_COMPOSITE_ALPHA_POST_MULTIPLIED_BIT_KHR }) {
    if (caps.supportedCompositeAlpha & (uint32_t)flag) { composite_alpha = flag; break; }
  }

  VkSwapchainCreateInfoKHR sci = { VK_STRUCTURE_TYPE_SWAPCHAIN_CREATE_INFO_KHR };
  sci.surface          = r->surface;
  sci.minImageCount    = img_count;
  sci.imageFormat      = fmt.format;
  sci.imageColorSpace  = fmt.colorSpace;
  sci.imageExtent      = r->sc_extent;
  sci.imageArrayLayers = 1;
  sci.imageUsage       = VK_IMAGE_USAGE_COLOR_ATTACHMENT_BIT;
  sci.imageSharingMode = same ? VK_SHARING_MODE_EXCLUSIVE : VK_SHARING_MODE_CONCURRENT;
  if (!same) { sci.queueFamilyIndexCount = 2; sci.pQueueFamilyIndices = families; }
  sci.preTransform   = caps.currentTransform;
  sci.compositeAlpha = composite_alpha;
  sci.presentMode    = present_mode;
  sci.clipped        = VK_TRUE;

  if (vkCreateSwapchainKHR(r->device, &sci, nullptr, &r->swapchain) != VK_SUCCESS)
    return VKB_ERROR_SWAPCHAIN;

  uint32_t cnt = 0;
  vkGetSwapchainImagesKHR(r->device, r->swapchain, &cnt, nullptr);
  r->sc_images.resize(cnt);
  vkGetSwapchainImagesKHR(r->device, r->swapchain, &cnt, r->sc_images.data());

  r->sc_image_views.resize(cnt);
  for (uint32_t i = 0; i < cnt; ++i) {
    VkImageViewCreateInfo ivci = { VK_STRUCTURE_TYPE_IMAGE_VIEW_CREATE_INFO };
    ivci.image    = r->sc_images[i];
    ivci.viewType = VK_IMAGE_VIEW_TYPE_2D;
    ivci.format   = fmt.format;
    ivci.components = { VK_COMPONENT_SWIZZLE_IDENTITY, VK_COMPONENT_SWIZZLE_IDENTITY,
                        VK_COMPONENT_SWIZZLE_IDENTITY, VK_COMPONENT_SWIZZLE_IDENTITY };
    ivci.subresourceRange = { VK_IMAGE_ASPECT_COLOR_BIT, 0, 1, 0, 1 };
    vkCreateImageView(r->device, &ivci, nullptr, &r->sc_image_views[i]);
  }

  /* Depth image */
  create_image(r->device, r->physical_device,
               r->sc_extent.width, r->sc_extent.height,
               r->depth_format,
               VK_IMAGE_USAGE_DEPTH_STENCIL_ATTACHMENT_BIT,
               &r->depth_image, &r->depth_memory);
  {
    VkImageViewCreateInfo dvi = { VK_STRUCTURE_TYPE_IMAGE_VIEW_CREATE_INFO };
    dvi.image    = r->depth_image;
    dvi.viewType = VK_IMAGE_VIEW_TYPE_2D;
    dvi.format   = r->depth_format;
    dvi.subresourceRange = { VK_IMAGE_ASPECT_DEPTH_BIT, 0, 1, 0, 1 };
    vkCreateImageView(r->device, &dvi, nullptr, &r->depth_view);
  }

  /* Render pass (created once) */
  if (r->render_pass == VK_NULL_HANDLE) {
    VkAttachmentDescription atts[2] = {};
    /* colour */
    atts[0].format         = fmt.format;
    atts[0].samples        = VK_SAMPLE_COUNT_1_BIT;
    atts[0].loadOp         = VK_ATTACHMENT_LOAD_OP_CLEAR;
    atts[0].storeOp        = VK_ATTACHMENT_STORE_OP_STORE;
    atts[0].stencilLoadOp  = VK_ATTACHMENT_LOAD_OP_DONT_CARE;
    atts[0].stencilStoreOp = VK_ATTACHMENT_STORE_OP_DONT_CARE;
    atts[0].initialLayout  = VK_IMAGE_LAYOUT_UNDEFINED;
    atts[0].finalLayout    = VK_IMAGE_LAYOUT_PRESENT_SRC_KHR;
    /* depth */
    atts[1].format         = r->depth_format;
    atts[1].samples        = VK_SAMPLE_COUNT_1_BIT;
    atts[1].loadOp         = VK_ATTACHMENT_LOAD_OP_CLEAR;
    atts[1].storeOp        = VK_ATTACHMENT_STORE_OP_DONT_CARE;
    atts[1].stencilLoadOp  = VK_ATTACHMENT_LOAD_OP_DONT_CARE;
    atts[1].stencilStoreOp = VK_ATTACHMENT_STORE_OP_DONT_CARE;
    atts[1].initialLayout  = VK_IMAGE_LAYOUT_UNDEFINED;
    atts[1].finalLayout    = VK_IMAGE_LAYOUT_DEPTH_STENCIL_ATTACHMENT_OPTIMAL;

    VkAttachmentReference col_ref = { 0, VK_IMAGE_LAYOUT_COLOR_ATTACHMENT_OPTIMAL };
    VkAttachmentReference dep_ref = { 1, VK_IMAGE_LAYOUT_DEPTH_STENCIL_ATTACHMENT_OPTIMAL };
    VkSubpassDescription sp = {};
    sp.pipelineBindPoint       = VK_PIPELINE_BIND_POINT_GRAPHICS;
    sp.colorAttachmentCount    = 1;
    sp.pColorAttachments       = &col_ref;
    sp.pDepthStencilAttachment = &dep_ref;

    VkSubpassDependency dep = {};
    dep.srcSubpass    = VK_SUBPASS_EXTERNAL;
    dep.dstSubpass    = 0;
    dep.srcStageMask  = VK_PIPELINE_STAGE_COLOR_ATTACHMENT_OUTPUT_BIT |
                        VK_PIPELINE_STAGE_EARLY_FRAGMENT_TESTS_BIT;
    dep.srcAccessMask = 0;
    dep.dstStageMask  = VK_PIPELINE_STAGE_COLOR_ATTACHMENT_OUTPUT_BIT |
                        VK_PIPELINE_STAGE_EARLY_FRAGMENT_TESTS_BIT;
    dep.dstAccessMask = VK_ACCESS_COLOR_ATTACHMENT_WRITE_BIT |
                        VK_ACCESS_DEPTH_STENCIL_ATTACHMENT_WRITE_BIT;

    VkRenderPassCreateInfo rpci = { VK_STRUCTURE_TYPE_RENDER_PASS_CREATE_INFO };
    rpci.attachmentCount = 2;
    rpci.pAttachments    = atts;
    rpci.subpassCount    = 1;
    rpci.pSubpasses      = &sp;
    rpci.dependencyCount = 1;
    rpci.pDependencies   = &dep;
    vkCreateRenderPass(r->device, &rpci, nullptr, &r->render_pass);
  }

  /* Framebuffers */
  r->framebuffers.resize(cnt);
  for (uint32_t i = 0; i < cnt; ++i) {
    VkImageView fb_atts[2] = { r->sc_image_views[i], r->depth_view };
    VkFramebufferCreateInfo fci = { VK_STRUCTURE_TYPE_FRAMEBUFFER_CREATE_INFO };
    fci.renderPass      = r->render_pass;
    fci.attachmentCount = 2;
    fci.pAttachments    = fb_atts;
    fci.width           = r->sc_extent.width;
    fci.height          = r->sc_extent.height;
    fci.layers          = 1;
    vkCreateFramebuffer(r->device, &fci, nullptr, &r->framebuffers[i]);
  }

  return VKB_SUCCESS;
}

static void tear_swapchain(VkbRenderer3D r) {
  for (auto fb : r->framebuffers)    vkDestroyFramebuffer(r->device, fb, nullptr);
  r->framebuffers.clear();
  if (r->depth_view)   vkDestroyImageView(r->device,  r->depth_view,   nullptr);
  if (r->depth_image)  vkDestroyImage(r->device,      r->depth_image,  nullptr);
  if (r->depth_memory) vkFreeMemory(r->device,         r->depth_memory, nullptr);
  r->depth_view = VK_NULL_HANDLE;
  r->depth_image = VK_NULL_HANDLE;
  r->depth_memory = VK_NULL_HANDLE;
  for (auto iv : r->sc_image_views)  vkDestroyImageView(r->device, iv, nullptr);
  r->sc_image_views.clear();
  r->sc_images.clear();
  if (r->swapchain) { vkDestroySwapchainKHR(r->device, r->swapchain, nullptr); r->swapchain = VK_NULL_HANDLE; }
}

static void tear_offscreen_target(VkbRenderer3D r) {
  for (auto fb : r->framebuffers) vkDestroyFramebuffer(r->device, fb, nullptr);
  r->framebuffers.clear();
  if (r->off_view)   { vkDestroyImageView(r->device, r->off_view,   nullptr); r->off_view   = VK_NULL_HANDLE; }
  if (r->off_image)  { vkDestroyImage    (r->device, r->off_image,  nullptr); r->off_image  = VK_NULL_HANDLE; }
  if (r->off_memory) { vkFreeMemory      (r->device, r->off_memory, nullptr); r->off_memory = VK_NULL_HANDLE; }
  if (r->depth_view)   { vkDestroyImageView(r->device, r->depth_view,   nullptr); r->depth_view   = VK_NULL_HANDLE; }
  if (r->depth_image)  { vkDestroyImage    (r->device, r->depth_image,  nullptr); r->depth_image  = VK_NULL_HANDLE; }
  if (r->depth_memory) { vkFreeMemory      (r->device, r->depth_memory, nullptr); r->depth_memory = VK_NULL_HANDLE; }
  r->sc_images.clear();
  for (int i = 0; i < 2; ++i) {
    if (r->readback_mapped[i]) { vkUnmapMemory(r->device, r->readback_mem[i]); r->readback_mapped[i] = nullptr; }
    if (r->readback_buf[i])    { vkDestroyBuffer(r->device, r->readback_buf[i], nullptr); r->readback_buf[i]  = VK_NULL_HANDLE; }
    if (r->readback_mem[i])    { vkFreeMemory   (r->device, r->readback_mem[i], nullptr); r->readback_mem[i]  = VK_NULL_HANDLE; }
  }
  r->readback_write_idx = 0;
}

static VkShaderModule load_shader(VkDevice dev, const char* path) {
  auto code = read_spv(path);
  if (code.empty()) return VK_NULL_HANDLE;
  VkShaderModuleCreateInfo ci = { VK_STRUCTURE_TYPE_SHADER_MODULE_CREATE_INFO };
  ci.codeSize = code.size();
  ci.pCode    = (uint32_t*)code.data();
  VkShaderModule m = VK_NULL_HANDLE;
  vkCreateShaderModule(dev, &ci, nullptr, &m);
  return m;
}

static int32_t build_pipeline(VkbRenderer3D r, const char* vp, const char* fp) {
  VkShaderModule vm = load_shader(r->device, vp);
  VkShaderModule fm = load_shader(r->device, fp);
  if (!vm || !fm) {
    if (vm) vkDestroyShaderModule(r->device, vm, nullptr);
    if (fm) vkDestroyShaderModule(r->device, fm, nullptr);
    return VKB_ERROR_IO;
  }

  VkPipelineShaderStageCreateInfo stages[2] = {};
  stages[0] = { VK_STRUCTURE_TYPE_PIPELINE_SHADER_STAGE_CREATE_INFO };
  stages[0].stage  = VK_SHADER_STAGE_VERTEX_BIT;
  stages[0].module = vm; stages[0].pName = "main";
  stages[1] = { VK_STRUCTURE_TYPE_PIPELINE_SHADER_STAGE_CREATE_INFO };
  stages[1].stage  = VK_SHADER_STAGE_FRAGMENT_BIT;
  stages[1].module = fm; stages[1].pName = "main";

  /* VkbVertex3D layout: pos(3) normal(3) color(4) uv(2) = 12 floats = 48 bytes */
  VkVertexInputBindingDescription bindings[2] = {};
  bindings[0].binding = 0;
  bindings[0].stride = sizeof(VkbVertex3D);
  bindings[0].inputRate = VK_VERTEX_INPUT_RATE_VERTEX;
  bindings[1].binding = 1;
  bindings[1].stride = sizeof(VkbInstance3D);
  bindings[1].inputRate = VK_VERTEX_INPUT_RATE_INSTANCE;

  VkVertexInputAttributeDescription attrs[8] = {};
  attrs[0] = { 0, 0, VK_FORMAT_R32G32B32_SFLOAT,    offsetof(VkbVertex3D, x)  };
  attrs[1] = { 1, 0, VK_FORMAT_R32G32B32_SFLOAT,    offsetof(VkbVertex3D, nx) };
  attrs[2] = { 2, 0, VK_FORMAT_R32G32B32A32_SFLOAT, offsetof(VkbVertex3D, r)  };
  attrs[3] = { 3, 0, VK_FORMAT_R32G32_SFLOAT,       offsetof(VkbVertex3D, u)  };
  for (uint32_t i = 0; i < 4; ++i) {
    attrs[4 + i] = {
      4 + i, 1, VK_FORMAT_R32G32B32A32_SFLOAT,
      static_cast<uint32_t>(sizeof(float) * 4 * i)
    };
  }

  VkPipelineVertexInputStateCreateInfo vi = {
    VK_STRUCTURE_TYPE_PIPELINE_VERTEX_INPUT_STATE_CREATE_INFO };
  vi.vertexBindingDescriptionCount   = 2;
  vi.pVertexBindingDescriptions      = bindings;
  vi.vertexAttributeDescriptionCount = 8;
  vi.pVertexAttributeDescriptions    = attrs;

  VkPipelineInputAssemblyStateCreateInfo ia = {
    VK_STRUCTURE_TYPE_PIPELINE_INPUT_ASSEMBLY_STATE_CREATE_INFO };
  ia.topology = VK_PRIMITIVE_TOPOLOGY_TRIANGLE_LIST;

  VkPipelineViewportStateCreateInfo vps = {
    VK_STRUCTURE_TYPE_PIPELINE_VIEWPORT_STATE_CREATE_INFO };
  vps.viewportCount = 1; vps.scissorCount = 1;

  VkPipelineRasterizationStateCreateInfo rast = {
    VK_STRUCTURE_TYPE_PIPELINE_RASTERIZATION_STATE_CREATE_INFO };
  rast.polygonMode = VK_POLYGON_MODE_FILL;
  rast.cullMode    = VK_CULL_MODE_BACK_BIT;
  rast.frontFace   = VK_FRONT_FACE_COUNTER_CLOCKWISE;
  rast.lineWidth   = 1.0f;

  VkPipelineMultisampleStateCreateInfo ms = {
    VK_STRUCTURE_TYPE_PIPELINE_MULTISAMPLE_STATE_CREATE_INFO };
  ms.rasterizationSamples = VK_SAMPLE_COUNT_1_BIT;

  VkPipelineDepthStencilStateCreateInfo ds = {
    VK_STRUCTURE_TYPE_PIPELINE_DEPTH_STENCIL_STATE_CREATE_INFO };
  ds.depthTestEnable  = VK_TRUE;
  ds.depthWriteEnable = VK_TRUE;
  ds.depthCompareOp   = VK_COMPARE_OP_LESS;

  VkPipelineColorBlendAttachmentState batt = {};
  batt.blendEnable    = VK_FALSE;
  batt.colorWriteMask = VK_COLOR_COMPONENT_R_BIT | VK_COLOR_COMPONENT_G_BIT
                      | VK_COLOR_COMPONENT_B_BIT | VK_COLOR_COMPONENT_A_BIT;
  VkPipelineColorBlendStateCreateInfo blend = {
    VK_STRUCTURE_TYPE_PIPELINE_COLOR_BLEND_STATE_CREATE_INFO };
  blend.attachmentCount = 1; blend.pAttachments = &batt;

  VkDynamicState dyn_states[] = { VK_DYNAMIC_STATE_VIEWPORT, VK_DYNAMIC_STATE_SCISSOR };
  VkPipelineDynamicStateCreateInfo dyn = {
    VK_STRUCTURE_TYPE_PIPELINE_DYNAMIC_STATE_CREATE_INFO };
  dyn.dynamicStateCount = 2; dyn.pDynamicStates = dyn_states;

  /* Push constant: MVP (64) + normal matrix (64) = 128 bytes */
  VkPushConstantRange pc = {};
  pc.stageFlags = VK_SHADER_STAGE_VERTEX_BIT;
  pc.size       = sizeof(VkbPushConst3D);

  /* Descriptor set layout: binding 0 = combined image sampler (fragment) */
  if (r->desc_layout == VK_NULL_HANDLE) {
    VkDescriptorSetLayoutBinding dslb = {};
    dslb.binding         = 0;
    dslb.descriptorType  = VK_DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER;
    dslb.descriptorCount = 1;
    dslb.stageFlags      = VK_SHADER_STAGE_FRAGMENT_BIT;
    VkDescriptorSetLayoutCreateInfo dslci = { VK_STRUCTURE_TYPE_DESCRIPTOR_SET_LAYOUT_CREATE_INFO };
    dslci.bindingCount = 1;
    dslci.pBindings    = &dslb;
    vkCreateDescriptorSetLayout(r->device, &dslci, nullptr, &r->desc_layout);
  }

  VkPipelineLayoutCreateInfo plci = {
    VK_STRUCTURE_TYPE_PIPELINE_LAYOUT_CREATE_INFO };
  plci.setLayoutCount         = 1;
  plci.pSetLayouts            = &r->desc_layout;
  plci.pushConstantRangeCount = 1;
  plci.pPushConstantRanges    = &pc;
  vkCreatePipelineLayout(r->device, &plci, nullptr, &r->pipeline_layout);

  VkGraphicsPipelineCreateInfo gpci = {
    VK_STRUCTURE_TYPE_GRAPHICS_PIPELINE_CREATE_INFO };
  gpci.stageCount          = 2;
  gpci.pStages             = stages;
  gpci.pVertexInputState   = &vi;
  gpci.pInputAssemblyState = &ia;
  gpci.pViewportState      = &vps;
  gpci.pRasterizationState = &rast;
  gpci.pMultisampleState   = &ms;
  gpci.pDepthStencilState  = &ds;
  gpci.pColorBlendState    = &blend;
  gpci.pDynamicState       = &dyn;
  gpci.layout              = r->pipeline_layout;
  gpci.renderPass          = r->render_pass;

  vkCreateGraphicsPipelines(r->device, VK_NULL_HANDLE, 1, &gpci, nullptr, &r->pipeline);
  vkDestroyShaderModule(r->device, vm, nullptr);
  vkDestroyShaderModule(r->device, fm, nullptr);
  return r->pipeline ? VKB_SUCCESS : VKB_ERROR_INIT;
}

static VkShaderModule load_shader_from_bytes(VkDevice dev,
                                              const void* data, uint32_t size) {
  VkShaderModuleCreateInfo ci = { VK_STRUCTURE_TYPE_SHADER_MODULE_CREATE_INFO };
  ci.codeSize = size;
  ci.pCode    = (const uint32_t*)data;
  VkShaderModule m = VK_NULL_HANDLE;
  vkCreateShaderModule(dev, &ci, nullptr, &m);
  return m;
}

static int32_t build_pipeline_from_bytes(VkbRenderer3D r,
    const void* vs, uint32_t vs_sz, const void* fs, uint32_t fs_sz) {
  VkShaderModule vm = load_shader_from_bytes(r->device, vs, vs_sz);
  VkShaderModule fm = load_shader_from_bytes(r->device, fs, fs_sz);
  if (!vm || !fm) {
    if (vm) vkDestroyShaderModule(r->device, vm, nullptr);
    if (fm) vkDestroyShaderModule(r->device, fm, nullptr);
    return VKB_ERROR_IO;
  }
  VkPipelineShaderStageCreateInfo stages[2] = {};
  stages[0] = { VK_STRUCTURE_TYPE_PIPELINE_SHADER_STAGE_CREATE_INFO };
  stages[0].stage  = VK_SHADER_STAGE_VERTEX_BIT;
  stages[0].module = vm; stages[0].pName = "main";
  stages[1] = { VK_STRUCTURE_TYPE_PIPELINE_SHADER_STAGE_CREATE_INFO };
  stages[1].stage  = VK_SHADER_STAGE_FRAGMENT_BIT;
  stages[1].module = fm; stages[1].pName = "main";

  VkVertexInputBindingDescription bindings[2] = {};
  bindings[0].binding = 0;
  bindings[0].stride = sizeof(VkbVertex3D);
  bindings[0].inputRate = VK_VERTEX_INPUT_RATE_VERTEX;
  bindings[1].binding = 1;
  bindings[1].stride = sizeof(VkbInstance3D);
  bindings[1].inputRate = VK_VERTEX_INPUT_RATE_INSTANCE;
  VkVertexInputAttributeDescription attrs[8] = {};
  attrs[0] = { 0, 0, VK_FORMAT_R32G32B32_SFLOAT,    offsetof(VkbVertex3D, x)  };
  attrs[1] = { 1, 0, VK_FORMAT_R32G32B32_SFLOAT,    offsetof(VkbVertex3D, nx) };
  attrs[2] = { 2, 0, VK_FORMAT_R32G32B32A32_SFLOAT, offsetof(VkbVertex3D, r)  };
  attrs[3] = { 3, 0, VK_FORMAT_R32G32_SFLOAT,       offsetof(VkbVertex3D, u)  };
  for (uint32_t i = 0; i < 4; ++i) {
    attrs[4 + i] = {
      4 + i, 1, VK_FORMAT_R32G32B32A32_SFLOAT,
      static_cast<uint32_t>(sizeof(float) * 4 * i)
    };
  }
  VkPipelineVertexInputStateCreateInfo vi = {
    VK_STRUCTURE_TYPE_PIPELINE_VERTEX_INPUT_STATE_CREATE_INFO };
  vi.vertexBindingDescriptionCount   = 2; vi.pVertexBindingDescriptions      = bindings;
  vi.vertexAttributeDescriptionCount = 8; vi.pVertexAttributeDescriptions    = attrs;
  VkPipelineInputAssemblyStateCreateInfo ia = {
    VK_STRUCTURE_TYPE_PIPELINE_INPUT_ASSEMBLY_STATE_CREATE_INFO };
  ia.topology = VK_PRIMITIVE_TOPOLOGY_TRIANGLE_LIST;
  VkPipelineViewportStateCreateInfo vps = {
    VK_STRUCTURE_TYPE_PIPELINE_VIEWPORT_STATE_CREATE_INFO };
  vps.viewportCount = 1; vps.scissorCount = 1;
  VkPipelineRasterizationStateCreateInfo rast = {
    VK_STRUCTURE_TYPE_PIPELINE_RASTERIZATION_STATE_CREATE_INFO };
  rast.polygonMode = VK_POLYGON_MODE_FILL; rast.cullMode = VK_CULL_MODE_BACK_BIT;
  rast.frontFace   = VK_FRONT_FACE_COUNTER_CLOCKWISE; rast.lineWidth = 1.0f;
  VkPipelineMultisampleStateCreateInfo ms = {
    VK_STRUCTURE_TYPE_PIPELINE_MULTISAMPLE_STATE_CREATE_INFO };
  ms.rasterizationSamples = VK_SAMPLE_COUNT_1_BIT;
  VkPipelineDepthStencilStateCreateInfo ds = {
    VK_STRUCTURE_TYPE_PIPELINE_DEPTH_STENCIL_STATE_CREATE_INFO };
  ds.depthTestEnable = VK_TRUE; ds.depthWriteEnable = VK_TRUE;
  ds.depthCompareOp  = VK_COMPARE_OP_LESS;
  VkPipelineColorBlendAttachmentState batt = {};
  batt.blendEnable    = VK_FALSE;
  batt.colorWriteMask = VK_COLOR_COMPONENT_R_BIT | VK_COLOR_COMPONENT_G_BIT
                      | VK_COLOR_COMPONENT_B_BIT | VK_COLOR_COMPONENT_A_BIT;
  VkPipelineColorBlendStateCreateInfo blend = {
    VK_STRUCTURE_TYPE_PIPELINE_COLOR_BLEND_STATE_CREATE_INFO };
  blend.attachmentCount = 1; blend.pAttachments = &batt;
  VkDynamicState dyn_states[] = { VK_DYNAMIC_STATE_VIEWPORT, VK_DYNAMIC_STATE_SCISSOR };
  VkPipelineDynamicStateCreateInfo dyn = {
    VK_STRUCTURE_TYPE_PIPELINE_DYNAMIC_STATE_CREATE_INFO };
  dyn.dynamicStateCount = 2; dyn.pDynamicStates = dyn_states;
  VkPushConstantRange pc = {};
  pc.stageFlags = VK_SHADER_STAGE_VERTEX_BIT; pc.size = sizeof(VkbPushConst3D);
  if (r->desc_layout == VK_NULL_HANDLE) {
    VkDescriptorSetLayoutBinding dslb = {};
    dslb.binding = 0; dslb.descriptorType = VK_DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER;
    dslb.descriptorCount = 1; dslb.stageFlags = VK_SHADER_STAGE_FRAGMENT_BIT;
    VkDescriptorSetLayoutCreateInfo dslci = { VK_STRUCTURE_TYPE_DESCRIPTOR_SET_LAYOUT_CREATE_INFO };
    dslci.bindingCount = 1; dslci.pBindings = &dslb;
    vkCreateDescriptorSetLayout(r->device, &dslci, nullptr, &r->desc_layout);
  }
  VkPipelineLayoutCreateInfo plci = { VK_STRUCTURE_TYPE_PIPELINE_LAYOUT_CREATE_INFO };
  plci.setLayoutCount = 1; plci.pSetLayouts = &r->desc_layout;
  plci.pushConstantRangeCount = 1; plci.pPushConstantRanges = &pc;
  vkCreatePipelineLayout(r->device, &plci, nullptr, &r->pipeline_layout);
  VkGraphicsPipelineCreateInfo gpci = { VK_STRUCTURE_TYPE_GRAPHICS_PIPELINE_CREATE_INFO };
  gpci.stageCount = 2; gpci.pStages = stages;
  gpci.pVertexInputState = &vi; gpci.pInputAssemblyState = &ia;
  gpci.pViewportState    = &vps; gpci.pRasterizationState = &rast;
  gpci.pMultisampleState = &ms;  gpci.pDepthStencilState  = &ds;
  gpci.pColorBlendState  = &blend; gpci.pDynamicState = &dyn;
  gpci.layout = r->pipeline_layout; gpci.renderPass = r->render_pass;
  vkCreateGraphicsPipelines(r->device, VK_NULL_HANDLE, 1, &gpci, nullptr, &r->pipeline);
  vkDestroyShaderModule(r->device, vm, nullptr);
  vkDestroyShaderModule(r->device, fm, nullptr);
  return r->pipeline ? VKB_SUCCESS : VKB_ERROR_INIT;
}

/* Common post-device init: buffers, command pool, descriptor set, sync.
 * Called by both the GLFW and Android create paths after swapchain + pipeline. */
static int32_t finish_renderer_init(VkbRenderer3D r) {
  create_buffer(r->device, r->physical_device,
    sizeof(VkbVertex3D) * MAX_VERTICES, VK_BUFFER_USAGE_VERTEX_BUFFER_BIT,
    VK_MEMORY_PROPERTY_HOST_VISIBLE_BIT | VK_MEMORY_PROPERTY_HOST_COHERENT_BIT,
    &r->vertex_buffer, &r->vertex_memory);
  vkMapMemory(r->device, r->vertex_memory, 0, VK_WHOLE_SIZE, 0, &r->vertex_mapped);

  create_buffer(r->device, r->physical_device,
    sizeof(uint16_t) * MAX_INDICES, VK_BUFFER_USAGE_INDEX_BUFFER_BIT,
    VK_MEMORY_PROPERTY_HOST_VISIBLE_BIT | VK_MEMORY_PROPERTY_HOST_COHERENT_BIT,
    &r->index_buffer, &r->index_memory);
  vkMapMemory(r->device, r->index_memory, 0, VK_WHOLE_SIZE, 0, &r->index_mapped);

  create_buffer(r->device, r->physical_device,
    sizeof(VkbInstance3D) * (MAX_INSTANCES + 1),
    VK_BUFFER_USAGE_VERTEX_BUFFER_BIT,
    VK_MEMORY_PROPERTY_HOST_VISIBLE_BIT | VK_MEMORY_PROPERTY_HOST_COHERENT_BIT,
    &r->instance_buffer, &r->instance_memory);
  vkMapMemory(r->device, r->instance_memory, 0, VK_WHOLE_SIZE, 0,
              &r->instance_mapped);
  VkbInstance3D identity = {};
  identity.model[0] = 1.0f;
  identity.model[5] = 1.0f;
  identity.model[10] = 1.0f;
  identity.model[15] = 1.0f;
  memcpy(r->instance_mapped, &identity, sizeof(identity));

  VkCommandPoolCreateInfo cpci = { VK_STRUCTURE_TYPE_COMMAND_POOL_CREATE_INFO };
  cpci.queueFamilyIndex = r->gfx_family;
  cpci.flags = VK_COMMAND_POOL_CREATE_RESET_COMMAND_BUFFER_BIT;
  vkCreateCommandPool(r->device, &cpci, nullptr, &r->command_pool);
  uint32_t cnt = (uint32_t)r->sc_images.size();
  r->command_buffers.resize(cnt);
  VkCommandBufferAllocateInfo cbai = { VK_STRUCTURE_TYPE_COMMAND_BUFFER_ALLOCATE_INFO };
  cbai.commandPool = r->command_pool; cbai.level = VK_COMMAND_BUFFER_LEVEL_PRIMARY;
  cbai.commandBufferCount = cnt;
  vkAllocateCommandBuffers(r->device, &cbai, r->command_buffers.data());

  VkDescriptorPoolSize dps = { VK_DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER, 1 };
  VkDescriptorPoolCreateInfo dpci = { VK_STRUCTURE_TYPE_DESCRIPTOR_POOL_CREATE_INFO };
  dpci.maxSets = 1; dpci.poolSizeCount = 1; dpci.pPoolSizes = &dps;
  vkCreateDescriptorPool(r->device, &dpci, nullptr, &r->tex_pool);
  VkDescriptorSetAllocateInfo dsai = { VK_STRUCTURE_TYPE_DESCRIPTOR_SET_ALLOCATE_INFO };
  dsai.descriptorPool = r->tex_pool; dsai.descriptorSetCount = 1;
  dsai.pSetLayouts    = &r->desc_layout;
  vkAllocateDescriptorSets(r->device, &dsai, &r->tex_set);
  uint8_t white[4] = {255, 255, 255, 255};
  upload_pixels(r, white, 1, 1);

  VkSemaphoreCreateInfo sci = { VK_STRUCTURE_TYPE_SEMAPHORE_CREATE_INFO };
  VkFenceCreateInfo     fci = { VK_STRUCTURE_TYPE_FENCE_CREATE_INFO };
  fci.flags = VK_FENCE_CREATE_SIGNALED_BIT;
  vkCreateSemaphore(r->device, &sci, nullptr, &r->image_available);
  vkCreateSemaphore(r->device, &sci, nullptr, &r->render_finished);
  vkCreateFence(r->device,     &fci, nullptr, &r->in_flight_fence);
  return VKB_SUCCESS;
}

/* Selects a physical device.
 * gpu_index >= 0  → pick that exact index; VK_NULL_HANDLE if out of range.
 * gpu_index  < 0  → auto: discrete > virtual > integrated > other; refuses cpu (score==0). */
static VkPhysicalDevice pick_physical_device(VkInstance instance, int32_t gpu_index) {
  uint32_t n = 0;
  vkEnumeratePhysicalDevices(instance, &n, nullptr);
  if (!n) return VK_NULL_HANDLE;
  std::vector<VkPhysicalDevice> devs(n);
  vkEnumeratePhysicalDevices(instance, &n, devs.data());

  if (gpu_index >= 0) {
    if ((uint32_t)gpu_index >= n) return VK_NULL_HANDLE;
    VkPhysicalDeviceProperties p;
    vkGetPhysicalDeviceProperties(devs[gpu_index], &p);
    fprintf(stderr, "[VKB3D] selected (index %d): %s\n", gpu_index, p.deviceName);
    return devs[gpu_index];
  }

  VkPhysicalDevice best = VK_NULL_HANDLE;
  int best_score = -1;
  for (auto d : devs) {
    VkPhysicalDeviceProperties p;
    vkGetPhysicalDeviceProperties(d, &p);
    int score;
    switch (p.deviceType) {
      case VK_PHYSICAL_DEVICE_TYPE_DISCRETE_GPU:   score = 4; break;
      case VK_PHYSICAL_DEVICE_TYPE_VIRTUAL_GPU:    score = 3; break;
      case VK_PHYSICAL_DEVICE_TYPE_INTEGRATED_GPU: score = 2; break;
      case VK_PHYSICAL_DEVICE_TYPE_OTHER:          score = 1; break;
      default: score = 0; break;
    }
    fprintf(stderr, "[VKB3D] device: %s  type=%d  score=%d\n", p.deviceName, (int)p.deviceType, score);
    if (score > best_score) { best_score = score; best = d; }
  }
  if (best == VK_NULL_HANDLE || best_score <= 0) return VK_NULL_HANDLE;
  {
    VkPhysicalDeviceProperties bp;
    vkGetPhysicalDeviceProperties(best, &bp);
    fprintf(stderr, "[VKB3D] auto-selected: %s\n", bp.deviceName);
  }
  return best;
}

/* ---- Android entry point ------------------------------------------------- */
#ifdef __ANDROID__
#include <android/native_window.h>
#include <vulkan/vulkan_android.h>

/* forward declaration — full body follows below */
extern "C" int32_t vkb_renderer3d_create_android_gpu(
    void*, int32_t, int32_t,
    const void*, uint32_t, const void*, uint32_t,
    int32_t, VkbRenderer3D*);

extern "C"
int32_t vkb_renderer3d_create_android(
    void*        native_window,
    int32_t      width,
    int32_t      height,
    const void*  vert_spv,
    uint32_t     vert_spv_size,
    const void*  frag_spv,
    uint32_t     frag_spv_size,
    VkbRenderer3D* out)
{
  return vkb_renderer3d_create_android_gpu(
      native_window, width, height,
      vert_spv, vert_spv_size, frag_spv, frag_spv_size,
      -1, out);
}

extern "C"
int32_t vkb_renderer3d_create_android_gpu(
    void*        native_window,
    int32_t      width,
    int32_t      height,
    const void*  vert_spv,
    uint32_t     vert_spv_size,
    const void*  frag_spv,
    uint32_t     frag_spv_size,
    int32_t      gpu_index,
    VkbRenderer3D* out)
{
  if (!native_window || !out || !vert_spv || !frag_spv) return VKB_ERROR_INVALID_ARG;
  auto* r = new VkbRenderer3D_T();
  r->prefer_low_latency = true; // Android: try MAILBOX → FIFO_RELAXED → FIFO
  ANativeWindow* win = (ANativeWindow*)native_window;

  /* Instance */
  {
    const char* exts[] = {
      VK_KHR_SURFACE_EXTENSION_NAME,
      VK_KHR_ANDROID_SURFACE_EXTENSION_NAME,
    };
    VkApplicationInfo ai = { VK_STRUCTURE_TYPE_APPLICATION_INFO };
    ai.pApplicationName = "flutter_vulkan";
    ai.apiVersion       = VK_API_VERSION_1_1;
    VkInstanceCreateInfo ci = { VK_STRUCTURE_TYPE_INSTANCE_CREATE_INFO };
    ci.pApplicationInfo        = &ai;
    ci.enabledExtensionCount   = 2;
    ci.ppEnabledExtensionNames = exts;
    if (vkCreateInstance(&ci, nullptr, &r->instance) != VK_SUCCESS) {
      delete r; return VKB_ERROR_INIT;
    }
  }

  /* Surface */
  {
    VkAndroidSurfaceCreateInfoKHR sci = {
      VK_STRUCTURE_TYPE_ANDROID_SURFACE_CREATE_INFO_KHR };
    sci.window = win;
    auto fn = (PFN_vkCreateAndroidSurfaceKHR)vkGetInstanceProcAddr(
        r->instance, "vkCreateAndroidSurfaceKHR");
    if (!fn || fn(r->instance, &sci, nullptr, &r->surface) != VK_SUCCESS) {
      vkDestroyInstance(r->instance, nullptr); delete r;
      return VKB_ERROR_SURFACE;
    }
  }

  /* Physical device */
  r->physical_device = pick_physical_device(r->instance, gpu_index);
  if (!r->physical_device) {
    vkDestroySurfaceKHR(r->instance, r->surface, nullptr);
    vkDestroyInstance(r->instance, nullptr); delete r;
    return VKB_ERROR_NO_DEVICE;
  }

  /* Queue families */
  {
    uint32_t n = 0;
    vkGetPhysicalDeviceQueueFamilyProperties(r->physical_device, &n, nullptr);
    std::vector<VkQueueFamilyProperties> qf(n);
    vkGetPhysicalDeviceQueueFamilyProperties(r->physical_device, &n, qf.data());
    for (uint32_t i = 0; i < n; ++i) {
      if ((qf[i].queueFlags & VK_QUEUE_GRAPHICS_BIT) && r->gfx_family == UINT32_MAX)
        r->gfx_family = i;
      VkBool32 ok = VK_FALSE;
      vkGetPhysicalDeviceSurfaceSupportKHR(r->physical_device, i, r->surface, &ok);
      if (ok && r->prs_family == UINT32_MAX) r->prs_family = i;
    }
    if (r->gfx_family == UINT32_MAX) { delete r; return VKB_ERROR_NO_DEVICE; }
  }

  /* Logical device */
  {
    float prio = 1.0f;
    std::vector<VkDeviceQueueCreateInfo> qcis;
    for (uint32_t fam : { r->gfx_family, r->prs_family }) {
      bool dup = false;
      for (auto& q : qcis) if (q.queueFamilyIndex == fam) { dup = true; break; }
      if (dup) continue;
      VkDeviceQueueCreateInfo qci = { VK_STRUCTURE_TYPE_DEVICE_QUEUE_CREATE_INFO };
      qci.queueFamilyIndex = fam; qci.queueCount = 1; qci.pQueuePriorities = &prio;
      qcis.push_back(qci);
    }
    const char* dev_exts[] = { VK_KHR_SWAPCHAIN_EXTENSION_NAME };
    VkDeviceCreateInfo dci = { VK_STRUCTURE_TYPE_DEVICE_CREATE_INFO };
    dci.pQueueCreateInfos       = qcis.data();
    dci.queueCreateInfoCount    = (uint32_t)qcis.size();
    dci.enabledExtensionCount   = 1;
    dci.ppEnabledExtensionNames = dev_exts;
    if (vkCreateDevice(r->physical_device, &dci, nullptr, &r->device) != VK_SUCCESS) {
      delete r; return VKB_ERROR_INIT;
    }
    vkGetDeviceQueue(r->device, r->gfx_family, 0, &r->graphics_queue);
    vkGetDeviceQueue(r->device, r->prs_family, 0, &r->present_queue);
  }

  int32_t rc = build_swapchain(r, width, height);
  if (rc) { delete r; return rc; }

  rc = build_pipeline_from_bytes(r, vert_spv, vert_spv_size, frag_spv, frag_spv_size);
  if (rc) { tear_swapchain(r); delete r; return rc; }

  rc = finish_renderer_init(r);
  if (rc) { delete r; return rc; }

  *out = r;
  return VKB_SUCCESS;
}
#endif // __ANDROID__

/* ---- Offscreen path (desktop + Android, no GLFW / surface required) ------- */
#if !defined(__ANDROID__)

static int32_t build_offscreen_target(VkbRenderer3D r, uint32_t w, uint32_t h) {
  /* BGRA matches what D3D11/Flutter expects, so no CPU byte-swap is ever needed. */
  r->sc_format = VK_FORMAT_B8G8R8A8_UNORM;
  r->sc_extent = { w, h };
  r->off_width  = w;
  r->off_height = h;

  /* Color image — colour attachment + transfer source for CPU readback */
  {
    VkImageCreateInfo ici = { VK_STRUCTURE_TYPE_IMAGE_CREATE_INFO };
    ici.imageType   = VK_IMAGE_TYPE_2D;
    ici.format      = VK_FORMAT_B8G8R8A8_UNORM;
    ici.extent      = { w, h, 1 };
    ici.mipLevels   = 1; ici.arrayLayers = 1;
    ici.samples     = VK_SAMPLE_COUNT_1_BIT;
    ici.tiling      = VK_IMAGE_TILING_OPTIMAL;
    ici.usage       = VK_IMAGE_USAGE_COLOR_ATTACHMENT_BIT | VK_IMAGE_USAGE_TRANSFER_SRC_BIT;
    ici.sharingMode = VK_SHARING_MODE_EXCLUSIVE;
    ici.initialLayout = VK_IMAGE_LAYOUT_UNDEFINED;
    vkCreateImage(r->device, &ici, nullptr, &r->off_image);
    VkMemoryRequirements mr;
    vkGetImageMemoryRequirements(r->device, r->off_image, &mr);
    VkMemoryAllocateInfo mai = { VK_STRUCTURE_TYPE_MEMORY_ALLOCATE_INFO };
    mai.allocationSize  = mr.size;
    mai.memoryTypeIndex = find_memory(r->physical_device, mr.memoryTypeBits,
                                      VK_MEMORY_PROPERTY_DEVICE_LOCAL_BIT);
    vkAllocateMemory(r->device, &mai, nullptr, &r->off_memory);
    vkBindImageMemory(r->device, r->off_image, r->off_memory, 0);

    VkImageViewCreateInfo ivci = { VK_STRUCTURE_TYPE_IMAGE_VIEW_CREATE_INFO };
    ivci.image    = r->off_image;
    ivci.viewType = VK_IMAGE_VIEW_TYPE_2D;
    ivci.format   = VK_FORMAT_B8G8R8A8_UNORM;
    ivci.subresourceRange = { VK_IMAGE_ASPECT_COLOR_BIT, 0,1,0,1 };
    vkCreateImageView(r->device, &ivci, nullptr, &r->off_view);
  }

  /* Depth image */
  create_image(r->device, r->physical_device, w, h, r->depth_format,
               VK_IMAGE_USAGE_DEPTH_STENCIL_ATTACHMENT_BIT,
               &r->depth_image, &r->depth_memory);
  {
    VkImageViewCreateInfo dvi = { VK_STRUCTURE_TYPE_IMAGE_VIEW_CREATE_INFO };
    dvi.image    = r->depth_image;
    dvi.viewType = VK_IMAGE_VIEW_TYPE_2D;
    dvi.format   = r->depth_format;
    dvi.subresourceRange = { VK_IMAGE_ASPECT_DEPTH_BIT, 0,1,0,1 };
    vkCreateImageView(r->device, &dvi, nullptr, &r->depth_view);
  }

  /* Render pass — created once, survives resize (format never changes for offscreen) */
  if (r->render_pass == VK_NULL_HANDLE) {
    VkAttachmentDescription atts[2] = {};
    atts[0].format        = VK_FORMAT_B8G8R8A8_UNORM;
    atts[0].samples       = VK_SAMPLE_COUNT_1_BIT;
    atts[0].loadOp        = VK_ATTACHMENT_LOAD_OP_CLEAR;
    atts[0].storeOp       = VK_ATTACHMENT_STORE_OP_STORE;
    atts[0].stencilLoadOp  = VK_ATTACHMENT_LOAD_OP_DONT_CARE;
    atts[0].stencilStoreOp = VK_ATTACHMENT_STORE_OP_DONT_CARE;
    atts[0].initialLayout  = VK_IMAGE_LAYOUT_UNDEFINED;
    atts[0].finalLayout    = VK_IMAGE_LAYOUT_TRANSFER_SRC_OPTIMAL;
    atts[1].format        = r->depth_format;
    atts[1].samples       = VK_SAMPLE_COUNT_1_BIT;
    atts[1].loadOp        = VK_ATTACHMENT_LOAD_OP_CLEAR;
    atts[1].storeOp       = VK_ATTACHMENT_STORE_OP_DONT_CARE;
    atts[1].stencilLoadOp  = VK_ATTACHMENT_LOAD_OP_DONT_CARE;
    atts[1].stencilStoreOp = VK_ATTACHMENT_STORE_OP_DONT_CARE;
    atts[1].initialLayout  = VK_IMAGE_LAYOUT_UNDEFINED;
    atts[1].finalLayout    = VK_IMAGE_LAYOUT_DEPTH_STENCIL_ATTACHMENT_OPTIMAL;

    VkAttachmentReference col_ref = { 0, VK_IMAGE_LAYOUT_COLOR_ATTACHMENT_OPTIMAL };
    VkAttachmentReference dep_ref = { 1, VK_IMAGE_LAYOUT_DEPTH_STENCIL_ATTACHMENT_OPTIMAL };
    VkSubpassDescription sp = {};
    sp.pipelineBindPoint    = VK_PIPELINE_BIND_POINT_GRAPHICS;
    sp.colorAttachmentCount = 1; sp.pColorAttachments = &col_ref;
    sp.pDepthStencilAttachment = &dep_ref;

    VkSubpassDependency dep = {};
    dep.srcSubpass    = VK_SUBPASS_EXTERNAL; dep.dstSubpass = 0;
    dep.srcStageMask  = VK_PIPELINE_STAGE_COLOR_ATTACHMENT_OUTPUT_BIT |
                        VK_PIPELINE_STAGE_EARLY_FRAGMENT_TESTS_BIT;
    dep.srcAccessMask = 0;
    dep.dstStageMask  = VK_PIPELINE_STAGE_COLOR_ATTACHMENT_OUTPUT_BIT |
                        VK_PIPELINE_STAGE_EARLY_FRAGMENT_TESTS_BIT;
    dep.dstAccessMask = VK_ACCESS_COLOR_ATTACHMENT_WRITE_BIT |
                        VK_ACCESS_DEPTH_STENCIL_ATTACHMENT_WRITE_BIT;

    VkRenderPassCreateInfo rpci = { VK_STRUCTURE_TYPE_RENDER_PASS_CREATE_INFO };
    rpci.attachmentCount = 2; rpci.pAttachments = atts;
    rpci.subpassCount    = 1; rpci.pSubpasses   = &sp;
    rpci.dependencyCount = 1; rpci.pDependencies = &dep;
    vkCreateRenderPass(r->device, &rpci, nullptr, &r->render_pass);
  }

  /* Framebuffer */
  {
    VkImageView fb_atts[2] = { r->off_view, r->depth_view };
    VkFramebufferCreateInfo fci = { VK_STRUCTURE_TYPE_FRAMEBUFFER_CREATE_INFO };
    fci.renderPass = r->render_pass; fci.attachmentCount = 2;
    fci.pAttachments = fb_atts; fci.width = w; fci.height = h; fci.layers = 1;
    VkFramebuffer fb = VK_NULL_HANDLE;
    vkCreateFramebuffer(r->device, &fci, nullptr, &fb);
    r->framebuffers.push_back(fb);
  }

  /* Two readback buffers for ping-pong: GPU writes one while CPU reads the other.
   * Prefer HOST_CACHED so the CPU memcpy runs at RAM bandwidth (~50 GB/s) rather
   * than the PCIe write-combining rate (~200 MB/s) that kills frame rate.        */
  VkDeviceSize rb_size = (VkDeviceSize)w * h * 4;
  VkMemoryPropertyFlags rb_props =
      VK_MEMORY_PROPERTY_HOST_VISIBLE_BIT |
      VK_MEMORY_PROPERTY_HOST_COHERENT_BIT |
      VK_MEMORY_PROPERTY_HOST_CACHED_BIT;
  /* If HOST_CACHED isn't available, fall back to plain HOST_VISIBLE|COHERENT. */
  {
    uint32_t dummy_buf = 0;
    VkBufferCreateInfo tci = { VK_STRUCTURE_TYPE_BUFFER_CREATE_INFO };
    tci.size = 4; tci.usage = VK_BUFFER_USAGE_TRANSFER_DST_BIT;
    tci.sharingMode = VK_SHARING_MODE_EXCLUSIVE;
    VkBuffer tb = VK_NULL_HANDLE;
    if (vkCreateBuffer(r->device, &tci, nullptr, &tb) == VK_SUCCESS) {
      VkMemoryRequirements tmr;
      vkGetBufferMemoryRequirements(r->device, tb, &tmr);
      vkDestroyBuffer(r->device, tb, nullptr);
      if (find_memory(r->physical_device, tmr.memoryTypeBits, rb_props) == UINT32_MAX)
        rb_props = VK_MEMORY_PROPERTY_HOST_VISIBLE_BIT | VK_MEMORY_PROPERTY_HOST_COHERENT_BIT;
    }
    (void)dummy_buf;
  }
  for (int i = 0; i < 2; ++i) {
    create_buffer(r->device, r->physical_device, rb_size,
      VK_BUFFER_USAGE_TRANSFER_DST_BIT, rb_props,
      &r->readback_buf[i], &r->readback_mem[i]);
    vkMapMemory(r->device, r->readback_mem[i], 0, rb_size, 0, &r->readback_mapped[i]);
  }
  fprintf(stderr, "[VKB3D offscreen] readback memory: %s\n",
          (rb_props & VK_MEMORY_PROPERTY_HOST_CACHED_BIT) ? "HOST_CACHED" : "non-cached (slow)");

  /* sc_images must have exactly 1 entry so finish_renderer_init allocates
   * the correct number of command buffers. */
  r->sc_images.resize(1, r->off_image);

  return VKB_SUCCESS;
}

extern "C"
int32_t vkb_renderer3d_create_offscreen(
    int32_t       width,
    int32_t       height,
    const void*   vert_spv,
    uint32_t      vert_spv_size,
    const void*   frag_spv,
    uint32_t      frag_spv_size,
    VkbRenderer3D* out)
{
  if (width <= 0 || height <= 0 || !vert_spv || !frag_spv || !out)
    return VKB_ERROR_INVALID_ARG;

  auto* r = new VkbRenderer3D_T();
  r->is_offscreen = true;

  /* Instance — no surface extensions needed */
  {
    VkApplicationInfo ai = { VK_STRUCTURE_TYPE_APPLICATION_INFO };
    ai.pApplicationName = "flutter_vulkan_offscreen";
    ai.apiVersion       = VK_API_VERSION_1_1;
    VkInstanceCreateInfo ci = { VK_STRUCTURE_TYPE_INSTANCE_CREATE_INFO };
    ci.pApplicationInfo = &ai;
    if (vkCreateInstance(&ci, nullptr, &r->instance) != VK_SUCCESS) {
      delete r; return VKB_ERROR_INIT;
    }
  }

  /* Physical device — prefer discrete GPU, never pick software rasterizer */
  {
    uint32_t n = 0;
    vkEnumeratePhysicalDevices(r->instance, &n, nullptr);
    if (!n) { vkDestroyInstance(r->instance, nullptr); delete r; return VKB_ERROR_NO_DEVICE; }
    std::vector<VkPhysicalDevice> devs(n);
    vkEnumeratePhysicalDevices(r->instance, &n, devs.data());

    VkPhysicalDevice best = VK_NULL_HANDLE;
    int best_score = -1;
    for (auto d : devs) {
      VkPhysicalDeviceProperties p;
      vkGetPhysicalDeviceProperties(d, &p);
      int score;
      switch (p.deviceType) {
        case VK_PHYSICAL_DEVICE_TYPE_DISCRETE_GPU:   score = 4; break;
        case VK_PHYSICAL_DEVICE_TYPE_VIRTUAL_GPU:    score = 3; break;
        case VK_PHYSICAL_DEVICE_TYPE_INTEGRATED_GPU: score = 2; break;
        case VK_PHYSICAL_DEVICE_TYPE_OTHER:          score = 1; break;
        default: /* CPU / unknown */                 score = 0; break;
      }
      fprintf(stderr, "[VKB3D offscreen] device: %s  type=%d  score=%d\n",
              p.deviceName, (int)p.deviceType, score);
      if (score > best_score) { best_score = score; best = d; }
    }
    /* Refuse to run on a software (CPU) rasterizer */
    if (best == VK_NULL_HANDLE || best_score == 0) {
      vkDestroyInstance(r->instance, nullptr); delete r; return VKB_ERROR_NO_DEVICE;
    }
    r->physical_device = best;
    {
      VkPhysicalDeviceProperties bp;
      vkGetPhysicalDeviceProperties(best, &bp);
      fprintf(stderr, "[VKB3D offscreen] selected: %s\n", bp.deviceName);
    }
  }

  /* Queue family (graphics only — no present needed) */
  {
    uint32_t n = 0;
    vkGetPhysicalDeviceQueueFamilyProperties(r->physical_device, &n, nullptr);
    std::vector<VkQueueFamilyProperties> qf(n);
    vkGetPhysicalDeviceQueueFamilyProperties(r->physical_device, &n, qf.data());
    for (uint32_t i = 0; i < n; ++i) {
      if (qf[i].queueFlags & VK_QUEUE_GRAPHICS_BIT) { r->gfx_family = i; break; }
    }
    if (r->gfx_family == UINT32_MAX) {
      vkDestroyInstance(r->instance, nullptr); delete r; return VKB_ERROR_NO_DEVICE;
    }
    r->prs_family = r->gfx_family;
  }

  /* Logical device */
  {
    float prio = 1.0f;
    VkDeviceQueueCreateInfo qci = { VK_STRUCTURE_TYPE_DEVICE_QUEUE_CREATE_INFO };
    qci.queueFamilyIndex = r->gfx_family; qci.queueCount = 1; qci.pQueuePriorities = &prio;
    VkDeviceCreateInfo dci = { VK_STRUCTURE_TYPE_DEVICE_CREATE_INFO };
    dci.queueCreateInfoCount = 1; dci.pQueueCreateInfos = &qci;
    if (vkCreateDevice(r->physical_device, &dci, nullptr, &r->device) != VK_SUCCESS) {
      vkDestroyInstance(r->instance, nullptr); delete r; return VKB_ERROR_INIT;
    }
    vkGetDeviceQueue(r->device, r->gfx_family, 0, &r->graphics_queue);
    r->present_queue = r->graphics_queue;
  }

  int32_t rc = build_offscreen_target(r, (uint32_t)width, (uint32_t)height);
  if (rc) { delete r; return rc; }

  rc = build_pipeline_from_bytes(r, vert_spv, vert_spv_size, frag_spv, frag_spv_size);
  if (rc) { delete r; return rc; }

  rc = finish_renderer_init(r);
  if (rc) { delete r; return rc; }

  *out = r;
  return VKB_SUCCESS;
}

extern "C"
int32_t vkb_renderer3d_read_pixels(VkbRenderer3D r, uint8_t** out_pixels)
{
  if (!r || !out_pixels) return VKB_ERROR_INVALID_ARG;
  if (!r->is_offscreen)  return VKB_ERROR_INVALID_ARG;
  /* After end_frame flips write_idx, write_idx points to the buffer that was
   * completed by the GPU *before* this frame (begin_frame waited for its fence).
   * write_idx ^ 1 is the buffer just submitted — still in flight, do NOT read.  */
  const uint32_t ridx = r->readback_write_idx;
  *out_pixels = static_cast<uint8_t*>(r->readback_mapped[ridx]);
  return VKB_SUCCESS;
}

extern "C"
int32_t vkb_enumerate_gpus(VkbGpuInfo* out_infos, uint32_t* out_count)
{
  if (!out_count) return VKB_ERROR_INVALID_ARG;

  VkApplicationInfo ai = { VK_STRUCTURE_TYPE_APPLICATION_INFO };
  ai.pApplicationName = "vkb_enumerate_gpus";
  ai.apiVersion       = VK_API_VERSION_1_1;
  VkInstanceCreateInfo ci = { VK_STRUCTURE_TYPE_INSTANCE_CREATE_INFO };
  ci.pApplicationInfo = &ai;

  VkInstance inst = VK_NULL_HANDLE;
  if (vkCreateInstance(&ci, nullptr, &inst) != VK_SUCCESS) {
    *out_count = 0;
    return VKB_ERROR_INIT;
  }

  uint32_t n = 0;
  vkEnumeratePhysicalDevices(inst, &n, nullptr);

  if (!out_infos) {
    *out_count = n;
    vkDestroyInstance(inst, nullptr);
    return VKB_SUCCESS;
  }

  uint32_t fill = (n < *out_count) ? n : *out_count;
  *out_count = fill;

  if (fill > 0) {
    std::vector<VkPhysicalDevice> devs(n);
    vkEnumeratePhysicalDevices(inst, &n, devs.data());
    for (uint32_t i = 0; i < fill; ++i) {
      VkPhysicalDeviceProperties p;
      vkGetPhysicalDeviceProperties(devs[i], &p);
      memcpy(out_infos[i].name, p.deviceName, 256);
      out_infos[i].device_type = (uint32_t)p.deviceType;
      out_infos[i].vendor_id   = p.vendorID;
    }
  }

  vkDestroyInstance(inst, nullptr);
  return VKB_SUCCESS;
}

extern "C"
int32_t vkb_renderer3d_create_offscreen_gpu(
    int32_t       width,
    int32_t       height,
    const void*   vert_spv,
    uint32_t      vert_spv_size,
    const void*   frag_spv,
    uint32_t      frag_spv_size,
    int32_t       gpu_index,
    VkbRenderer3D* out)
{
  if (width <= 0 || height <= 0 || !vert_spv || !frag_spv || !out)
    return VKB_ERROR_INVALID_ARG;

  auto* r = new VkbRenderer3D_T();
  r->is_offscreen = true;

  /* Instance — no surface extensions needed */
  {
    VkApplicationInfo ai = { VK_STRUCTURE_TYPE_APPLICATION_INFO };
    ai.pApplicationName = "flutter_vulkan_offscreen";
    ai.apiVersion       = VK_API_VERSION_1_1;
    VkInstanceCreateInfo ci = { VK_STRUCTURE_TYPE_INSTANCE_CREATE_INFO };
    ci.pApplicationInfo = &ai;
    if (vkCreateInstance(&ci, nullptr, &r->instance) != VK_SUCCESS) {
      delete r; return VKB_ERROR_INIT;
    }
  }

  /* Physical device */
  r->physical_device = pick_physical_device(r->instance, gpu_index);
  if (!r->physical_device) {
    vkDestroyInstance(r->instance, nullptr); delete r;
    return VKB_ERROR_NO_DEVICE;
  }

  /* Queue family (graphics only — no present needed) */
  {
    uint32_t n = 0;
    vkGetPhysicalDeviceQueueFamilyProperties(r->physical_device, &n, nullptr);
    std::vector<VkQueueFamilyProperties> qf(n);
    vkGetPhysicalDeviceQueueFamilyProperties(r->physical_device, &n, qf.data());
    for (uint32_t i = 0; i < n; ++i) {
      if (qf[i].queueFlags & VK_QUEUE_GRAPHICS_BIT) { r->gfx_family = i; break; }
    }
    if (r->gfx_family == UINT32_MAX) {
      vkDestroyInstance(r->instance, nullptr); delete r; return VKB_ERROR_NO_DEVICE;
    }
    r->prs_family = r->gfx_family;
  }

  /* Logical device */
  {
    float prio = 1.0f;
    VkDeviceQueueCreateInfo qci = { VK_STRUCTURE_TYPE_DEVICE_QUEUE_CREATE_INFO };
    qci.queueFamilyIndex = r->gfx_family; qci.queueCount = 1; qci.pQueuePriorities = &prio;
    VkDeviceCreateInfo dci = { VK_STRUCTURE_TYPE_DEVICE_CREATE_INFO };
    dci.queueCreateInfoCount = 1; dci.pQueueCreateInfos = &qci;
    if (vkCreateDevice(r->physical_device, &dci, nullptr, &r->device) != VK_SUCCESS) {
      vkDestroyInstance(r->instance, nullptr); delete r; return VKB_ERROR_INIT;
    }
    vkGetDeviceQueue(r->device, r->gfx_family, 0, &r->graphics_queue);
    r->present_queue = r->graphics_queue;
  }

  int32_t rc = build_offscreen_target(r, (uint32_t)width, (uint32_t)height);
  if (rc) { delete r; return rc; }

  rc = build_pipeline_from_bytes(r, vert_spv, vert_spv_size, frag_spv, frag_spv_size);
  if (rc) { delete r; return rc; }

  rc = finish_renderer_init(r);
  if (rc) { delete r; return rc; }

  *out = r;
  return VKB_SUCCESS;
}

#endif // !__ANDROID__
