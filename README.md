# dart_vulkan

An experimental cross-platform graphics engine built with **Dart** and
**Vulkan**. The project combines a high-level Dart API, a native C++17
renderer, an FFI bridge, GLFW windowing, Dear ImGui/ImGuizmo, and Flutter
integration.

> This project is under active development and is not yet intended for
> production use.

## Features

- Vulkan-based 2D and 3D rendering;
- a game loop built around the `Game` class;
- procedural meshes: cubes, boxes, spheres, planes, grids, and checkerboards;
- cameras, transformation matrices, and a ready-to-use FPS camera;
- RGBA8 textures and texture atlases;
- keyboard and mouse input, including a reactive RxDart API;
- Vulkan-capable GPU enumeration and selection;
- offscreen rendering and pixel readback;
- hierarchical scenes with JSON serialization;
- Dear ImGui and ImGuizmo integration;
- a scene editor with object selection, transform gizmos, undo, play mode,
  and scene saving;
- a Flutter widget for displaying Vulkan content beneath regular Flutter UI;
- the low-level `vulkan_bridge` package for direct Vulkan access through FFI.

## Demos

The repository contains three standalone applications:

| Command | Description |
| --- | --- |
| `dart run bin/dart_vulkan.dart` | 3D FPS scene with procedural objects |
| `dart run bin/editor.dart` | ImGui and ImGuizmo scene editor |
| `dart run bin/minecraft.dart` | Voxel sandbox with chunks, terrain generation, and editable blocks |

A Flutter example with Vulkan rendering, GPU selection, and benchmark controls
is available in `packages/flutter_vulkan/example`.

## Requirements

- [Dart SDK](https://dart.dev/get-dart) `3.11.4` or newer;
- [Vulkan SDK](https://vulkan.lunarg.com/) with headers and the `glslc`
  shader compiler;
- CMake `3.21` or newer;
- a C++17-compatible compiler:
  - Visual Studio 2022 or Build Tools on Windows;
  - GCC or Clang on Linux;
  - Clang and MoltenVK on macOS;
- Git, used by CMake to fetch GLFW, Dear ImGui, and ImGuizmo.

The `VULKAN_SDK` environment variable should point to the installed Vulkan
SDK. Vulkan and XCB development headers are also required on Linux.

## Quick Start

Install the Dart dependencies:

```bash
dart pub get
```

Build the native libraries and compile the SPIR-V shaders.

Windows:

```powershell
.\scripts\build_native.ps1
```

Linux or macOS:

```bash
chmod +x scripts/build_native.sh
./scripts/build_native.sh
```

Run the main demo:

```bash
dart run bin/dart_vulkan.dart
```

Use the following commands for a debug build:

```powershell
.\scripts\build_native.ps1 -Debug
```

```bash
./scripts/build_native.sh --debug
```

The build scripts place native libraries in `lib/native` and compiled shaders
in `assets/shaders`.

## Minimal Example

```dart
import 'package:dart_vulkan/dart_vulkan.dart';

class CubeGame extends Game {
  late final Mesh cube;
  double angle = 0;

  @override
  Future<void> onLoad() async {
    cube = Mesh.cube(size: 1.5);
    camera.position = const Vec3(0, 1.5, 5);
  }

  @override
  void onUpdate(double dt) {
    angle += 45 * dt;
  }

  @override
  void onRender(Renderer3D renderer, Camera camera, double aspect) {
    final transform = Transform3D(
      rotationDeg: Vec3(angle, angle, 0),
    );
    final mvp = camera.viewProjection(aspect) * transform.modelMatrix();

    renderer.drawMesh(
      cube,
      mvp: mvp,
      normalMat: transform.normalMatrix(),
    );
  }
}

void main() {
  CubeGame().run(title: 'Vulkan Cube');
}
```

The `Game` class creates the window and Vulkan renderer, loads shaders,
handles swapchain resizing, and invokes the following lifecycle methods:

- `onLoad()` loads resources before the game loop starts;
- `onUpdate(dt)` updates game state every frame;
- `onRender(renderer, camera, aspect)` submits rendering commands;
- `onImGui()` builds the Dear ImGui interface;
- `onResize(width, height)` handles window size changes.

## Architecture

```text
dart_vulkan/
├── bin/                         # demos, editor, and voxel sandbox
├── lib/
│   ├── dart_vulkan.dart         # public Dart API
│   ├── native/                  # compiled dynamic libraries
│   └── src/
│       ├── ffi/                 # FFI bindings
│       ├── math/                # Vec2, Vec3, Mat4
│       ├── scene/               # scenes and scene nodes
│       ├── editor/              # gizmos, picking, undo, selection
│       ├── game.dart            # game loop
│       ├── renderer2d.dart      # 2D quad renderer
│       └── renderer3d.dart      # 3D mesh renderer
├── native/
│   ├── include/                 # public C API
│   ├── shaders/                 # GLSL shaders
│   ├── src/                     # C++17, Vulkan, GLFW, and ImGui
│   └── CMakeLists.txt
├── packages/
│   ├── vulkan_bridge/           # low-level Vulkan FFI package
│   └── flutter_vulkan/          # Flutter plugin and example
├── assets/shaders/              # compiled SPIR-V files
├── scripts/                     # native build scripts
└── test/
```

The native code is divided into two main libraries:

| Library | Purpose |
| --- | --- |
| `vulkan_bridge` | Vulkan instance, physical device, logical device, surface, and swapchain wrappers |
| `vkb_game` | GLFW windowing, input, 2D/3D renderers, ImGui, and ImGuizmo |

Use the following import as the main entry point for Dart applications:

```dart
import 'package:dart_vulkan/dart_vulkan.dart';
```

## Scene Editor

The editor loads `scene.json` from the project root and supports:

- object hierarchy;
- single and multiple object selection;
- translation, rotation, and scaling through ImGuizmo;
- adding, removing, and duplicating objects;
- undo history;
- scene saving;
- play mode.

Main keyboard shortcuts:

| Shortcut | Action |
| --- | --- |
| `RMB + WASD` | Move the editor camera |
| `Shift + LMB` | Add or remove an object from the selection |
| `N` | Add a cube |
| `Delete` | Delete selected objects |
| `Ctrl + D` | Duplicate the primary selected object |
| `Ctrl + Z` | Undo the last action |
| `Ctrl + S` | Save `scene.json` |
| `F` | Focus the camera on the selected object |
| `F5` or `P` | Toggle play mode |

## Flutter

The `packages/flutter_vulkan` package provides `VulkanGameView`. Regular
Flutter widgets can be placed above it using a `Stack`.

The current implementation supports:

- **Android**: Vulkan renders into a native `SurfaceView`;
- **Windows**: an offscreen Vulkan renderer is exposed as a Flutter `Texture`.

Other Flutter platforms are not implemented yet. Desktop applications without
Flutter use GLFW and target Windows, Linux, and macOS.

Run the Flutter example:

```bash
cd packages/flutter_vulkan/example
flutter pub get
flutter run
```

## Development

Run static analysis and tests:

```bash
dart analyze
dart test
```

## Technology Stack

- Dart FFI;
- Vulkan;
- C++17;
- CMake;
- GLFW;
- Dear ImGui;
- ImGuizmo;
- Flutter;
- RxDart;
- GLSL and SPIR-V.

## License

No license is currently included in the repository. Add a `LICENSE` file
before distributing the project or using it in third-party products.
