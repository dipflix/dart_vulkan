import 'dart:async';
import 'package:rxdart/rxdart.dart';
import 'math/vec2.dart';

/// Describes a single key or mouse-button event.
class KeyEvent {
  final int key;
  /// 0 = release, 1 = press, 2 = repeat
  final int action;
  const KeyEvent({required this.key, required this.action});
  bool get isPress   => action == 1;
  bool get isRelease => action == 0;
  bool get isRepeat  => action == 2;
}

class MouseButtonEvent {
  final int button;
  final int action;
  const MouseButtonEvent({required this.button, required this.action});
}

/// Reactive input system built on rxdart.
///
/// All streams are broadcast and hot — subscribe at any time.
///
/// Typical usage:
/// ```dart
/// RxInput.keyEvents
///     .where((e) => e.key == Key.escape && e.isPress)
///     .listen((_) => togglePause());
///
/// RxInput.mouseDelta
///     .map((d) => d * sensitivity)
///     .listen((d) => camera.rotate(d));
/// ```
abstract final class RxInput {
  // ---- Key events -------------------------------------------------------

  static final _keyEvents = PublishSubject<KeyEvent>();
  static final _pressedKeys = BehaviorSubject<Set<int>>.seeded(const {});

  /// All key press/release/repeat events as a stream.
  static Stream<KeyEvent> get keyEvents => _keyEvents.stream;

  /// Reactive set of currently held keys (emits on every change).
  static Stream<Set<int>> get heldKeys => _pressedKeys.stream;

  /// Current snapshot of held keys — safe to read every frame.
  static Set<int> get currentKeys => _pressedKeys.value;

  /// Emits `true` on press, `false` on release, no repeats, distinct values.
  static Stream<bool> keyState(int key) => keyEvents
      .where((e) => e.key == key && e.action != 2)
      .map((e) => e.isPress)
      .distinct();

  /// Emits once on press.
  static Stream<void> keyPress(int key) =>
      keyEvents.where((e) => e.key == key && e.isPress);

  /// Emits once on release.
  static Stream<void> keyRelease(int key) =>
      keyEvents.where((e) => e.key == key && e.isRelease);

  // ---- Mouse events -----------------------------------------------------

  static final _mouseDelta      = PublishSubject<Vec2>();
  static final _mousePos        = BehaviorSubject<Vec2>.seeded(const Vec2(0, 0));
  static final _mouseButtonEvts = PublishSubject<MouseButtonEvent>();
  static final _scroll          = PublishSubject<Vec2>();

  /// Raw mouse delta each poll cycle (pixels moved since last poll).
  /// In captured mode this is unbounded; in normal mode capped to window.
  static Stream<Vec2> get mouseDelta        => _mouseDelta.stream;

  /// Mouse position in window pixels (top-left = 0,0).
  static Stream<Vec2> get mousePosition     => _mousePos.stream;

  /// Current mouse position snapshot.
  static Vec2         get currentMousePos   => _mousePos.value;

  /// Mouse button press/release events.
  static Stream<MouseButtonEvent> get mouseButtons => _mouseButtonEvts.stream;

  /// Scroll wheel — Vec2(horizontal, vertical).
  static Stream<Vec2> get scroll            => _scroll.stream;

  // ---- Convenience combos -----------------------------------------------

  /// Emits a Vec2 movement direction every time the held-key set changes.
  /// Useful for 2-D or top-down movement.
  static Stream<Vec2> get wasdDirection => heldKeys.map((keys) {
    double x = 0, y = 0;
    if (keys.contains(65 /*A*/)) x -= 1;
    if (keys.contains(68 /*D*/)) x += 1;
    if (keys.contains(87 /*W*/)) y += 1;
    if (keys.contains(83 /*S*/)) y -= 1;
    if (x == 0 && y == 0) return const Vec2(0, 0);
    final len = (x * x + y * y);
    final inv = 1.0 / (len > 0 ? len : 1.0);
    return Vec2(x * inv, y * inv);
  });

  // ---- Internal dispatch (called by GameWindow callbacks) ---------------

  static Vec2 _lastMousePos  = const Vec2(0, 0);
  static bool _skipNextDelta = false;

  /// @nodoc — called by GameWindow
  static void dispatchKey(int key, int action) {
    final e = KeyEvent(key: key, action: action);
    _keyEvents.add(e);
    final next = Set<int>.from(_pressedKeys.value);
    if (action == 1)      { next.add(key); }
    else if (action == 0) { next.remove(key); }
    _pressedKeys.add(next);
  }

  /// @nodoc
  static void dispatchMouseMove(double x, double y) {
    final pos = Vec2(x, y);
    if (!_skipNextDelta) {
      _mouseDelta.add(pos - _lastMousePos);
    } else {
      _skipNextDelta = false;
    }
    _lastMousePos = pos;
    _mousePos.add(pos);
  }

  /// @nodoc
  static void dispatchMouseButton(int button, int action) {
    _mouseButtonEvts.add(MouseButtonEvent(button: button, action: action));
  }

  /// @nodoc
  static void dispatchScroll(double dx, double dy) {
    _scroll.add(Vec2(dx, dy));
  }

  /// Call after enabling cursor capture to discard the position jump.
  static void skipNextDelta() => _skipNextDelta = true;

  /// Clear per-frame transient state (call once per frame).
  static void endFrame() {
    // Nothing to clear: deltas accumulate between polls, which happens once
    // per frame via pollEvents — the delta stream fires during that call.
  }

  static void dispose() {
    _keyEvents.close();
    _pressedKeys.close();
    _mouseDelta.close();
    _mousePos.close();
    _mouseButtonEvts.close();
    _scroll.close();
  }
}
