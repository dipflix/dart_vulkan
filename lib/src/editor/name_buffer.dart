import 'dart:convert' show utf8;
import 'dart:ffi' as ffi;
import 'package:ffi/ffi.dart';

/// Persistent C `char[capacity]` buffer for `ImGui::InputText`.
///
/// Allocate once, call [sync] every frame before drawing InputText, read
/// [value] after to get the updated string. Call [dispose] on shutdown.
class NameBuffer {
  static const capacity = 256;

  final ffi.Pointer<ffi.Uint8> _ptr = calloc<ffi.Uint8>(capacity);
  String? _syncedId;

  ffi.Pointer<Utf8> get asUtf8 => _ptr.cast<Utf8>();

  /// Fills the buffer from [name] only when [nodeId] differs from last call.
  void sync(String nodeId, String name) {
    if (_syncedId == nodeId) return;
    _syncedId = nodeId;
    _write(name);
  }

  void _write(String s) {
    final bytes = utf8.encode(s);
    final len   = bytes.length.clamp(0, capacity - 1);
    final view  = _ptr.asTypedList(capacity);
    view.setRange(0, len, bytes);
    view[len] = 0;
  }

  /// Current string contents of the buffer (reads the null-terminated C string).
  String get value => asUtf8.toDartString();

  /// Force reload on next [sync] call (e.g. when selection changes).
  void invalidate() => _syncedId = null;

  void dispose() => calloc.free(_ptr);
}
