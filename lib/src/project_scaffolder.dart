import 'dart:io';

import 'package:path/path.dart' as p;

enum VulkanProjectType { twoD, threeD }

class VulkanProjectScaffoldResult {
  final Directory directory;
  final ProcessResult? pubGetResult;

  const VulkanProjectScaffoldResult({
    required this.directory,
    this.pubGetResult,
  });

  bool get pubGetSucceeded =>
      pubGetResult == null || pubGetResult!.exitCode == 0;
}

/// Creates the same project structure used by the `vulkan_create` CLI.
abstract final class VulkanProjectScaffolder {
  static Future<VulkanProjectScaffoldResult> create({
    required String name,
    required String directoryPath,
    VulkanProjectType type = VulkanProjectType.twoD,
    bool runPubGet = true,
  }) async {
    if (!RegExp(r'^[a-z][a-z0-9_]*$').hasMatch(name)) {
      throw const FormatException(
        'Project name must be lowercase_with_underscores.',
      );
    }

    final directory = Directory(p.normalize(p.absolute(directoryPath)));
    if (directory.existsSync()) {
      throw FileSystemException(
        'Project directory already exists',
        directory.path,
      );
    }

    directory.createSync(recursive: true);
    Directory(p.join(directory.path, 'bin')).createSync();

    _write(p.join(directory.path, 'pubspec.yaml'), _pubspec(name));
    _write(p.join(directory.path, 'analysis_options.yaml'), _analysisOptions());
    _write(p.join(directory.path, '.gitignore'), _gitignore());
    _write(p.join(directory.path, 'README.md'), _readme(name, type));
    _write(
      p.join(directory.path, 'bin', 'main.dart'),
      type == VulkanProjectType.threeD ? _main3d(name) : _main2d(name),
    );

    ProcessResult? pubGetResult;
    if (runPubGet) {
      try {
        pubGetResult = await Process.run(
          'dart',
          ['pub', 'get'],
          workingDirectory: directory.path,
          runInShell: true,
        );
      } on ProcessException catch (error) {
        pubGetResult = ProcessResult(0, 127, '', error.message);
      }
    }

    return VulkanProjectScaffoldResult(
      directory: directory,
      pubGetResult: pubGetResult,
    );
  }

  static void _write(String path, String content) {
    File(path).writeAsStringSync(content);
  }

  static String _pubspec(String name) =>
      '''
name: $name
description: A Vulkan project built with dart_vulkan.
version: 0.1.0
publish_to: none

environment:
  sdk: ^3.11.4

dependencies:
  dart_vulkan:
    git:
      url: https://github.com/dipflix/dart_vulkan.git
      ref: main

dev_dependencies:
  lints: ^6.0.0
''';

  static String _analysisOptions() => '''
include: package:lints/recommended.yaml

analyzer:
  errors:
    unused_import: warning
''';

  static String _gitignore() => '''
.dart_tool/
.packages
pubspec.lock
build/
lib/native/
''';

  static String _readme(String name, VulkanProjectType type) =>
      '''
# $name

A ${type == VulkanProjectType.threeD ? '3D' : '2D'} Vulkan game built with
[`dart_vulkan`](https://github.com/dipflix/dart_vulkan).

## Run

```bash
dart pub get
dart run bin/main.dart
```
''';

  static String _main2d(String name) =>
      '''
import 'package:dart_vulkan/dart_vulkan.dart';

void main() => ${_className(name)}().run(
      title: '$name',
      width: 1280,
      height: 720,
    );

class ${_className(name)} extends Game {
  double _x = 100;
  double _y = 100;
  static const _speed = 200.0;

  @override
  Future<void> onLoad() async {}

  @override
  void onUpdate(double dt) {
    if (Input.isKeyDown(Key.arrowLeft)) _x -= _speed * dt;
    if (Input.isKeyDown(Key.arrowRight)) _x += _speed * dt;
    if (Input.isKeyDown(Key.arrowUp)) _y -= _speed * dt;
    if (Input.isKeyDown(Key.arrowDown)) _y += _speed * dt;
  }

  @override
  void onRender(Renderer2D renderer) {
    renderer.drawRect(0, 0, 1280, 720, const Color(0.1, 0.1, 0.15));
    renderer.drawRect(_x, _y, 64, 64, const Color(0.2, 0.6, 1.0));
  }
}
''';

  static String _main3d(String name) =>
      '''
import 'package:dart_vulkan/dart_vulkan.dart';

void main() => ${_className(name)}().run(
      title: '$name',
      width: 1280,
      height: 720,
    );

class ${_className(name)} extends Game {
  late Mesh _cube;
  late Mesh _floor;
  final _camera = FpsCamera(position: const Vec3(0, 2, 8));
  double _time = 0;

  @override
  Future<void> onLoad() async {
    _cube = Mesh.box(
      w: 2,
      h: 2,
      d: 2,
      color: const Color(0.2, 0.6, 1.0),
    );
    _floor = Mesh.checkerboard(
      tilesX: 20,
      tilesZ: 20,
      tileSize: 2,
      colorA: const Color(0.15, 0.16, 0.17),
      colorB: const Color(0.22, 0.22, 0.24),
    );
    _camera.activate();
    window.setCursorMode(CursorMode.captured);
  }

  @override
  void onUpdate(double dt) {
    _time += dt;
    _camera.update(dt);
    if (Input.isKeyDown(Key.escape)) {
      window.setCursorMode(CursorMode.normal);
    }
  }

  @override
  void onRender(Renderer3D renderer, Camera _, double aspect) {
    final camera = _camera.toCamera(
      fovDegrees: 70,
      near: 0.05,
      far: 500,
    );
    final viewProjection = camera.viewProjection(aspect);

    renderer.drawMesh(
      _floor,
      mvp: viewProjection * Transform3D().modelMatrix(),
    );

    final transform = Transform3D(
      position: const Vec3(0, 1, 0),
      rotationDeg: Vec3(0, _time * 45, 0),
    );
    renderer.drawMesh(
      _cube,
      mvp: viewProjection * transform.modelMatrix(),
      normalMat: transform.normalMatrix(),
    );
  }
}
''';

  static String _className(String name) {
    return name
        .split('_')
        .map((word) => word[0].toUpperCase() + word.substring(1))
        .join();
  }
}
