import 'dart:io';

import 'package:dart_vulkan/dart_vulkan.dart';
import 'package:path/path.dart' as p;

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

Future<void> main(List<String> args) async {
  if (args.isEmpty || args.contains('--help') || args.contains('-h')) {
    stdout.write(_usage);
    exitCode = args.isEmpty ? 1 : 0;
    return;
  }

  final name = args.first;
  final type = args.contains('--3d')
      ? VulkanProjectType.threeD
      : VulkanProjectType.twoD;
  final runPubGet = !args.contains('--no-pub-get');
  final projectPath = p.join(Directory.current.path, name);

  stdout.writeln(
    'Creating ${type == VulkanProjectType.threeD ? "3D" : "2D"} '
    'Vulkan project: $name',
  );

  try {
    final result = await VulkanProjectScaffolder.create(
      name: name,
      directoryPath: projectPath,
      type: type,
      runPubGet: runPubGet,
    );

    if (result.pubGetResult != null) {
      stdout.write(result.pubGetResult!.stdout);
    }
    if (!result.pubGetSucceeded) {
      stderr.write(result.pubGetResult?.stderr ?? '');
      stderr.writeln('Warning: dart pub get failed. Run it manually.');
    }

    stdout.writeln();
    stdout.writeln('Done! To run your project:');
    stdout.writeln('  cd $name');
    if (!runPubGet) stdout.writeln('  dart pub get');
    stdout.writeln('  dart run bin/main.dart');
  } on FormatException catch (error) {
    stderr.writeln('Error: ${error.message}');
    exitCode = 1;
  } on FileSystemException catch (error) {
    stderr.writeln('Error: ${error.message}: ${error.path}');
    exitCode = 1;
  }
}
