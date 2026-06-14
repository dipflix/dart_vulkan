import 'dart:async';
import 'dart:math' as math;
import 'package:dart_vulkan/dart_vulkan.dart';

// ---------------------------------------------------------------------------
// FPS demo — walk/look around a populated 3-D scene.
//
// Controls:
//   Click window         — capture mouse (FPS mode)
//   WASD / Arrow keys    — move
//   Space / Ctrl         — fly up / down
//   Shift                — sprint (×2.5)
//   Mouse                — look around
//   Escape               — release cursor
// ---------------------------------------------------------------------------

void main() => _FpsDemo().run(
      title: 'dart_vulkan 3D — click to capture mouse',
      width: 1280,
      height: 720,
    );

class _FpsDemo extends Game {
  // ---- meshes -------------------------------------------------------------
  late Mesh _floor;
  late Mesh _pillar;
  late Mesh _building;
  late Mesh _tallTower;
  late Mesh _sphere;
  late Mesh _arch;
  late Mesh _crate;

  // ---- FPS camera ---------------------------------------------------------
  // Start just outside the pillar avenue, looking down the corridor
  final _fps = FpsCamera(position: Vec3(0, 2.0, 22));

  // ---- state --------------------------------------------------------------
  double _time          = 0;
  bool   _cursorCaptured = false;
  final  _subs = <StreamSubscription>[];

  // =========================================================================
  @override
  Future<void> onLoad() async {
    // Floor: 40×40 tiles, 2 m each → 80×80 m
    _floor = Mesh.checkerboard(
      tilesX: 40, tilesZ: 40, tileSize: 2,
      colorA: Color(0.15, 0.16, 0.17),
      colorB: Color(0.22, 0.22, 0.24),
    );

    // Slim pillar (column)
    _pillar = Mesh.box(w: 0.5, h: 4.0, d: 0.5, color: Color(0.8, 0.75, 0.6));

    // Small house / block
    _building = Mesh.box(w: 4, h: 3, d: 4, color: Color(0.6, 0.55, 0.5));

    // Tall tower
    _tallTower = Mesh.box(w: 2, h: 12, d: 2, color: Color(0.45, 0.5, 0.6));

    // Sphere for lamps / decorations
    _sphere = Mesh.sphere(radius: 0.4, rings: 16, segments: 24);

    // Arch cap (horizontal bar)
    _arch = Mesh.box(w: 4, h: 0.5, d: 0.5, color: Color(0.7, 0.65, 0.55));

    // Crate
    _crate = Mesh.box(w: 1, h: 1, d: 1, color: Color(0.55, 0.40, 0.25));

    _fps.activate();
    _fps.yaw   = 0;    // look toward -Z (into the scene)
    _fps.pitch = -10;  // slight downward look at floor

    // Auto-capture cursor at startup — no click required
    _toggleCapture(true);

    // Click → recapture if cursor was released
    _subs.add(RxInput.mouseButtons
        .where((e) => e.button == MouseButton.left && e.action == 1)
        .listen((_) { if (!_cursorCaptured) _toggleCapture(true); }));

    // Esc → release / recapture
    _subs.add(RxInput.keyPress(Key.escape).listen((_) {
      _toggleCapture(!_cursorCaptured);
    }));

    // Sprint changes move speed reactively
    _subs.add(RxInput.keyState(Key.leftShift)
        .listen((held) => _fps.movementSpeed = held ? 14.0 : 5.0));
  }

  void _toggleCapture(bool v) {
    _cursorCaptured        = v;
    _fps.mouseLookEnabled  = v;   // mouse look only when captured
    window.setCursorMode(v ? CursorMode.captured : CursorMode.normal);
  }

  // =========================================================================
  @override
  void onUpdate(double dt) {
    _time += dt;
    _fps.update(dt); // WASD always works; mouse look gated by mouseLookEnabled

    window.setTitle(_cursorCaptured
        ? 'dart_vulkan FPS  |  WASD=move  Space/Ctrl=fly  Shift=sprint  Esc=free mouse'
        : 'dart_vulkan FPS  |  Click or Esc to recapture mouse');
  }

