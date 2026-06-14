import 'dart:ffi' as ffi;
import 'package:ffi/ffi.dart';

import 'ffi/imgui_bindings.dart';
import 'math/mat4.dart';
import 'math/vec3.dart';

// ImGui column-index constants (subset of ImGuiCol_)
abstract final class ImGuiCol {
  static const button        = 21;
  static const buttonHovered = 22;
  static const header        = 26;
  static const headerHovered = 27;
}

// ImGuizmo operation constants (bitmask, mirrors ImGuizmo::OPERATION)
abstract final class GuizmoOp {
  static const translate = 7;
  static const rotate    = 120;
  static const scale     = 896;
  static const universal = 927;
}

// ImGuizmo mode constants
abstract final class GuizmoMode {
  static const local = 0;
  static const world = 1;
}

// ImGui condition constants (mirrors ImGuiCond_)
abstract final class ImGuiCond {
  static const always    = 1;
  static const once      = 2;
  static const firstUse  = 8;
}

// ImGui window flag constants (common subset of ImGuiWindowFlags_)
abstract final class ImGuiWinFlags {
  static const none            = 0;
  static const noTitleBar      = 1 << 0;
  static const noResize        = 1 << 1;
  static const noMove          = 1 << 2;
  static const noScrollbar     = 1 << 3;
  static const noCollapse      = 1 << 5;
  static const noBackground    = 1 << 7;
  static const noBringToFront  = 1 << 13;
  static const noNav           = 1 << 16 | 1 << 17;
  static const noDecoration    = noTitleBar | noResize | noScrollbar | noCollapse;
}

// ---------------------------------------------------------------------------
// ImGui — static convenience wrapper around ImGuiBindings
// ---------------------------------------------------------------------------

class ImGui {
  ImGui._();

  static ImGuiBindings? _b;

  /// Whether the current native DLL exports ImGui symbols.
  /// False when running against an old vkb_game.dll built before ImGui was
  /// added — rebuild native libs to enable the UI panels.
  static bool get available => _b != null;

  /// Called by [Game.run]. Silently disables ImGui if the symbols are absent
  /// (i.e. the native library has not been rebuilt yet).
  static void init(ffi.DynamicLibrary lib) {
    try {
      _b = ImGuiBindings(lib);
    } catch (_) {
      _b = null; // old DLL — ImGui calls become no-ops
    }
  }

  static ImGuiBindings get _bindings => _b!;

  // ---- I/O ----------------------------------------------------------------
  static bool get wantCaptureMouse    => _b != null && _bindings.wantCaptureMouse()    != 0;
  static bool get wantCaptureKeyboard => _b != null && _bindings.wantCaptureKeyboard() != 0;

  // ---- Windows ------------------------------------------------------------

  static bool begin(String name, {bool? open, int flags = 0}) {
    if (_b == null) return false;
    final namePtr = name.toNativeUtf8();
    ffi.Pointer<ffi.Int32>? openPtr;
    if (open != null) {
      openPtr = calloc<ffi.Int32>();
      openPtr.value = open ? 1 : 0;
    }
    final vis = _bindings.begin(namePtr, openPtr ?? ffi.nullptr, flags);
    malloc.free(namePtr);
    if (openPtr != null) calloc.free(openPtr);
    return vis != 0;
  }

  static void end() { if (_b != null) _bindings.end(); }

  // ---- Layout -------------------------------------------------------------
  static void separator() { if (_b != null) _bindings.separator(); }
  static void separatorText(String lbl) {
    if (_b == null) return;
    final p = lbl.toNativeUtf8();
    _bindings.separatorText(p);
    malloc.free(p);
  }
  static void sameLine({double offsetX = 0, double spacing = -1}) {
    if (_b != null) _bindings.sameLine(offsetX, spacing);
  }
  static void spacing()                 { if (_b != null) _bindings.spacing(); }
  static void newLine()                 { if (_b != null) _bindings.newLine(); }
  static void dummy(double w, double h) { if (_b != null) _bindings.dummy(w, h); }

  // ---- Text ---------------------------------------------------------------
  static void text(String t) {
    if (_b == null) return;
    final p = t.toNativeUtf8(); _bindings.text(p); malloc.free(p);
  }
  static void textColored(double r, double g, double b, double a, String t) {
    if (_b == null) return;
    final p = t.toNativeUtf8(); _bindings.textColored(r, g, b, a, p); malloc.free(p);
  }
  static void textDisabled(String t) {
    if (_b == null) return;
    final p = t.toNativeUtf8(); _bindings.textDisabled(p); malloc.free(p);
  }

