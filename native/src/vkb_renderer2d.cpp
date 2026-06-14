/*
 * vkb_renderer2d.cpp
 *
 * Minimal Vulkan 2-D renderer.  Renders colored / textured axis-aligned quads.
 *
 * Pipeline:
 *   - One render pass with a single colour attachment (swapchain image)
 *   - One graphics pipeline (sprite.vert.spv + sprite.frag.spv)
 *   - Vertex layout: vec2 pos, vec4 color, vec2 uv  (stride 32 bytes)
 *   - Push constant: mat4 projection (64 bytes)
 *   - One host-visible vertex buffer (updated every frame via memcpy)
 *   - One command buffer per swapchain image
 */

#include "../include/vkb_game.h"
#include "../include/vulkan_bridge.h"

#define GLFW_INCLUDE_NONE
#define GLFW_INCLUDE_VULKAN
#include <GLFW/glfw3.h>

#include <vulkan/vulkan.h>

#include <cstdio>
#include <cstring>
#include <fstream>
#include <vector>
#include <algorithm>

/* ---- helpers ------------------------------------------------------------- */
static std::vector<char> read_spv(const char* path) {
  std::ifstream f(path, std::ios::ate | std::ios::binary);
  if (!f.is_open()) return {};
  size_t size = (size_t)f.tellg();
  std::vector<char> buf(size);
  f.seekg(0);
  f.read(buf.data(), (std::streamsize)size);
  return buf;
}

static uint32_t find_memory_type(VkPhysicalDevice pd, uint32_t type_filter,
                                  VkMemoryPropertyFlags props) {
  VkPhysicalDeviceMemoryProperties mem;
  vkGetPhysicalDeviceMemoryProperties(pd, &mem);
  for (uint32_t i = 0; i < mem.memoryTypeCount; ++i)
    if ((type_filter & (1u << i)) &&
        (mem.memoryTypes[i].propertyFlags & props) == props)
      return i;
  return UINT32_MAX;
}

/* ---- struct -------------------------------------------------------------- */
struct VkbRenderer2D_T {
  /* Vulkan core handles */
  VkInstance       instance        = VK_NULL_HANDLE;
  VkPhysicalDevice physical_device = VK_NULL_HANDLE;
  VkDevice         device          = VK_NULL_HANDLE;
  VkSurfaceKHR     surface         = VK_NULL_HANDLE;
  VkQueue          graphics_queue  = VK_NULL_HANDLE;
  VkQueue          present_queue   = VK_NULL_HANDLE;
  uint32_t         gfx_family      = UINT32_MAX;
  uint32_t         prs_family      = UINT32_MAX;

  /* Swapchain */
  VkSwapchainKHR               swapchain     = VK_NULL_HANDLE;
  VkFormat                     sc_format     = VK_FORMAT_UNDEFINED;
  VkExtent2D                   sc_extent     = {0, 0};
  std::vector<VkImage>         sc_images;
  std::vector<VkImageView>     sc_image_views;
  std::vector<VkFramebuffer>   framebuffers;

  /* Render pass + pipeline */
  VkRenderPass     render_pass     = VK_NULL_HANDLE;
  VkPipelineLayout pipeline_layout = VK_NULL_HANDLE;
  VkPipeline       pipeline        = VK_NULL_HANDLE;

  /* Vertex buffer (host-visible, mapped persistently) */
  VkBuffer         vertex_buffer   = VK_NULL_HANDLE;
  VkDeviceMemory   vertex_memory   = VK_NULL_HANDLE;
  void*            vertex_mapped   = nullptr;
  uint32_t         max_vertices    = VKB_MAX_QUADS_PER_FRAME * 4;

  /* Command recording */
  VkCommandPool                command_pool;
  std::vector<VkCommandBuffer> command_buffers;

  /* Sync */
  VkSemaphore      image_available = VK_NULL_HANDLE;
  VkSemaphore      render_finished = VK_NULL_HANDLE;
  VkFence          in_flight_fence = VK_NULL_HANDLE;

  /* Current frame state */
  uint32_t         current_image   = 0;
  bool             in_frame        = false;
};

/* ---- forward declarations ------------------------------------------------ */
static int32_t create_swapchain(VkbRenderer2D r, int32_t width, int32_t height);
static void    destroy_swapchain(VkbRenderer2D r);
static int32_t create_pipeline(VkbRenderer2D r,
                                const char* vert_path, const char* frag_path);

