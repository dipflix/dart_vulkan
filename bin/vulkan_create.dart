import 'dart:io';

const _usage = '''
Usage: vulkan_create <project_name> [options]

Options:
  --2d          Create a 2D quad-rendering project (default)
  --3d          Create a 3D mesh-rendering project
  --no-pub-get  Skip running "dart pub get" after creation

Examples:
  vulkan_create my_game
  vulkan_create my_game --3d
''';

void main(List<String> args) async {
  if (args.isEmpty || args.contains('--help') || args.contains('-h')) {
    stdout.write(_usage);
    exit(args.isEmpty ? 1 : 0);
  }

  final name = args.first;
  final is3d = args.contains('--3d');
  final runPubGet = !args.contains('--no-pub-get');

  if (!RegExp(r'^[a-z][a-z0-9_]*$').hasMatch(name)) {
    stderr.writeln('Error: project name must be lowercase_with_underscores.');
    exit(1);
  }

  final dir = Directory(name);
  if (dir.existsSync()) {
    stderr.writeln('Error: directory "$name" already exists.');
    exit(1);
  }

  _log('Creating ${is3d ? "3D" : "2D"} Vulkan project: $name');

  dir.createSync();
  Directory('$name/bin').createSync();

  _write('$name/pubspec.yaml', _pubspec(name));
  _write('$name/analysis_options.yaml', _analysisOptions());
  _write('$name/.gitignore', _gitignore());
  _write('$name/bin/main.dart', is3d ? _main3d(name) : _main2d(name));

  _log('');
  _log('Files created:');
  _log('  $name/pubspec.yaml');
  _log('  $name/analysis_options.yaml');
  _log('  $name/.gitignore');
  _log('  $name/bin/main.dart');

  if (runPubGet) {
    _log('');
    _log('Running dart pub get...');
    final result = await Process.run(
      'dart', ['pub', 'get'],
      workingDirectory: name,
      runInShell: true,
    );
    stdout.write(result.stdout);
    if (result.exitCode != 0) {
      stderr.write(result.stderr);
      stderr.writeln('Warning: dart pub get failed. Run it manually.');
    }
  }

  _log('');
  _log('Done! To run your project:');
  _log('  cd $name');
  if (!runPubGet) _log('  dart pub get');
  _log('  dart run bin/main.dart');
}

// ---------------------------------------------------------------------------

void _write(String path, String content) =>
    File(path).writeAsStringSync(content);

void _log(String msg) => stdout.writeln(msg);

// ---------------------------------------------------------------------------
// Templates
// ---------------------------------------------------------------------------

String _pubspec(String name) => '''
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
''';

String _analysisOptions() => '''
include: package:lints/recommended.yaml

analyzer:
  errors:
    unused_import: warning
''';

String _gitignore() => '''
.dart_tool/
.packages
pubspec.lock
build/
lib/native/
''';

// ---------------------------------------------------------------------------
// 2D template — coloured rectangles, keyboard input
// ---------------------------------------------------------------------------

String _main2d(String name) => '''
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
  Future<void> onLoad() async {
    // Load textures, audio, etc.
  }

  @override
  void onUpdate(double dt) {
    if (Input.isKeyDown(Key.arrowLeft))  _x -= _speed * dt;
    if (Input.isKeyDown(Key.arrowRight)) _x += _speed * dt;
    if (Input.isKeyDown(Key.arrowUp))    _y -= _speed * dt;
    if (Input.isKeyDown(Key.arrowDown))  _y += _speed * dt;
  }

  @override
  void onRender(Renderer2D r) {
    // Background
    r.drawRect(0, 0, 1280, 720, const Color(0.1, 0.1, 0.15));
    // Player square
    r.drawRect(_x, _y, 64, 64, const Color(0.2, 0.6, 1.0));
  }
}
''';

// ---------------------------------------------------------------------------
// 3D template — spinning cube, FPS camera
// ---------------------------------------------------------------------------

String _main3d(String name) => '''
import 'dart:math' as math;
import 'package:dart_vulkan/dart_vulkan.dart';

void main() => ${_className(name)}().run(
      title: '$name',
      width: 1280,
      height: 720,
    );

class ${_className(name)} extends Game {
  late Mesh _cube;
  late Mesh _floor;
  final _camera = FpsCamera(position: Vec3(0, 2, 8));
  double _time = 0;

  @override
  Future<void> onLoad() async {
    _cube  = Mesh.box(w: 2, h: 2, d: 2, color: const Color(0.2, 0.6, 1.0));
    _floor = Mesh.checkerboard(
      tilesX: 20, tilesZ: 20, tileSize: 2,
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
  void onRender(Renderer3D r, Camera _, double aspect) {
    final cam = _camera.toCamera(fovDegrees: 70, near: 0.05, far: 500);
    final vp  = cam.viewProjection(aspect);

    // Floor
    r.drawMesh(_floor, mvp: vp * Transform3D().modelMatrix());

    // Spinning cube
    final t = Transform3D(
      position:    const Vec3(0, 1, 0),
      rotationDeg: Vec3(0, _time * 45, 0),
    );
    r.drawMesh(_cube, mvp: vp * t.modelMatrix(), normalMat: t.normalMatrix());
  }
}
''';

// ---------------------------------------------------------------------------

String _className(String name) =>
    name.split('_').map((w) => w[0].toUpperCase() + w.substring(1)).join();
