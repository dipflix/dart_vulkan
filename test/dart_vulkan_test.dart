import 'dart:io';

import 'package:dart_vulkan/dart_vulkan.dart';
import 'package:test/test.dart';

class _MoveUpScript extends GameScript {
  @override
  void onUpdate(double dt, NodeProxy node) {
    node.position = Vec3(
      node.position.x,
      node.position.y + dt,
      node.position.z,
    );
  }
}

void main() {
  test('project scaffolder creates a complete 3D Dart project', () async {
    final tempDirectory = Directory.systemTemp.createTempSync(
      'dart_vulkan_scaffold_test_',
    );
    addTearDown(() => tempDirectory.deleteSync(recursive: true));
    final projectPath = '${tempDirectory.path}/my_game';

    await VulkanProjectScaffolder.create(
      name: 'my_game',
      directoryPath: projectPath,
      type: VulkanProjectType.threeD,
      runPubGet: false,
    );

    expect(File('$projectPath/pubspec.yaml').existsSync(), isTrue);
    expect(File('$projectPath/analysis_options.yaml').existsSync(), isTrue);
    expect(File('$projectPath/.gitignore').existsSync(), isTrue);
    expect(File('$projectPath/README.md').existsSync(), isTrue);
    expect(File('$projectPath/bin/main.dart').existsSync(), isTrue);
    expect(
      File('$projectPath/pubspec.yaml').readAsStringSync(),
      contains('github.com/dipflix/dart_vulkan.git'),
    );
    expect(
      File('$projectPath/bin/main.dart').readAsStringSync(),
      contains('class MyGame extends Game'),
    );
  });

  test('perspective projection keeps Y upright before viewport conversion', () {
    final projection = Mat4.perspective(
      fovRadians: 1,
      aspect: 16 / 9,
      near: 0.1,
      far: 100,
    );

    expect(projection[5], greaterThan(0));
  });

  group('Behaviour', () {
    test('creates known types and rejects unknown types', () {
      expect(Behaviour.create('Rotate'), isA<RotateBehaviour>());
      expect(Behaviour.create('Bounce'), isA<BounceBehaviour>());
      expect(Behaviour.create('Orbit'), isA<OrbitBehaviour>());
      expect(() => Behaviour.create('Missing'), throwsArgumentError);
    });

    test('scene serialization preserves behaviour parameters', () {
      final source = Scene(
        nodes: [
          SceneNode(
            id: 'node_1',
            name: 'Animated cube',
            behaviours: [
              RotateBehaviour(speedDeg: 120, axis: 'Z', enabled: false),
              BounceBehaviour(amplitude: 2.5, frequency: 0.75),
              OrbitBehaviour(radius: 4, speedDeg: 30),
            ],
          ),
        ],
      );

      final restored = Scene.fromJsonString(source.toJsonString());
      final behaviours = restored.nodes.single.behaviours;

      expect(behaviours, hasLength(3));
      final rotate = behaviours[0] as RotateBehaviour;
      expect(rotate.speedDeg, 120);
      expect(rotate.axis, 'Z');
      expect(rotate.enabled, isFalse);

      final bounce = behaviours[1] as BounceBehaviour;
      expect(bounce.amplitude, 2.5);
      expect(bounce.frequency, 0.75);

      final orbit = behaviours[2] as OrbitBehaviour;
      expect(orbit.radius, 4);
      expect(orbit.speedDeg, 30);
    });

    test('scene serialization preserves project script references', () {
      final source = Scene(
        nodes: [
          SceneNode(
            id: 'node_1',
            name: 'Scripted cube',
            behaviours: [
              ProjectScriptBehaviour(
                scriptPath: 'scripts/player_controller.dart',
                className: 'PlayerController',
                displayName: 'Player Controller',
                enabled: false,
              ),
            ],
          ),
        ],
      );

      final restored = Scene.fromJsonString(source.toJsonString());
      final script =
          restored.nodes.single.behaviours.single as ProjectScriptBehaviour;

      expect(script.scriptPath, 'scripts/player_controller.dart');
      expect(script.className, 'PlayerController');
      expect(script.displayName, 'Player Controller');
      expect(script.enabled, isFalse);
    });

    test('registered project scripts run through the node lifecycle', () {
      addTearDown(ProjectScriptRegistry.clear);
      ProjectScriptRegistry.register('MoveUp', _MoveUpScript.new);
      final node = SceneNode(
        id: 'node_1',
        name: 'Scripted cube',
        behaviours: [
          ProjectScriptBehaviour(
            scriptPath: 'scripts/move_up.dart',
            className: 'MoveUp',
          ),
        ],
      );

      node.startBehaviours();
      node.updateBehaviours(0.5);
      node.stopBehaviours();

      expect(node.position.y, 0.5);
    });

    test('node copy owns independent behaviour instances', () {
      final source = SceneNode(
        id: 'node_1',
        name: 'Cube',
        behaviours: [RotateBehaviour(speedDeg: 45)],
      );

      final copy = source.copyWith();
      (copy.behaviours.single as RotateBehaviour).speedDeg = 180;

      expect((source.behaviours.single as RotateBehaviour).speedDeg, 45);
      expect((copy.behaviours.single as RotateBehaviour).speedDeg, 180);
    });

    test('disabled behaviours do not update the node', () {
      final node = SceneNode(
        id: 'node_1',
        name: 'Cube',
        rotationDeg: const Vec3(1, 2, 3),
        behaviours: [RotateBehaviour(speedDeg: 90, axis: 'X', enabled: false)],
      );

      node.startBehaviours();
      node.updateBehaviours(1);

      expect(node.rotationDeg, const Vec3(1, 2, 3));
    });

    test('bounce lifecycle returns the node to its starting height', () {
      final node = SceneNode(
        id: 'node_1',
        name: 'Cube',
        position: const Vec3(2, 5, 7),
        behaviours: [BounceBehaviour(amplitude: 2, frequency: 1)],
      );

      node.startBehaviours();
      node.updateBehaviours(0.25);
      expect(node.position.y, closeTo(7, 1e-9));

      node.stopBehaviours();
      expect(node.position, const Vec3(2, 5, 7));
    });

    test('rotate and orbit update through the node lifecycle', () {
      final node = SceneNode(
        id: 'node_1',
        name: 'Cube',
        position: const Vec3(1, 2, 3),
        behaviours: [
          RotateBehaviour(speedDeg: 90, axis: 'Y'),
          OrbitBehaviour(radius: 2, speedDeg: 360),
        ],
      );

      node.startBehaviours();
      node.updateBehaviours(0.25);

      expect(node.rotationDeg.y, closeTo(22.5, 1e-9));
      expect(node.position.x, closeTo(1, 1e-9));
      expect(node.position.z, closeTo(5, 1e-9));
    });
  });
}
