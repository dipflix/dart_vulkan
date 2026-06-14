cmake_minimum_required(VERSION 3.21)
project(vulkan_bridge CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_POSITION_INDEPENDENT_CODE ON)

# ---------------------------------------------------------------------------
# Vulkan
# ---------------------------------------------------------------------------
find_package(Vulkan REQUIRED)

# ---------------------------------------------------------------------------
# GLFW — fetched automatically; skip on Android / iOS where we don't need it.
# ---------------------------------------------------------------------------
if(NOT ANDROID AND NOT IOS)
  include(FetchContent)
  FetchContent_Declare(
    glfw
    GIT_REPOSITORY https://github.com/glfw/glfw.git
    GIT_TAG        3.4
    GIT_SHALLOW    TRUE
  )
  set(GLFW_BUILD_DOCS     OFF CACHE BOOL "" FORCE)
  set(GLFW_BUILD_TESTS    OFF CACHE BOOL "" FORCE)
  set(GLFW_BUILD_EXAMPLES OFF CACHE BOOL "" FORCE)

  FetchContent_MakeAvailable(glfw)
endif()

# ---------------------------------------------------------------------------
# Shader compilation
# Requires glslc from the Vulkan SDK.  Outputs .spv files to assets/shaders/.
# Run manually: cmake --build build --target compile_shaders
# ---------------------------------------------------------------------------
find_program(GLSLC glslc
  HINTS
    $ENV{VULKAN_SDK}/bin
    "$ENV{VULKAN_SDK}/Bin"
    /usr/bin
    /usr/local/bin
)

set(SHADER_OUTPUT_DIR "${CMAKE_SOURCE_DIR}/../assets/shaders")
file(MAKE_DIRECTORY "${SHADER_OUTPUT_DIR}")

if(GLSLC)
  add_custom_command(
    OUTPUT  "${SHADER_OUTPUT_DIR}/sprite.vert.spv"
    COMMAND ${GLSLC} "${CMAKE_CURRENT_SOURCE_DIR}/shaders/sprite.vert"
                    -o "${SHADER_OUTPUT_DIR}/sprite.vert.spv"
    DEPENDS "${CMAKE_CURRENT_SOURCE_DIR}/shaders/sprite.vert"
    COMMENT "Compiling sprite.vert → sprite.vert.spv"
  )
  add_custom_command(
    OUTPUT  "${SHADER_OUTPUT_DIR}/sprite.frag.spv"
    COMMAND ${GLSLC} "${CMAKE_CURRENT_SOURCE_DIR}/shaders/sprite.frag"
                    -o "${SHADER_OUTPUT_DIR}/sprite.frag.spv"
    DEPENDS "${CMAKE_CURRENT_SOURCE_DIR}/shaders/sprite.frag"
    COMMENT "Compiling sprite.frag → sprite.frag.spv"
  )
  add_custom_command(
    OUTPUT  "${SHADER_OUTPUT_DIR}/mesh3d.vert.spv"
    COMMAND ${GLSLC} "${CMAKE_CURRENT_SOURCE_DIR}/shaders/mesh3d.vert"
                    -o "${SHADER_OUTPUT_DIR}/mesh3d.vert.spv"
    DEPENDS "${CMAKE_CURRENT_SOURCE_DIR}/shaders/mesh3d.vert"
    COMMENT "Compiling mesh3d.vert → mesh3d.vert.spv"
  )
  add_custom_command(
    OUTPUT  "${SHADER_OUTPUT_DIR}/mesh3d.frag.spv"
    COMMAND ${GLSLC} "${CMAKE_CURRENT_SOURCE_DIR}/shaders/mesh3d.frag"
                    -o "${SHADER_OUTPUT_DIR}/mesh3d.frag.spv"
    DEPENDS "${CMAKE_CURRENT_SOURCE_DIR}/shaders/mesh3d.frag"
    COMMENT "Compiling mesh3d.frag → mesh3d.frag.spv"
  )
  add_custom_target(compile_shaders ALL DEPENDS
    "${SHADER_OUTPUT_DIR}/sprite.vert.spv"
    "${SHADER_OUTPUT_DIR}/sprite.frag.spv"
    "${SHADER_OUTPUT_DIR}/mesh3d.vert.spv"
    "${SHADER_OUTPUT_DIR}/mesh3d.frag.spv"
  )