  // ---- Buttons ------------------------------------------------------------
  static bool button(String label, {double width = 0, double height = 0}) {
    if (_b == null) return false;
    final p = label.toNativeUtf8();
    final r = _bindings.button(p, width, height) != 0;
    malloc.free(p);
    return r;
  }
  static bool smallButton(String label) {
    if (_b == null) return false;
    final p = label.toNativeUtf8();
    final r = _bindings.smallButton(p) != 0;
    malloc.free(p);
    return r;
  }
  static bool selectable(String label, bool selected,
      {int flags = 0, double width = 0, double height = 0}) {
    if (_b == null) return false;
    final p = label.toNativeUtf8();
    final r = _bindings.selectable(p, selected ? 1 : 0, flags, width, height) != 0;
    malloc.free(p);
    return r;
  }
  static bool checkbox(String label, bool value) {
    if (_b == null) return value;
    final p = label.toNativeUtf8();
    final v = calloc<ffi.Int32>()..value = value ? 1 : 0;
    _bindings.checkbox(p, v);
    final result = v.value != 0;
    calloc.free(v); malloc.free(p);
    return result;
  }

  // ---- Property editors ---------------------------------------------------

  /// Returns (changed, x, y, z). When ImGui is unavailable returns unchanged values.
  static ({bool changed, double x, double y, double z}) dragFloat3(
      String label, double x, double y, double z,
      {double speed = 0.1, double min = 0, double max = 0}) {
    if (_b == null) return (changed: false, x: x, y: y, z: z);
    final lp  = label.toNativeUtf8();
    final xyz = calloc<ffi.Float>(3);
    xyz[0] = x; xyz[1] = y; xyz[2] = z;
    final changed = _bindings.dragFloat3(lp, xyz, speed, min, max) != 0;
    final result  = (changed: changed, x: xyz[0].toDouble(),
                     y: xyz[1].toDouble(), z: xyz[2].toDouble());
    calloc.free(xyz); malloc.free(lp);
    return result;
  }

  /// Returns (changed, r, g, b, a). When ImGui is unavailable returns unchanged values.
  static ({bool changed, double r, double g, double b, double a}) colorEdit4(
      String label, double r, double g, double b, double a,
      {int flags = 0}) {
    if (_b == null) return (changed: false, r: r, g: g, b: b, a: a);
    final lp   = label.toNativeUtf8();
    final rgba = calloc<ffi.Float>(4);
    rgba[0] = r; rgba[1] = g; rgba[2] = b; rgba[3] = a;
    final changed = _bindings.colorEdit4(lp, rgba, flags) != 0;
    final result  = (changed: changed, r: rgba[0].toDouble(), g: rgba[1].toDouble(),
                     b: rgba[2].toDouble(), a: rgba[3].toDouble());
    calloc.free(rgba); malloc.free(lp);
    return result;
  }

  /// Editable text field writing into a persistent C UTF-8 buffer.
  /// [buf] must be a pre-allocated [ffi.Pointer<Utf8>] of at least [size] bytes,
  /// kept alive across frames. Returns true when the content changed.
  static bool inputText(String label, ffi.Pointer<Utf8> buf, int size,
      {int flags = 0}) {
    if (_b == null) return false;
    final lp = label.toNativeUtf8();
    final r  = _bindings.inputText(lp, buf, size, flags) != 0;
    malloc.free(lp);
    return r;
  }

  // ---- Style / positioning ------------------------------------------------
  static void pushStyleColor(int idx, double r, double g, double b, double a) {
    if (_b != null) _bindings.pushStyleColor(idx, r, g, b, a);
  }
  static void popStyleColor({int count = 1}) {
    if (_b != null) _bindings.popStyleColor(count);
  }
  static void pushItemWidth(double w) { if (_b != null) _bindings.pushItemWidth(w); }
  static void popItemWidth()          { if (_b != null) _bindings.popItemWidth(); }

