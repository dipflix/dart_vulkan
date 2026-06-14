/// Tracks which scene nodes are currently selected.
///
/// Supports single and multi-select (Shift+Click). One node is designated
/// the *primary* selection — it drives the Inspector and Gizmo.
class EditorSelection {
  final _ids = <String>{};
  String? _primaryId;

  Set<String> get ids       => Set.unmodifiable(_ids);
  String?     get primaryId => _primaryId;
  int         get count     => _ids.length;
  bool        get isEmpty   => _ids.isEmpty;
  bool        get isNotEmpty => _ids.isNotEmpty;

  bool contains(String id) => _ids.contains(id);

  /// Replace the entire selection with a single node.
  void select(String id) {
    _ids.clear();
    _ids.add(id);
    _primaryId = id;
  }

  /// Toggle [id] in/out of the selection (Shift+Click behaviour).
  void toggle(String id) {
    if (_ids.contains(id)) {
      _ids.remove(id);
      if (_primaryId == id) {
        _primaryId = _ids.isEmpty ? null : _ids.first;
      }
    } else {
      _ids.add(id);
      _primaryId ??= id;
    }
  }

  void clear() {
    _ids.clear();
    _primaryId = null;
  }
}
