import 'dart:math' as math;

import '../math/vec3.dart';

/// Mutable transform view passed to behaviour lifecycle callbacks.
class NodeProxy {
  Vec3 position;
  Vec3 rotationDeg;

  NodeProxy({required this.position, required this.rotationDeg});
}

abstract class Behaviour {
  bool enabled;

  Behaviour({this.enabled = true});

  String get type;

  void onStart(NodeProxy node) {}

  void onUpdate(double dt, NodeProxy node) {}

  void onStop(NodeProxy node) {}

  Map<String, dynamic> toJson();

  Behaviour copy();

  static const availableTypes = ['Rotate', 'Bounce', 'Orbit'];

  static Behaviour create(String type) {
    return switch (type) {
      'Rotate' => RotateBehaviour(),
      'Bounce' => BounceBehaviour(),
      'Orbit' => OrbitBehaviour(),
      _ => throw ArgumentError.value(type, 'type', 'Unknown behaviour type'),
    };
  }

  static Behaviour? fromJson(Map<String, dynamic> json) {
    return switch (json['type'] as String?) {
      'Rotate' => RotateBehaviour.fromJson(json),
      'Bounce' => BounceBehaviour.fromJson(json),
      'Orbit' => OrbitBehaviour.fromJson(json),
      'ProjectScript' => ProjectScriptBehaviour.fromJson(json),
      _ => null,
    };
  }
}

/// Base class for scripts authored inside a game project.
abstract class GameScript {
  void onStart(NodeProxy node) {}

  void onUpdate(double dt, NodeProxy node) {}

  void onStop(NodeProxy node) {}
}

typedef GameScriptFactory = GameScript Function();

/// Runtime registry populated by generated project bootstrap code.
abstract final class ProjectScriptRegistry {
  static final Map<String, GameScriptFactory> _factories = {};

  static void register(String className, GameScriptFactory factory) {
    _factories[className] = factory;
  }

  static void unregister(String className) {
    _factories.remove(className);
  }

  static void clear() {
    _factories.clear();
  }

  static GameScript? create(String className) => _factories[className]?.call();
}

/// Serializable reference to a Dart script stored in the current project.
class ProjectScriptBehaviour extends Behaviour {
  final String scriptPath;
  final String className;
  final String displayName;
  GameScript? _instance;

  ProjectScriptBehaviour({
    required this.scriptPath,
    required this.className,
    String? displayName,
    super.enabled,
  }) : displayName = displayName ?? className;

  @override
  String get type => 'ProjectScript';

  @override
  void onStart(NodeProxy node) {
    _instance = ProjectScriptRegistry.create(className);
    _instance?.onStart(node);
  }

  @override
  void onUpdate(double dt, NodeProxy node) {
    _instance?.onUpdate(dt, node);
  }

  @override
  void onStop(NodeProxy node) {
    _instance?.onStop(node);
    _instance = null;
  }

  @override
  Map<String, dynamic> toJson() => {
    'type': type,
    'enabled': enabled,
    'scriptPath': scriptPath,
    'className': className,
    'displayName': displayName,
  };

  factory ProjectScriptBehaviour.fromJson(Map<String, dynamic> json) {
    return ProjectScriptBehaviour(
      scriptPath: json['scriptPath'] as String? ?? '',
      className: json['className'] as String? ?? '',
      displayName: json['displayName'] as String?,
      enabled: json['enabled'] as bool? ?? true,
    );
  }

  @override
  Behaviour copy() => ProjectScriptBehaviour(
    scriptPath: scriptPath,
    className: className,
    displayName: displayName,
    enabled: enabled,
  );
}

/// Spins the node around one axis at a fixed angular speed.
class RotateBehaviour extends Behaviour {
  double speedDeg;
  String axis;

  RotateBehaviour({this.speedDeg = 90.0, this.axis = 'Y', super.enabled});

  @override
  String get type => 'Rotate';

  @override
  void onUpdate(double dt, NodeProxy node) {
    final delta = speedDeg * dt;
    node.rotationDeg = switch (axis) {
      'X' => Vec3(
        node.rotationDeg.x + delta,
        node.rotationDeg.y,
        node.rotationDeg.z,
      ),
      'Z' => Vec3(
        node.rotationDeg.x,
        node.rotationDeg.y,
        node.rotationDeg.z + delta,
      ),
      _ => Vec3(
        node.rotationDeg.x,
        node.rotationDeg.y + delta,
        node.rotationDeg.z,
      ),
    };
  }