  static void setNextWindowPos(double x, double y,
      {int cond = ImGuiCond.always}) {
    if (_b != null) _bindings.setNextWindowPos(x, y, cond);
  }
  static void setNextWindowSize(double w, double h,
      {int cond = ImGuiCond.always}) {
    if (_b != null) _bindings.setNextWindowSize(w, h, cond);
  }
  static void setNextWindowBgAlpha(double a) {
    if (_b != null) _bindings.setNextWindowBgAlpha(a);
  }
}

// ---------------------------------------------------------------------------
// ImGuizmo — 3-D transform gizmo overlay
// ---------------------------------------------------------------------------

class ImGuizmo {
  ImGuizmo._();

  // Nullable shortcut to avoid repeating `ImGui._b`
  static ImGuiBindings? get _nb => ImGui._b;

  static void setRect(double x, double y, double w, double h) {
    _nb?.guizmoSetRect(x, y, w, h);
  }

  static bool get isUsing => (_nb?.guizmoIsUsing() ?? 0) != 0;
  static bool get isOver  => (_nb?.guizmoIsOver()  ?? 0) != 0;

  /// Renders the gizmo and modifies [matrix] if the user dragged it.
  /// Returns true when the matrix was changed.
  static bool manipulate({
    required Mat4 view,
    required Mat4 proj,
    required int  operation,
    required Mat4 matrix,
    int           mode = GuizmoMode.local,
  }) {
    final vp = calloc<ffi.Float>(16);
    final pp = calloc<ffi.Float>(16);
    final mp = calloc<ffi.Float>(16);

    final vd = view.data;
    final pd = proj.data;
    final md = matrix.data;
    for (var i = 0; i < 16; i++) { vp[i] = vd[i]; pp[i] = pd[i]; mp[i] = md[i]; }

    final changed = (_nb?.guizmoManipulate(vp, pp, operation, mode, mp) ?? 0) != 0;

    // Write back modified matrix into `matrix`
    if (changed) {
      final list = List<double>.generate(16, (i) => mp[i].toDouble());
      // Overwrite the matrix fields — Mat4 exposes data as unmodifiable,
      // so we need to update the owning object from the caller side.
      // Return the new list via a side channel.
      _lastManipulatedData = list;
    }

    calloc.free(vp); calloc.free(pp); calloc.free(mp);
    return changed;
  }

  /// After [manipulate] returns `true`, call this to get the new model matrix.
  static Mat4 get lastMatrix => Mat4.fromList(_lastManipulatedData!);
  static List<double>? _lastManipulatedData;

  // ---- Decompose / recompose helpers --------------------------------------

  static ({Vec3 translation, Vec3 rotation, Vec3 scale})
      decompose(Mat4 matrix) {
    final mp = calloc<ffi.Float>(16);
    final tp = calloc<ffi.Float>(3);
    final rp = calloc<ffi.Float>(3);
    final sp = calloc<ffi.Float>(3);

    final d = matrix.data;
    for (var i = 0; i < 16; i++) { mp[i] = d[i]; }

    _nb?.guizmoDecompose(mp, tp, rp, sp);

    final result = (
      translation: Vec3(tp[0].toDouble(), tp[1].toDouble(), tp[2].toDouble()),
      rotation:    Vec3(rp[0].toDouble(), rp[1].toDouble(), rp[2].toDouble()),
      scale:       Vec3(sp[0].toDouble(), sp[1].toDouble(), sp[2].toDouble()),
    );

    calloc.free(mp); calloc.free(tp); calloc.free(rp); calloc.free(sp);
    return result;
  }

  static Mat4 recompose(Vec3 translation, Vec3 rotation, Vec3 scale) {
    final tp = calloc<ffi.Float>(3);
    final rp = calloc<ffi.Float>(3);
    final sp = calloc<ffi.Float>(3);
    final mp = calloc<ffi.Float>(16);

    tp[0] = translation.x; tp[1] = translation.y; tp[2] = translation.z;
    rp[0] = rotation.x;    rp[1] = rotation.y;    rp[2] = rotation.z;
    sp[0] = scale.x;       sp[1] = scale.y;        sp[2] = scale.z;

    _nb?.guizmoRecompose(tp, rp, sp, mp);

    final list = List<double>.generate(16, (i) => mp[i].toDouble());
    calloc.free(tp); calloc.free(rp); calloc.free(sp); calloc.free(mp);
    return Mat4.fromList(list);
  }
}
