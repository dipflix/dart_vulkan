import '../scene/scene_node.dart';

enum UndoKind { add, delete, transform, behaviours }

class UndoEntry {
  final UndoKind kind;
  final SceneNode snapshot; // full node state *before* the action
  const UndoEntry(this.kind, this.snapshot);
}

/// Bounded last-in-first-out undo history.
class UndoStack {
  static const maxSize = 50;

  final _entries = <UndoEntry>[];

  bool get canUndo => _entries.isNotEmpty;
  int get length => _entries.length;

  void push(UndoKind kind, SceneNode snapshot) {
    _entries.add(UndoEntry(kind, snapshot));
    if (_entries.length > maxSize) _entries.removeAt(0);
  }

  UndoEntry? pop() => _entries.isEmpty ? null : _entries.removeLast();

  void clear() => _entries.clear();
}