  @override
  Map<String, dynamic> toJson() => {
    'type': type,
    'enabled': enabled,
    'speedDeg': speedDeg,
    'axis': axis,
  };

  factory RotateBehaviour.fromJson(Map<String, dynamic> json) {
    final rawAxis = (json['axis'] as String? ?? 'Y').toUpperCase();
    final axis = const {'X', 'Y', 'Z'}.contains(rawAxis) ? rawAxis : 'Y';
    return RotateBehaviour(
      speedDeg: (json['speedDeg'] as num?)?.toDouble() ?? 90.0,
      axis: axis,
      enabled: json['enabled'] as bool? ?? true,
    );
  }

  @override
  Behaviour copy() =>
      RotateBehaviour(speedDeg: speedDeg, axis: axis, enabled: enabled);
}

/// Oscillates the node vertically at a given amplitude and frequency.
class BounceBehaviour extends Behaviour {
  double amplitude;
  double frequency;
  double _phase = 0;
  double _baseY = 0;

  BounceBehaviour({this.amplitude = 0.4, this.frequency = 1.0, super.enabled});

  @override
  String get type => 'Bounce';

  @override
  void onStart(NodeProxy node) {
    _baseY = node.position.y;
    _phase = 0;
  }

  @override
  void onUpdate(double dt, NodeProxy node) {
    _phase += dt * frequency * 2 * math.pi;
    node.position = Vec3(
      node.position.x,
      _baseY + math.sin(_phase) * amplitude,
      node.position.z,
    );
  }

  @override
  void onStop(NodeProxy node) {
    node.position = Vec3(node.position.x, _baseY, node.position.z);
  }

  @override
  Map<String, dynamic> toJson() => {
    'type': type,
    'enabled': enabled,
    'amplitude': amplitude,
    'frequency': frequency,
  };

  factory BounceBehaviour.fromJson(Map<String, dynamic> json) {
    return BounceBehaviour(
      amplitude: (json['amplitude'] as num?)?.toDouble() ?? 0.4,
      frequency: (json['frequency'] as num?)?.toDouble() ?? 1.0,
      enabled: json['enabled'] as bool? ?? true,
    );
  }

  @override
  Behaviour copy() => BounceBehaviour(
    amplitude: amplitude,
    frequency: frequency,
    enabled: enabled,
  );
}

/// Circles the node around its spawn point in the XZ plane.
class OrbitBehaviour extends Behaviour {
  double radius;
  double speedDeg;
  double _angle = 0;
  double _originX = 0;
  double _originZ = 0;

  OrbitBehaviour({this.radius = 3.0, this.speedDeg = 60.0, super.enabled});

  @override
  String get type => 'Orbit';

  @override
  void onStart(NodeProxy node) {
    _originX = node.position.x;
    _originZ = node.position.z;
    _angle = 0;
  }

  @override
  void onUpdate(double dt, NodeProxy node) {
    _angle += speedDeg * dt * math.pi / 180.0;
    node.position = Vec3(
      _originX + math.cos(_angle) * radius,
      node.position.y,
      _originZ + math.sin(_angle) * radius,
    );
  }

  @override
  void onStop(NodeProxy node) {
    node.position = Vec3(_originX, node.position.y, _originZ);
  }

  @override
  Map<String, dynamic> toJson() => {
    'type': type,
    'enabled': enabled,
    'radius': radius,
    'speedDeg': speedDeg,
  };

  factory OrbitBehaviour.fromJson(Map<String, dynamic> json) {
    return OrbitBehaviour(
      radius: (json['radius'] as num?)?.toDouble() ?? 3.0,
      speedDeg: (json['speedDeg'] as num?)?.toDouble() ?? 60.0,
      enabled: json['enabled'] as bool? ?? true,
    );
  }

  @override
  Behaviour copy() =>
      OrbitBehaviour(radius: radius, speedDeg: speedDeg, enabled: enabled);
}