  // =========================================================================
  @override
  void onRender(Renderer3D r, Camera _, double aspect) {
    final cam = _fps.toCamera(fovDegrees: 70, near: 0.05, far: 500);
    final vp  = cam.viewProjection(aspect);

    // ---- floor ------------------------------------------------------------
    r.drawMesh(_floor, mvp: vp * Transform3D().modelMatrix());

    // ---- avenue of pillars (Z axis, both sides) --------------------------
    for (var i = -5; i <= 5; i++) {
      for (final side in [-4.0, 4.0]) {
        final t = Transform3D(position: Vec3(side, 2.0, i * 6.0));
        r.drawMesh(_pillar, mvp: vp * t.modelMatrix(),
            normalMat: t.normalMatrix());

        // glowing sphere on top of each pillar
        final lamp = Transform3D(position: Vec3(side, 4.5, i * 6.0));
        r.drawMesh(_sphere,
            mvp: vp * lamp.modelMatrix(),
            normalMat: lamp.normalMatrix());
      }
    }

    // ---- arch gates across the avenue ------------------------------------
    for (final z in [-18.0, -6.0, 6.0, 18.0]) {
      // left pillar
      _drawAt(r, vp, _pillar, Vec3(-4, 2, z));
      // right pillar
      _drawAt(r, vp, _pillar, Vec3(4, 2, z));
      // cross bar
      _drawAt(r, vp, _arch, Vec3(0, 4.25, z));
    }

    // ---- buildings around the perimeter ----------------------------------
    const buildingPositions = [
      (x:  12.0, z: -12.0), (x: -12.0, z: -12.0),
      (x:  18.0, z:   0.0), (x: -18.0, z:   0.0),
      (x:  12.0, z:  12.0), (x: -12.0, z:  12.0),
      (x:  20.0, z: -20.0), (x: -20.0, z: -20.0),
      (x:  20.0, z:  20.0), (x: -20.0, z:  20.0),
    ];
    for (final pos in buildingPositions) {
      final t = Transform3D(position: Vec3(pos.x, 1.5, pos.z));
      r.drawMesh(_building,
          mvp: vp * t.modelMatrix(), normalMat: t.normalMatrix());
    }

    // ---- tall towers at corners ------------------------------------------
    for (final pos in [
      Vec3( 30, 6,  30), Vec3(-30, 6,  30),
      Vec3( 30, 6, -30), Vec3(-30, 6, -30),
    ]) {
      _drawAt(r, vp, _tallTower, pos);
    }

    // ---- central fountain (sphere on pedestal) ---------------------------
    _drawAt(r, vp, _pillar,  Vec3(0, 1.0, 0));
    final fountainSphere = Transform3D(
      position: Vec3(0, 4.5 + math.sin(_time * 1.2) * 0.3, 0),
      scale:    Vec3.one() * (0.9 + math.sin(_time * 2) * 0.1),
    );
    r.drawMesh(_sphere,
        mvp: vp * fountainSphere.modelMatrix(),
        normalMat: fountainSphere.normalMatrix());

    // ---- orbiting crates around the fountain ----------------------------
    for (var i = 0; i < 4; i++) {
      final angle = _time * 0.5 + i * math.pi / 2;
      final ct = Transform3D(
        position:    Vec3(math.cos(angle) * 3.5, 0.5, math.sin(angle) * 3.5),
        rotationDeg: Vec3(0, _time * 40 + i * 90, 15),
      );
      r.drawMesh(_crate, mvp: vp * ct.modelMatrix(),
          normalMat: ct.normalMatrix());
    }

    // ---- distance markers (colorful spheres on the floor) ---------------
    const markerColors = [Color.red, Color.green, Color.blue,
                          Color.yellow, Color.cyan, Color.magenta];
    for (var i = 0; i < markerColors.length; i++) {
      final angle = i * math.pi / 3;
      final mt = Transform3D(position: Vec3(
        math.cos(angle) * 10, 0.5, math.sin(angle) * 10));
      final markerMesh = Mesh.sphere(
          radius: 0.5, rings: 12, segments: 20, color: markerColors[i]);
      r.drawMesh(markerMesh, mvp: vp * mt.modelMatrix(),
          normalMat: mt.normalMatrix());
    }
  }

  // =========================================================================
  void _drawAt(Renderer3D r, Mat4 vp, Mesh mesh, Vec3 pos,
      {Vec3? rot, Vec3? scale}) {
    final t = Transform3D(
      position:    pos,
      rotationDeg: rot    ?? const Vec3(0, 0, 0),
      scale:       scale  ?? const Vec3(1, 1, 1),
    );
    r.drawMesh(mesh, mvp: vp * t.modelMatrix(), normalMat: t.normalMatrix());
  }

  // =========================================================================
  @override
  Future<void> run({String title = '', int width = 1280, int height = 720}) async {
    await super.run(title: title, width: width, height: height);
    for (final s in _subs) { await s.cancel(); }
    _fps.dispose();
    RxInput.dispose();
  }
}
