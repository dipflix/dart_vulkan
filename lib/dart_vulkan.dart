/// dart_vulkan — Dart + Vulkan cross-platform 3-D game library.
///
/// ## Quick start
/// ```dart
/// import 'package:dart_vulkan/dart_vulkan.dart';
///
/// class MyGame extends Game {
///   late Mesh _cube;
///
///   @override
///   Future<void> onLoad() async => _cube = Mesh.cube();
///
///   @override
///   void onRender(Renderer3D r, Camera camera, double aspect) {
///     r.drawMesh(_cube, mvp: camera.viewProjection(aspect));
///   }
/// }
///
/// void main() => MyGame().run(title: 'My 3D Game', width: 1280, height: 720);
/// ```
library;

// ---- High-level game API ---------------------------------------------------
export 'src/game.dart' show Game;
export 'src/renderer3d.dart' show Renderer3D, GpuInfo, InstanceBuffer;
export 'src/renderer2d.dart' show Renderer2D;
export 'src/input.dart' show Input, Key, MouseButton;
export 'src/input_rx.dart' show RxInput, KeyEvent, MouseButtonEvent;
export 'src/fps_camera.dart' show FpsCamera;
export 'src/game_window.dart' show GameWindow, CursorMode;
export 'src/color.dart' show Color;
export 'src/project_scaffolder.dart'
    show
        VulkanProjectScaffolder,
        VulkanProjectScaffoldResult,
        VulkanProjectType;

// ---- 3-D scene objects -----------------------------------------------------
export 'src/mesh.dart' show Mesh, Vertex3D;
export 'src/camera.dart' show Camera;
export 'src/transform3d.dart' show Transform3D;

// ---- Scene graph (editor + runtime) ----------------------------------------
export 'src/scene/scene_node.dart' show SceneNode, MeshType;
export 'src/scene/scene.dart' show Scene;
export 'src/scene/behaviour.dart'
    show
        Behaviour,
        NodeProxy,
        GameScript,
        GameScriptFactory,
        ProjectScriptRegistry,
        ProjectScriptBehaviour,
        RotateBehaviour,
        BounceBehaviour,
        OrbitBehaviour;

// ---- Editor utilities -------------------------------------------------------
export 'src/editor/gizmo.dart' show EditorGizmos;
export 'src/editor/ray_cast.dart' show RayCaster;
export 'src/editor/undo_stack.dart' show UndoStack, UndoEntry, UndoKind;
export 'src/editor/editor_selection.dart' show EditorSelection;

// ---- Math ------------------------------------------------------------------
export 'src/math/vec2.dart' show Vec2;
export 'src/math/vec3.dart' show Vec3;
export 'src/math/mat4.dart' show Mat4;

// ---- Low-level Vulkan wrappers (advanced) ----------------------------------
export 'package:vulkan_bridge/vulkan_bridge.dart'
    show
        loadVulkanBridge,
        VulkanBridgeBindings,
        VulkanException,
        VulkanInstance,
        makeApiVersion,
        VulkanPhysicalDevice,
        VulkanPhysicalDeviceInfo,
        VulkanDevice,
        VulkanSurface,
        VulkanSwapchain,
        VulkanSwapchainInfo,
        VulkanDeviceType;
