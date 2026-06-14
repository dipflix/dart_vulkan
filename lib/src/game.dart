import 'dart:ffi' as ffi;
import 'dart:io' show File, Platform;
import 'package:path/path.dart' as path;

import 'camera.dart';
import 'ffi/game_bindings.dart';
import 'ffi/renderer3d_bindings.dart';
import 'game_window.dart';
import 'imgui.dart';
import 'input.dart';
import 'input_rx.dart';
import 'renderer3d.dart';

/// Base class for a dart_vulkan 3-D game.
///
/// ```dart
/// class MyGame extends Game {
///   late Mesh _cube;
///
///   @override
///   Future<void> onLoad() async {
///     _cube = Mesh.cube();
///   }
///
///   @override
///   void onUpdate(double dt) { /* physics, input … */ }
///
///   @override
///   void onRender(Renderer3D r, Camera camera, double aspect) {
///     final mvp = camera.viewProjection(aspect) * transform.modelMatrix();
///     r.drawMesh(_cube, mvp: mvp);
///   }
/// }
///
/// void main() => MyGame().run();
/// ```
abstract class Game {
  late GameWindow    _window;
  late Renderer3D    _renderer;
  late GameBindings  _gameBindings;
  late Renderer3DBindings _r3dBindings;

  final camera = Camera();

  /// Override to load assets before the game loop starts.
  Future<void> onLoad() async {}

  /// Called every frame. [dt] is elapsed seconds since the previous frame.
  void onUpdate(double dt) {}

  /// Issue all draw calls here.
  /// [aspect] is `width / height` of the current window.
  void onRender(Renderer3D renderer, Camera camera, double aspect) {}

  /// Called when the window is resized.
  void onResize(int width, int height) {}

  /// Override to draw Dear ImGui panels each frame.
  /// Called between [onRender] and [Renderer3D.endFrame].
  void onImGui() {}

  // ---- Entry point --------------------------------------------------------

  Future<void> run({
    String title  = 'dart_vulkan 3D',
    int    width  = 1280,
    int    height = 720,
  }) async {
    final lib  = _openGameLib();
    _gameBindings = GameBindings(lib);
    _r3dBindings  = Renderer3DBindings(lib);
    ImGui.init(lib);
    if (!ImGui.available) {
      // ignore: avoid_print
      print('\n[dart_vulkan] *** ImGui UI disabled — vkb_game.dll was built without ImGui ***');
      // ignore: avoid_print
      print('[dart_vulkan] Rebuild native libs to enable editor panels:');
      // ignore: avoid_print
      print('[dart_vulkan]   Windows : .\\scripts\\build_native.ps1');
      // ignore: avoid_print
      print('[dart_vulkan]   Linux/macOS: ./scripts/build_native.sh\n');
    }

    _window = GameWindow.create(_gameBindings, lib,
        title: title, width: width, height: height);

    final shaderDir = _shaderDir();
    _renderer = Renderer3D.create(
      _r3dBindings,
      // The 3-D renderer takes the raw GLFWwindow* pointer directly.
      _glfwHandle(lib, _window),
      vertSpvPath: path.join(shaderDir, 'mesh3d.vert.spv'),
      fragSpvPath: path.join(shaderDir, 'mesh3d.frag.spv'),
    );

    // NOTE: resize is NOT wired via a callback here.
    // GameWindow's own _resizeCb already tracks width/height.
    // We handle swapchain rebuild in the game loop (see below), which
    // avoids the deadlock that occurs when vkDeviceWaitIdle is called
    // from inside glfwPollEvents on Windows.

    await onLoad();

    var lastTime = DateTime.now().microsecondsSinceEpoch;

    // Stream.periodic(Duration.zero) yields to the Dart event loop between
    // every frame.  This ensures that NativeCallable.listener callbacks
    // (keyboard / mouse) queued during pollEvents() are processed before
    // onUpdate reads RxInput.currentKeys.
    await for (final _ in Stream.periodic(Duration.zero)) {
      if (_window.shouldClose) break;

      _window.pollEvents();

      // After pollEvents, give the event loop one microtask cycle so that
      // any pending async callbacks (listener-based) can execute.
      await Future.microtask(() {});

      final now = DateTime.now().microsecondsSinceEpoch;
      final dt  = (now - lastTime) / 1e6;
      lastTime  = now;

      onUpdate(dt);

      final w = _window.width;
      final h = _window.height;
      if (w > 0 && h > 0) {
        if (_renderer.beginFrame()) {
          onRender(_renderer, camera, w / h.toDouble());
          onImGui();
          _renderer.endFrame();
        }
        if (_renderer.needsResize) {
          _renderer.onResize(w, h);
          onResize(w, h);
        }
      }

      Input.endFrame();
      RxInput.endFrame();
    }

    _renderer.dispose();
    _window.dispose();
  }

  // ---- Accessors ----------------------------------------------------------
  GameWindow get window   => _window;
  Renderer3D get renderer => _renderer;
}

// ---- Helpers ---------------------------------------------------------------

/// Gets the raw GLFWwindow* from the window handle via vkb_window_get_glfw_handle.
ffi.Pointer<ffi.Void> _glfwHandle(ffi.DynamicLibrary lib, GameWindow window) {
  final fn = lib.lookupFunction<
    ffi.Pointer<ffi.Void> Function(ffi.Pointer<ffi.Void>),
    ffi.Pointer<ffi.Void> Function(ffi.Pointer<ffi.Void>)
  >('vkb_window_get_glfw_handle');
  return fn(window.handle.cast());
}

ffi.DynamicLibrary _openGameLib() {
  if (Platform.isWindows) return ffi.DynamicLibrary.open(_resolveLib('vkb_game.dll'));
  if (Platform.isLinux)   return ffi.DynamicLibrary.open(_resolveLib('libvkb_game.so'));
  if (Platform.isMacOS)   return ffi.DynamicLibrary.open(_resolveLib('libvkb_game.dylib'));
  if (Platform.isIOS || Platform.isAndroid) return ffi.DynamicLibrary.process();
  throw UnsupportedError('Unsupported platform: ${Platform.operatingSystem}');
}

String _resolveLib(String filename) {
  final scriptDir = path.dirname(Platform.script.toFilePath());
  final pkgRoot   = path.normalize(path.join(scriptDir, '..'));
  final nativeDir = path.join(pkgRoot, 'lib', 'native');
  final flat      = path.join(nativeDir, filename);
  if (File(flat).existsSync()) return flat;
  for (final cfg in ['Release', 'RelWithDebInfo', 'Debug']) {
    final sub = path.join(nativeDir, cfg, filename);
    if (File(sub).existsSync()) return sub;
  }
  return flat;
}

String _shaderDir() {
  final scriptDir = path.dirname(Platform.script.toFilePath());
  final pkgRoot   = path.normalize(path.join(scriptDir, '..'));
  return path.join(pkgRoot, 'assets', 'shaders');
}