else()
  message(WARNING "[VKB] glslc not found — compile shaders manually:\n"
                  "  glslc native/shaders/sprite.vert -o assets/shaders/sprite.vert.spv\n"
                  "  glslc native/shaders/sprite.frag -o assets/shaders/sprite.frag.spv")
endif()

# ---------------------------------------------------------------------------
# Low-level Vulkan bridge (instance / device / surface / swapchain)
# Lives in its own Dart package — pull in via add_subdirectory.
# ---------------------------------------------------------------------------
add_subdirectory(
  "${CMAKE_SOURCE_DIR}/../packages/vulkan_bridge/native"
  "${CMAKE_BINARY_DIR}/vulkan_bridge"
)

# ---------------------------------------------------------------------------
# High-level game library (window + 2D/3D renderer)
# ---------------------------------------------------------------------------
if(NOT ANDROID AND NOT IOS)
  add_library(vkb_game SHARED
    src/vkb_window.cpp
    src/vkb_renderer2d.cpp
    src/vkb_renderer3d.cpp
  )
  target_include_directories(vkb_game PRIVATE include
    "${CMAKE_SOURCE_DIR}/../packages/vulkan_bridge/native/include"
  )
  target_link_libraries(vkb_game PRIVATE Vulkan::Vulkan glfw)

  if(APPLE)
    target_link_libraries(vkb_game PRIVATE
      "-framework Metal" "-framework QuartzCore" "-framework Foundation"
      "-framework Cocoa" "-framework IOKit"
    )
    target_compile_definitions(vkb_game PRIVATE VK_USE_PLATFORM_METAL_EXT)
  endif()

  if(UNIX AND NOT APPLE)
    find_package(PkgConfig REQUIRED)
    pkg_check_modules(XCB xcb)
    if(XCB_FOUND)
      target_include_directories(vkb_game PRIVATE ${XCB_INCLUDE_DIRS})
      target_link_libraries(vkb_game PRIVATE ${XCB_LIBRARIES})
    endif()
    option(VKB_USE_WAYLAND "Build with Wayland surface support" OFF)
    if(VKB_USE_WAYLAND)
      pkg_check_modules(WAYLAND REQUIRED wayland-client)
      target_include_directories(vkb_game PRIVATE ${WAYLAND_INCLUDE_DIRS})
      target_link_libraries(vkb_game PRIVATE ${WAYLAND_LIBRARIES})
      target_compile_definitions(vkb_game PRIVATE VKB_USE_WAYLAND)
    endif()
  endif()

  if(GLSLC)
    add_dependencies(vkb_game compile_shaders)
  endif()
endif()

# ---------------------------------------------------------------------------
# Output directory — sibling to lib/native/ for easy dart run discovery
# ---------------------------------------------------------------------------
foreach(tgt vulkan_bridge vkb_game)
  if(TARGET ${tgt})
    # For single-config generators (Linux/macOS Makefiles)
    set_target_properties(${tgt} PROPERTIES
      LIBRARY_OUTPUT_DIRECTORY "${CMAKE_SOURCE_DIR}/../lib/native"
      RUNTIME_OUTPUT_DIRECTORY "${CMAKE_SOURCE_DIR}/../lib/native"
    )
    # For multi-config generators (Visual Studio, Xcode) — each config
    # would create a subdirectory otherwise (Release/, Debug/, …)
    foreach(cfg Release Debug RelWithDebInfo MinSizeRel)
      set_target_properties(${tgt} PROPERTIES
        "LIBRARY_OUTPUT_DIRECTORY_${cfg}" "${CMAKE_SOURCE_DIR}/../lib/native"
        "RUNTIME_OUTPUT_DIRECTORY_${cfg}" "${CMAKE_SOURCE_DIR}/../lib/native"
      )
    endforeach()
  endif()
endforeach()