/* ---- impl ---------------------------------------------------------------- */
extern "C" {

int32_t vkb_renderer2d_create(VkbWindow       window,
                               const char*     vert_spv_path,
                               const char*     frag_spv_path,
                               VkbRenderer2D*  out_renderer)
{
  if (!window || !out_renderer) return VKB_ERROR_INVALID_ARG;

  GLFWwindow* glfw = (GLFWwindow*)vkb_window_get_glfw_handle(window);
  if (!glfw) return VKB_ERROR_INVALID_ARG;

  int32_t win_w = 0, win_h = 0;
  vkb_window_get_size(window, &win_w, &win_h);

  auto* r = new VkbRenderer2D_T();

  /* ---- Instance ---------------------------------------------------------- */
  {
    std::vector<const char*> exts;
    uint32_t glfw_count = 0;
    const char** glfw_exts = glfwGetRequiredInstanceExtensions(&glfw_count);
    for (uint32_t i = 0; i < glfw_count; ++i) exts.push_back(glfw_exts[i]);
#if defined(__APPLE__)
    exts.push_back(VK_KHR_PORTABILITY_ENUMERATION_EXTENSION_NAME);
    exts.push_back(VK_KHR_GET_PHYSICAL_DEVICE_PROPERTIES_2_EXTENSION_NAME);
#endif

    VkApplicationInfo ai = { VK_STRUCTURE_TYPE_APPLICATION_INFO };
    ai.pApplicationName   = "dart_vulkan_game";
    ai.applicationVersion = VK_MAKE_VERSION(1, 0, 0);
    ai.pEngineName        = "dart_vulkan";
    ai.engineVersion      = VK_MAKE_VERSION(1, 0, 0);
    ai.apiVersion         = VK_API_VERSION_1_1;

    VkInstanceCreateInfo ci = { VK_STRUCTURE_TYPE_INSTANCE_CREATE_INFO };
    ci.pApplicationInfo        = &ai;
    ci.enabledExtensionCount   = (uint32_t)exts.size();
    ci.ppEnabledExtensionNames = exts.data();
#if defined(__APPLE__)
    ci.flags = VK_INSTANCE_CREATE_ENUMERATE_PORTABILITY_BIT_KHR;
#endif
    if (vkCreateInstance(&ci, nullptr, &r->instance) != VK_SUCCESS) {
      delete r; return VKB_ERROR_INIT;
    }
  }

  /* ---- Surface ----------------------------------------------------------- */
  if (glfwCreateWindowSurface(r->instance, glfw, nullptr, &r->surface) != VK_SUCCESS) {
    vkDestroyInstance(r->instance, nullptr);
    delete r; return VKB_ERROR_SURFACE;
  }

  /* ---- Physical device --------------------------------------------------- */
  {
    uint32_t count = 0;
    vkEnumeratePhysicalDevices(r->instance, &count, nullptr);
    if (!count) { delete r; return VKB_ERROR_NO_DEVICE; }
    std::vector<VkPhysicalDevice> devs(count);
    vkEnumeratePhysicalDevices(r->instance, &count, devs.data());
    /* Prefer discrete GPU */
    r->physical_device = devs[0];
    for (auto d : devs) {
      VkPhysicalDeviceProperties p;
      vkGetPhysicalDeviceProperties(d, &p);
      if (p.deviceType == VK_PHYSICAL_DEVICE_TYPE_DISCRETE_GPU) {
        r->physical_device = d; break;
      }
    }
  }

  /* ---- Queue families ---------------------------------------------------- */
  {
    uint32_t count = 0;
    vkGetPhysicalDeviceQueueFamilyProperties(r->physical_device, &count, nullptr);
    std::vector<VkQueueFamilyProperties> qf(count);
    vkGetPhysicalDeviceQueueFamilyProperties(r->physical_device, &count, qf.data());
    for (uint32_t i = 0; i < count; ++i) {
      if ((qf[i].queueFlags & VK_QUEUE_GRAPHICS_BIT) && r->gfx_family == UINT32_MAX)
        r->gfx_family = i;
      VkBool32 ok = VK_FALSE;
      vkGetPhysicalDeviceSurfaceSupportKHR(r->physical_device, i, r->surface, &ok);
      if (ok && r->prs_family == UINT32_MAX) r->prs_family = i;
    }
    if (r->gfx_family == UINT32_MAX || r->prs_family == UINT32_MAX) {
      delete r; return VKB_ERROR_NO_DEVICE;
    }
  }

  /* ---- Logical device ---------------------------------------------------- */
  {
    float prio = 1.0f;
    std::vector<VkDeviceQueueCreateInfo> qcis;
    for (uint32_t fam : { r->gfx_family, r->prs_family }) {
      bool dup = false;
      for (auto& q : qcis) if (q.queueFamilyIndex == fam) { dup = true; break; }
      if (dup) continue;
      VkDeviceQueueCreateInfo qci = { VK_STRUCTURE_TYPE_DEVICE_QUEUE_CREATE_INFO };
      qci.queueFamilyIndex = fam;
      qci.queueCount       = 1;
      qci.pQueuePriorities = &prio;
      qcis.push_back(qci);
    }
    const char* dev_exts[] = {
      VK_KHR_SWAPCHAIN_EXTENSION_NAME,
#if defined(__APPLE__)
      "VK_KHR_portability_subset",
#endif
    };
    VkDeviceCreateInfo dci = { VK_STRUCTURE_TYPE_DEVICE_CREATE_INFO };
    dci.pQueueCreateInfos        = qcis.data();
    dci.queueCreateInfoCount     = (uint32_t)qcis.size();
    dci.enabledExtensionCount    = sizeof(dev_exts)/sizeof(*dev_exts);
    dci.ppEnabledExtensionNames  = dev_exts;
    if (vkCreateDevice(r->physical_device, &dci, nullptr, &r->device) != VK_SUCCESS) {
      delete r; return VKB_ERROR_INIT;
    }
    vkGetDeviceQueue(r->device, r->gfx_family, 0, &r->graphics_queue);
    vkGetDeviceQueue(r->device, r->prs_family, 0, &r->present_queue);
  }

  /* ---- Swapchain --------------------------------------------------------- */
  int32_t rc = create_swapchain(r, win_w, win_h);
  if (rc != VKB_SUCCESS) { delete r; return rc; }

  /* ---- Pipeline ---------------------------------------------------------- */
  rc = create_pipeline(r, vert_spv_path, frag_spv_path);
  if (rc != VKB_SUCCESS) { destroy_swapchain(r); delete r; return rc; }

  /* ---- Vertex buffer (host-visible, persistently mapped) ----------------- */
  {
    VkDeviceSize buf_size = sizeof(VkbVertex2D) * r->max_vertices;
    VkBufferCreateInfo bci = { VK_STRUCTURE_TYPE_BUFFER_CREATE_INFO };
    bci.size        = buf_size;
    bci.usage       = VK_BUFFER_USAGE_VERTEX_BUFFER_BIT;
    bci.sharingMode = VK_SHARING_MODE_EXCLUSIVE;
    vkCreateBuffer(r->device, &bci, nullptr, &r->vertex_buffer);
    VkMemoryRequirements mr;
    vkGetBufferMemoryRequirements(r->device, r->vertex_buffer, &mr);
    uint32_t mt = find_memory_type(r->physical_device, mr.memoryTypeBits,
      VK_MEMORY_PROPERTY_HOST_VISIBLE_BIT | VK_MEMORY_PROPERTY_HOST_COHERENT_BIT);
    VkMemoryAllocateInfo mai = { VK_STRUCTURE_TYPE_MEMORY_ALLOCATE_INFO };
    mai.allocationSize  = mr.size;
    mai.memoryTypeIndex = mt;
    vkAllocateMemory(r->device, &mai, nullptr, &r->vertex_memory);
    vkBindBufferMemory(r->device, r->vertex_buffer, r->vertex_memory, 0);
    vkMapMemory(r->device, r->vertex_memory, 0, buf_size, 0, &r->vertex_mapped);
  }

  /* ---- Command pool + buffers ------------------------------------------- */
  {
    VkCommandPoolCreateInfo cpci = { VK_STRUCTURE_TYPE_COMMAND_POOL_CREATE_INFO };
    cpci.queueFamilyIndex = r->gfx_family;
    cpci.flags = VK_COMMAND_POOL_CREATE_RESET_COMMAND_BUFFER_BIT;
    vkCreateCommandPool(r->device, &cpci, nullptr, &r->command_pool);

    uint32_t img_count = (uint32_t)r->sc_images.size();
    r->command_buffers.resize(img_count);
    VkCommandBufferAllocateInfo cbai = { VK_STRUCTURE_TYPE_COMMAND_BUFFER_ALLOCATE_INFO };
    cbai.commandPool        = r->command_pool;
    cbai.level              = VK_COMMAND_BUFFER_LEVEL_PRIMARY;
    cbai.commandBufferCount = img_count;
    vkAllocateCommandBuffers(r->device, &cbai, r->command_buffers.data());
  }

  /* ---- Sync objects ------------------------------------------------------ */
  {
    VkSemaphoreCreateInfo sci = { VK_STRUCTURE_TYPE_SEMAPHORE_CREATE_INFO };
    VkFenceCreateInfo     fci = { VK_STRUCTURE_TYPE_FENCE_CREATE_INFO };
    fci.flags = VK_FENCE_CREATE_SIGNALED_BIT;
    vkCreateSemaphore(r->device, &sci, nullptr, &r->image_available);
    vkCreateSemaphore(r->device, &sci, nullptr, &r->render_finished);
    vkCreateFence(r->device,     &fci, nullptr, &r->in_flight_fence);
  }

  *out_renderer = r;
  return VKB_SUCCESS;
}

void vkb_renderer2d_destroy(VkbRenderer2D r) {
  if (!r) return;
  vkDeviceWaitIdle(r->device);
  vkDestroyFence(r->device,     r->in_flight_fence, nullptr);
  vkDestroySemaphore(r->device, r->render_finished,  nullptr);
  vkDestroySemaphore(r->device, r->image_available,  nullptr);
  vkFreeCommandBuffers(r->device, r->command_pool,
                       (uint32_t)r->command_buffers.size(),
                       r->command_buffers.data());
  vkDestroyCommandPool(r->device, r->command_pool, nullptr);
  vkUnmapMemory(r->device, r->vertex_memory);
  vkDestroyBuffer(r->device, r->vertex_buffer, nullptr);
  vkFreeMemory(r->device,   r->vertex_memory,  nullptr);
  vkDestroyPipeline(r->device,       r->pipeline,        nullptr);
  vkDestroyPipelineLayout(r->device, r->pipeline_layout, nullptr);
  destroy_swapchain(r);
  vkDestroyDevice(r->device, nullptr);
  vkDestroySurfaceKHR(r->instance, r->surface, nullptr);
  vkDestroyInstance(r->instance, nullptr);
  delete r;
}

int32_t vkb_renderer2d_begin_frame(VkbRenderer2D r) {
  if (!r) return VKB_ERROR_INVALID_ARG;
  vkWaitForFences(r->device, 1, &r->in_flight_fence, VK_TRUE, UINT64_MAX);
  vkResetFences(r->device, 1, &r->in_flight_fence);
  VkResult res = vkAcquireNextImageKHR(
      r->device, r->swapchain, UINT64_MAX,
      r->image_available, VK_NULL_HANDLE, &r->current_image);
  if (res == VK_ERROR_OUT_OF_DATE_KHR) return VKB_ERROR_SWAPCHAIN;
  r->in_frame = true;
  return VKB_SUCCESS;
}

int32_t vkb_renderer2d_submit_vertices(VkbRenderer2D       r,
                                        const VkbVertex2D*  vertices,
                                        uint32_t            vertex_count,
                                        const VkbMat4*      projection)
{
  if (!r || !vertices || !projection) return VKB_ERROR_INVALID_ARG;
  if (!r->in_frame) return VKB_SUCCESS;           /* beginFrame was skipped */
  if (vertex_count == 0 || (vertex_count % 4) != 0) return VKB_ERROR_INVALID_ARG;
  uint32_t clamped = std::min(vertex_count, r->max_vertices);

  /* Upload vertices */
  memcpy(r->vertex_mapped, vertices, sizeof(VkbVertex2D) * clamped);

  /* Record command buffer */
  uint32_t idx = r->current_image;
  VkCommandBuffer cmd = r->command_buffers[idx];

  VkCommandBufferBeginInfo begin = { VK_STRUCTURE_TYPE_COMMAND_BUFFER_BEGIN_INFO };
  begin.flags = VK_COMMAND_BUFFER_USAGE_ONE_TIME_SUBMIT_BIT;
  vkBeginCommandBuffer(cmd, &begin);

  VkClearValue clear = { {{0.05f, 0.05f, 0.08f, 1.0f}} };
  VkRenderPassBeginInfo rpbi = { VK_STRUCTURE_TYPE_RENDER_PASS_BEGIN_INFO };
  rpbi.renderPass        = r->render_pass;
  rpbi.framebuffer       = r->framebuffers[idx];
  rpbi.renderArea.offset = {0, 0};
  rpbi.renderArea.extent = r->sc_extent;
  rpbi.clearValueCount   = 1;
  rpbi.pClearValues      = &clear;

  vkCmdBeginRenderPass(cmd, &rpbi, VK_SUBPASS_CONTENTS_INLINE);
  vkCmdBindPipeline(cmd, VK_PIPELINE_BIND_POINT_GRAPHICS, r->pipeline);

  VkViewport vp = {};
  vp.width    = (float)r->sc_extent.width;
  vp.height   = (float)r->sc_extent.height;
  vp.minDepth = 0.0f;
  vp.maxDepth = 1.0f;
  vkCmdSetViewport(cmd, 0, 1, &vp);
  VkRect2D scissor = { {0,0}, r->sc_extent };
  vkCmdSetScissor(cmd, 0, 1, &scissor);

  /* Push constant: projection matrix */
  vkCmdPushConstants(cmd, r->pipeline_layout,
                     VK_SHADER_STAGE_VERTEX_BIT, 0, 64, projection->m);

  VkDeviceSize offset = 0;
  vkCmdBindVertexBuffers(cmd, 0, 1, &r->vertex_buffer, &offset);

  /* Draw quads: each quad = 4 vertices, indices 0,1,2,2,3,0 */
  uint32_t quad_count = clamped / 4;
  for (uint32_t q = 0; q < quad_count; ++q) {
    uint32_t base = q * 4;
    vkCmdDraw(cmd, 4, 1, base, 0); /* Triangle fan — see pipeline primitive topology */
  }

  vkCmdEndRenderPass(cmd);
  vkEndCommandBuffer(cmd);

  return VKB_SUCCESS;
}

int32_t vkb_renderer2d_end_frame(VkbRenderer2D r) {
  if (!r) return VKB_ERROR_INVALID_ARG;
  if (!r->in_frame) return VKB_SUCCESS;           /* beginFrame was skipped */
  r->in_frame = false;

  uint32_t idx = r->current_image;
  VkCommandBuffer cmd = r->command_buffers[idx];

  VkPipelineStageFlags wait_stage = VK_PIPELINE_STAGE_COLOR_ATTACHMENT_OUTPUT_BIT;
  VkSubmitInfo si = { VK_STRUCTURE_TYPE_SUBMIT_INFO };
  si.waitSemaphoreCount   = 1;
  si.pWaitSemaphores      = &r->image_available;
  si.pWaitDstStageMask    = &wait_stage;
  si.commandBufferCount   = 1;
  si.pCommandBuffers      = &cmd;
  si.signalSemaphoreCount = 1;
  si.pSignalSemaphores    = &r->render_finished;

  if (vkQueueSubmit(r->graphics_queue, 1, &si, r->in_flight_fence) != VK_SUCCESS)
    return VKB_ERROR_SWAPCHAIN;

  VkPresentInfoKHR pi = { VK_STRUCTURE_TYPE_PRESENT_INFO_KHR };
  pi.waitSemaphoreCount = 1;
  pi.pWaitSemaphores    = &r->render_finished;
  pi.swapchainCount     = 1;
  pi.pSwapchains        = &r->swapchain;
  pi.pImageIndices      = &idx;

  r->in_frame = false;
  VkResult res = vkQueuePresentKHR(r->present_queue, &pi);
  if (res == VK_ERROR_OUT_OF_DATE_KHR || res == VK_SUBOPTIMAL_KHR)
    return VKB_ERROR_SWAPCHAIN;
  return VKB_SUCCESS;
}

int32_t vkb_renderer2d_resize(VkbRenderer2D r, int32_t width, int32_t height) {
  if (!r) return VKB_ERROR_INVALID_ARG;
  vkDeviceWaitIdle(r->device);
  destroy_swapchain(r);
  return create_swapchain(r, width, height);
}

} // extern "C"

