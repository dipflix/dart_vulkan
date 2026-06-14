/// Key code constants — values match GLFW / vkb_game.h.
abstract final class Key {
  static const unknown    = -1;
  static const space      = 32;
  static const apostrophe = 39;
  static const comma      = 44;
  static const minus      = 45;
  static const period     = 46;
  static const slash      = 47;
  static const d0         = 48;
  static const d1         = 49;
  static const d9         = 57;
  static const a          = 65;
  static const b          = 66;
  static const c          = 67;
  static const d          = 68;
  static const e          = 69;
  static const f          = 70;
  static const g          = 71;
  static const h          = 72;
  static const i          = 73;
  static const j          = 74;
  static const k          = 75;
  static const l          = 76;
  static const m          = 77;
  static const n          = 78;
  static const o          = 79;
  static const p          = 80;
  static const q          = 81;
  static const r          = 82;
  static const s          = 83;
  static const t          = 84;
  static const u          = 85;
  static const v          = 86;
  static const w          = 87;
  static const x          = 88;
  static const y          = 89;
  static const z          = 90;
  static const escape     = 256;
  static const enter      = 257;
  static const tab        = 258;
  static const backspace  = 259;
  static const right      = 262;
  static const left       = 263;
  static const down       = 264;
  static const up         = 265;
  static const f1         = 290;
  static const f2         = 291;
  static const f3         = 292;
  static const f4         = 293;
  static const f5         = 294;
  static const f12        = 301;
  static const insert     = 260;
  static const delete     = 261;
  static const leftShift  = 340;
  static const leftCtrl   = 341;
  static const leftAlt    = 342;
  static const leftSuper  = 343;
}

abstract final class MouseButton {
  static const left   = 0;
  static const right  = 1;
  static const middle = 2;
}

/// Global input state updated by the native callbacks wired up in [GameWindow].
///
/// All methods are safe to call from the game loop; the state is updated
/// synchronously during [GameWindow.pollEvents].
final class Input {
  Input._();

  static final _keys         = <int, bool>{};
  static final _mouseButtons = <int, bool>{};
  static double _mouseX = 0;
  static double _mouseY = 0;
  static double _scrollDx = 0;
  static double _scrollDy = 0;

  /// Whether [key] is currently held down.
  static bool isKeyDown(int key) => _keys[key] ?? false;

  /// Whether [key] was just pressed this frame (true for exactly one frame).
  static bool isKeyJustPressed(int key) => _justPressed.contains(key);

  static final _justPressed  = <int>{};
  static final _justReleased = <int>{};

  static bool isKeyJustReleased(int key) => _justReleased.contains(key);
  static bool isMouseButtonDown(int button) => _mouseButtons[button] ?? false;

  static double get mouseX  => _mouseX;
  static double get mouseY  => _mouseY;
  static double get scrollX => _scrollDx;
  static double get scrollY => _scrollDy;

  // ---- Called by GameWindow callbacks ----

  /// @nodoc
  static void onKey(int key, int action) {
    if (action == 1) { // press
      _keys[key] = true;
      _justPressed.add(key);
    } else if (action == 0) { // release
      _keys[key] = false;
      _justReleased.add(key);
    }
  }

  /// @nodoc
  static void onMouseMove(double x, double y) {
    _mouseX = x;
    _mouseY = y;
  }

  /// @nodoc
  static void onMouseButton(int button, int action) {
    _mouseButtons[button] = action == 1;
  }

  /// @nodoc
  static void onScroll(double dx, double dy) {
    _scrollDx += dx;
    _scrollDy += dy;
  }

  /// Clear per-frame transient state. Called once per frame by the game loop.
  /// @nodoc
  static void endFrame() {
    _justPressed.clear();
    _justReleased.clear();
    _scrollDx = 0;
    _scrollDy = 0;
  }
}