/* ---- private helpers ----------------------------------------------------- */

static int32_t create_swapchain(VkbRenderer2D r, int32_t width, int32_t height) {
  VkSurfaceCapabilitiesKHR caps;
  vkGetPhysicalDeviceSurfaceCapabilitiesKHR(r->physical_device, r->surface, &caps);

  uint32_t fmt_count = 0;
  vkGetPhysicalDeviceSurfaceFormatsKHR(r->physical_device, r->surface, &fmt_count, nullptr);
  std::vector<VkSurfaceFormatKHR> fmts(fmt_count);
  vkGetPhysicalDeviceSurfaceFormatsKHR(r->physical_device, r->surface, &fmt_count, fmts.data());
  VkSurfaceFormatKHR chosen = fmts[0];
  for (auto& f : fmts)
    if (f.format == VK_FORMAT_B8G8R8A8_SRGB &&
        f.colorSpace == VK_COLOR_SPACE_SRGB_NONLINEAR_KHR)
      { chosen = f; break; }
  r->sc_format = chosen.format;

  if (caps.currentExtent.width != UINT32_MAX) {
    r->sc_extent = caps.currentExtent;
  } else {
    r->sc_extent.width  = std::max(caps.minImageExtent.width,
                           std::min(caps.maxImageExtent.width,  (uint32_t)width));
    r->sc_extent.height = std::max(caps.minImageExtent.height,
                           std::min(caps.maxImageExtent.height, (uint32_t)height));
  }

  uint32_t img_count = caps.minImageCount + 1;
  if (caps.maxImageCount > 0) img_count = std::min(img_count, caps.maxImageCount);

  uint32_t families[2] = { r->gfx_family, r->prs_family };
  bool     same        = (r->gfx_family == r->prs_family);

  VkSwapchainCreateInfoKHR sci = { VK_STRUCTURE_TYPE_SWAPCHAIN_CREATE_INFO_KHR };
  sci.surface          = r->surface;
  sci.minImageCount    = img_count;
  sci.imageFormat      = chosen.format;
  sci.imageColorSpace  = chosen.colorSpace;
  sci.imageExtent      = r->sc_extent;
  sci.imageArrayLayers = 1;
  sci.imageUsage       = VK_IMAGE_USAGE_COLOR_ATTACHMENT_BIT;
  sci.imageSharingMode = same ? VK_SHARING_MODE_EXCLUSIVE : VK_SHARING_MODE_CONCURRENT;
  if (!same) { sci.queueFamilyIndexCount = 2; sci.pQueueFamilyIndices = families; }
  sci.preTransform   = caps.currentTransform;
  sci.compositeAlpha = VK_COMPOSITE_ALPHA_OPAQUE_BIT_KHR;
  sci.presentMode    = VK_PRESENT_MODE_FIFO_KHR;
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
    ivci.format   = chosen.format;
    ivci.components = {
      VK_COMPONENT_SWIZZLE_IDENTITY, VK_COMPONENT_SWIZZLE_IDENTITY,
      VK_COMPONENT_SWIZZLE_IDENTITY, VK_COMPONENT_SWIZZLE_IDENTITY
    };
    ivci.subresourceRange = { VK_IMAGE_ASPECT_COLOR_BIT, 0, 1, 0, 1 };
    vkCreateImageView(r->device, &ivci, nullptr, &r->sc_image_views[i]);
  }

  /* Render pass (only if not yet created) */
  if (r->render_pass == VK_NULL_HANDLE) {
    VkAttachmentDescription att = {};
    att.format         = chosen.format;
    att.samples        = VK_SAMPLE_COUNT_1_BIT;
    att.loadOp         = VK_ATTACHMENT_LOAD_OP_CLEAR;
    att.storeOp        = VK_ATTACHMENT_STORE_OP_STORE;
    att.stencilLoadOp  = VK_ATTACHMENT_LOAD_OP_DONT_CARE;
    att.stencilStoreOp = VK_ATTACHMENT_STORE_OP_DONT_CARE;
    att.initialLayout  = VK_IMAGE_LAYOUT_UNDEFINED;
    att.finalLayout    = VK_IMAGE_LAYOUT_PRESENT_SRC_KHR;
    VkAttachmentReference ref = { 0, VK_IMAGE_LAYOUT_COLOR_ATTACHMENT_OPTIMAL };
    VkSubpassDescription  sp  = {};
    sp.pipelineBindPoint       = VK_PIPELINE_BIND_POINT_GRAPHICS;
    sp.colorAttachmentCount    = 1;
    sp.pColorAttachments       = &ref;
    VkSubpassDependency dep = {};
    dep.srcSubpass    = VK_SUBPASS_EXTERNAL;
    dep.dstSubpass    = 0;
    dep.srcStageMask  = VK_PIPELINE_STAGE_COLOR_ATTACHMENT_OUTPUT_BIT;
    dep.srcAccessMask = 0;
    dep.dstStageMask  = VK_PIPELINE_STAGE_COLOR_ATTACHMENT_OUTPUT_BIT;
    dep.dstAccessMask = VK_ACCESS_COLOR_ATTACHMENT_WRITE_BIT;
    VkRenderPassCreateInfo rpci = { VK_STRUCTURE_TYPE_RENDER_PASS_CREATE_INFO };
    rpci.attachmentCount = 1;
    rpci.pAttachments    = &att;
    rpci.subpassCount    = 1;
    rpci.pSubpasses      = &sp;
    rpci.dependencyCount = 1;
    rpci.pDependencies   = &dep;
    vkCreateRenderPass(r->device, &rpci, nullptr, &r->render_pass);
  }

  r->framebuffers.resize(cnt);
  for (uint32_t i = 0; i < cnt; ++i) {
    VkFramebufferCreateInfo fci = { VK_STRUCTURE_TYPE_FRAMEBUFFER_CREATE_INFO };
    fci.renderPass      = r->render_pass;
    fci.attachmentCount = 1;
    fci.pAttachments    = &r->sc_image_views[i];
    fci.width           = r->sc_extent.width;
    fci.height          = r->sc_extent.height;
    fci.layers          = 1;
    vkCreateFramebuffer(r->device, &fci, nullptr, &r->framebuffers[i]);
  }

  return VKB_SUCCESS;
}

static void destroy_swapchain(VkbRenderer2D r) {
  for (auto fb : r->framebuffers)      vkDestroyFramebuffer(r->device, fb, nullptr);
  for (auto iv : r->sc_image_views)    vkDestroyImageView(r->device,   iv, nullptr);
  r->framebuffers.clear();
  r->sc_image_views.clear();
  r->sc_images.clear();
  if (r->swapchain != VK_NULL_HANDLE) {
    vkDestroySwapchainKHR(r->device, r->swapchain, nullptr);
    r->swapchain = VK_NULL_HANDLE;
  }
}

static VkShaderModule load_shader(VkDevice device, const char* path) {
  auto code = read_spv(path);
  if (code.empty()) {
    fprintf(stderr, "[VKB] Failed to read shader: %s\n", path);
    return VK_NULL_HANDLE;
  }
  VkShaderModuleCreateInfo ci = { VK_STRUCTURE_TYPE_SHADER_MODULE_CREATE_INFO };
  ci.codeSize = code.size();
  ci.pCode    = (uint32_t*)code.data();
  VkShaderModule m = VK_NULL_HANDLE;
  vkCreateShaderModule(device, &ci, nullptr, &m);
  return m;
}

static int32_t create_pipeline(VkbRenderer2D r,
                                const char* vert_path, const char* frag_path)
{
  VkShaderModule vert_mod = load_shader(r->device, vert_path);
  VkShaderModule frag_mod = load_shader(r->device, frag_path);
  if (!vert_mod || !frag_mod) {
    if (vert_mod) vkDestroyShaderModule(r->device, vert_mod, nullptr);
    if (frag_mod) vkDestroyShaderModule(r->device, frag_mod, nullptr);
    return VKB_ERROR_IO;
  }

  VkPipelineShaderStageCreateInfo stages[2] = {};
  stages[0].sType  = VK_STRUCTURE_TYPE_PIPELINE_SHADER_STAGE_CREATE_INFO;
  stages[0].stage  = VK_SHADER_STAGE_VERTEX_BIT;
  stages[0].module = vert_mod;
  stages[0].pName  = "main";
  stages[1].sType  = VK_STRUCTURE_TYPE_PIPELINE_SHADER_STAGE_CREATE_INFO;
  stages[1].stage  = VK_SHADER_STAGE_FRAGMENT_BIT;
  stages[1].module = frag_mod;
  stages[1].pName  = "main";

  /* Vertex input: VkbVertex2D = 2+4+2 floats = 32 bytes */
  VkVertexInputBindingDescription binding = {};
  binding.binding   = 0;
  binding.stride    = sizeof(VkbVertex2D);
  binding.inputRate = VK_VERTEX_INPUT_RATE_VERTEX;

  VkVertexInputAttributeDescription attrs[3] = {};
  attrs[0].location = 0; attrs[0].binding = 0;
  attrs[0].format   = VK_FORMAT_R32G32_SFLOAT;
  attrs[0].offset   = offsetof(VkbVertex2D, x);
  attrs[1].location = 1; attrs[1].binding = 0;
  attrs[1].format   = VK_FORMAT_R32G32B32A32_SFLOAT;
  attrs[1].offset   = offsetof(VkbVertex2D, r);
  attrs[2].location = 2; attrs[2].binding = 0;
  attrs[2].format   = VK_FORMAT_R32G32_SFLOAT;
  attrs[2].offset   = offsetof(VkbVertex2D, u);

  VkPipelineVertexInputStateCreateInfo vi = {
    VK_STRUCTURE_TYPE_PIPELINE_VERTEX_INPUT_STATE_CREATE_INFO };
  vi.vertexBindingDescriptionCount   = 1;
  vi.pVertexBindingDescriptions      = &binding;
  vi.vertexAttributeDescriptionCount = 3;
  vi.pVertexAttributeDescriptions    = attrs;

  VkPipelineInputAssemblyStateCreateInfo ia = {
    VK_STRUCTURE_TYPE_PIPELINE_INPUT_ASSEMBLY_STATE_CREATE_INFO };
  ia.topology = VK_PRIMITIVE_TOPOLOGY_TRIANGLE_FAN;

  VkPipelineViewportStateCreateInfo vps = {
    VK_STRUCTURE_TYPE_PIPELINE_VIEWPORT_STATE_CREATE_INFO };
  vps.viewportCount = 1;
  vps.scissorCount  = 1;

  VkPipelineRasterizationStateCreateInfo rast = {
    VK_STRUCTURE_TYPE_PIPELINE_RASTERIZATION_STATE_CREATE_INFO };
  rast.polygonMode = VK_POLYGON_MODE_FILL;
  rast.cullMode    = VK_CULL_MODE_NONE;
  rast.frontFace   = VK_FRONT_FACE_CLOCKWISE;
  rast.lineWidth   = 1.0f;

  VkPipelineMultisampleStateCreateInfo ms = {
    VK_STRUCTURE_TYPE_PIPELINE_MULTISAMPLE_STATE_CREATE_INFO };
  ms.rasterizationSamples = VK_SAMPLE_COUNT_1_BIT;

  VkPipelineColorBlendAttachmentState blend_att = {};
  blend_att.blendEnable         = VK_TRUE;
  blend_att.srcColorBlendFactor = VK_BLEND_FACTOR_SRC_ALPHA;
  blend_att.dstColorBlendFactor = VK_BLEND_FACTOR_ONE_MINUS_SRC_ALPHA;
  blend_att.colorBlendOp        = VK_BLEND_OP_ADD;
  blend_att.srcAlphaBlendFactor = VK_BLEND_FACTOR_ONE;
  blend_att.dstAlphaBlendFactor = VK_BLEND_FACTOR_ZERO;
  blend_att.alphaBlendOp        = VK_BLEND_OP_ADD;
  blend_att.colorWriteMask      = VK_COLOR_COMPONENT_R_BIT | VK_COLOR_COMPONENT_G_BIT
                                 | VK_COLOR_COMPONENT_B_BIT | VK_COLOR_COMPONENT_A_BIT;

  VkPipelineColorBlendStateCreateInfo blend = {
    VK_STRUCTURE_TYPE_PIPELINE_COLOR_BLEND_STATE_CREATE_INFO };
  blend.attachmentCount = 1;
  blend.pAttachments    = &blend_att;

  VkDynamicState dyn_states[] = { VK_DYNAMIC_STATE_VIEWPORT, VK_DYNAMIC_STATE_SCISSOR };
  VkPipelineDynamicStateCreateInfo dyn = {
    VK_STRUCTURE_TYPE_PIPELINE_DYNAMIC_STATE_CREATE_INFO };
  dyn.dynamicStateCount = 2;
  dyn.pDynamicStates    = dyn_states;

  /* Push constant: mat4 projection (64 bytes) */
  VkPushConstantRange pc = {};
  pc.stageFlags = VK_SHADER_STAGE_VERTEX_BIT;
  pc.offset     = 0;
  pc.size       = 64;

  VkPipelineLayoutCreateInfo plci = {
    VK_STRUCTURE_TYPE_PIPELINE_LAYOUT_CREATE_INFO };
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
  gpci.pColorBlendState    = &blend;
  gpci.pDynamicState       = &dyn;
  gpci.layout              = r->pipeline_layout;
  gpci.renderPass          = r->render_pass;
  gpci.subpass             = 0;

  vkCreateGraphicsPipelines(r->device, VK_NULL_HANDLE, 1, &gpci, nullptr, &r->pipeline);

  vkDestroyShaderModule(r->device, vert_mod, nullptr);
  vkDestroyShaderModule(r->device, frag_mod, nullptr);

  return r->pipeline != VK_NULL_HANDLE ? VKB_SUCCESS : VKB_ERROR_INIT;
}
