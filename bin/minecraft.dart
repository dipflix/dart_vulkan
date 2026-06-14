// Minecraft-like voxel demo using the dart_vulkan engine.
//
// Controls (click window to capture mouse):
//   WASD        — move
//   Space       — jump / fly up
//   Left Shift  — fly down (fly mode)
//   F           — toggle fly mode
//   1-7         — select hotbar block
//   Scroll      — change hotbar slot
//   LMB         — break block
//   RMB         — place block
//   Esc         — release mouse

import 'dart:async';
import 'package:dart_vulkan/dart_vulkan.dart';
import 'mc/atlas.dart';
import 'mc/block.dart';
import 'mc/chunk.dart';
import 'mc/world.dart';
import 'mc/player.dart';
import 'mc/raycast.dart';

void main() => MinecraftGame().run(
      title: 'dart_vulkan Minecraft',
      width: 1280,
      height: 720,
    );

// ---------------------------------------------------------------------------

class MinecraftGame extends Game {
  late World    _world;
  late McPlayer _player;
  late Mesh     _blockOutline;

  bool _captured   = false;
  int  _hotbarSlot = 0;
  ({int x, int y, int z, Vec3 normal})? _target;

  // Block-break progress (hold LMB)
  bool   _lmbHeld      = false;
  double _breakProgress = 0; // 0–1
  static const _breakTime = 0.8; // seconds to break a block

  // FPS tracking
  int    _frameCount = 0;
  double _fpsTimer   = 0;
  int    _fps        = 0;

  final _subs = <StreamSubscription>[];

  // =========================================================================
  @override
  Future<void> onLoad() async {
    _world  = World(seed: 42);
    _player = McPlayer(position: const Vec3(8, 70, 8));

    // Pre-load chunks so the terrain heightmap is available before spawn
    _world.updateChunks(_player.position.x, _player.position.z);
    _spawnOnGround();

    // Slightly enlarged box with inverted winding = silhouette-only outline
    _blockOutline = Mesh.box(
      w: 1.018, h: 1.018, d: 1.018,
      color: const Color(1.0, 0.85, 0.0, 1.0),
    ).invertedWinding();

    renderer.loadTexture(buildAtlas(), kAtlasSize, kAtlasSize);
    _setupInput();
  }

  // Find solid ground below the spawn XZ and place the player on top.
  void _spawnOnGround() {
    final sx = _player.position.x.floor();
    final sz = _player.position.z.floor();
    for (var y = kChunkH - 1; y >= 0; y--) {
      if (_world.getBlock(sx, y, sz).isSolid) {
        _player.position = Vec3(sx + 0.5, y + 1.0, sz + 0.5);
        return;
      }
    }
  }

  // =========================================================================
  // Input
  // =========================================================================

  void _setupInput() {
    // LMB press: capture cursor; track hold for block breaking
    _subs.add(RxInput.mouseButtons
        .where((e) => e.button == MouseButton.left)
        .listen((e) {
      if (e.action == 1) {
        if (!_captured) {
          _captured = true;
          window.setCursorMode(CursorMode.captured);
          _player.enableLook();
        } else {
          _lmbHeld = true;
        }
      } else if (e.action == 0) {
        _lmbHeld = false;
        _breakProgress = 0;
      }
    }));

    // RMB: place block
    _subs.add(RxInput.mouseButtons
        .where((e) => e.button == MouseButton.right && e.action == 1)
        .listen((_) {
      if (_captured) { _placeBlock(); }
    }));

    // Key events
    _subs.add(RxInput.keyEvents.where((e) => e.isPress).listen(_onKey));

    // Scroll wheel → cycle hotbar
    _subs.add(RxInput.scroll.listen((s) {
      if (!_captured) return;
      final delta = -s.y.sign.toInt();
      _hotbarSlot = (_hotbarSlot + delta + kHotbar.length) % kHotbar.length;
    }));
  }

  void _onKey(KeyEvent e) {
    switch (e.key) {
      case Key.escape:
        if (_captured) {
          _captured = false;
          window.setCursorMode(CursorMode.normal);
          _player.disableLook();
        }
      case Key.f:
        _player.flyMode = !_player.flyMode;
      default:
        // Digit keys 1–7 (ASCII 49–55) select hotbar slots
        if (e.key >= 49 && e.key <= 49 + kHotbar.length - 1) {
          _hotbarSlot = e.key - 49;
        }
    }
  }

  void _placeBlock() {
    final t = _target;
    if (t == null) return;
    _world.setBlock(
      t.x + t.normal.x.round(),
      t.y + t.normal.y.round(),
      t.z + t.normal.z.round(),
      kHotbar[_hotbarSlot],
    );
  }

  // =========================================================================
  @override
  void onUpdate(double dt) {
    if (_captured) {
      _player.update(dt, RxInput.currentKeys, _world);
    }
    _world.updateChunks(_player.position.x, _player.position.z);
    _target = _captured
        ? castRay(_player.eyePos, _player.forward, McPlayer.reach, _world)
        : null;

    // Hold-to-break: advance progress while LMB is held on a block
    if (_lmbHeld && _captured) {
      final t = _target;
      if (t != null) {
        _breakProgress += dt / _breakTime;
        if (_breakProgress >= 1.0) {
          _world.setBlock(t.x, t.y, t.z, BlockType.air);
          _breakProgress = 0;
        }
      } else {
        _breakProgress = 0;
      }
    }

    // FPS counter (updated once per second)
    _frameCount++;
    _fpsTimer += dt;
    if (_fpsTimer >= 1.0) {
      _fps = _frameCount;
      _frameCount = 0;
      _fpsTimer -= 1.0;
    }

    final p   = _player.position;
    final fly = _player.flyMode ? ' [FLY]' : '';
    window.setTitle(
      'Minecraft$fly  '
      'X:${p.x.toStringAsFixed(1)} '
      'Y:${p.y.toStringAsFixed(1)} '
      'Z:${p.z.toStringAsFixed(1)}'
      '  |  FPS:$_fps'
      '  |  F=fly  Ctrl=sprint  1-7=block  LMB=break  RMB=place  Esc=cursor',
    );
  }

  // =========================================================================
  @override
  void onRender(Renderer3D r, Camera _, double aspect) {
    final vp = _player.toCamera().viewProjection(aspect);

    for (final chunk in _world.visibleChunks(
        _player.position.x, _player.position.z, vp)) {
      chunk.draw(r, vp);
    }

    // Block highlight outline
    final t = _target;
    if (t != null) {
      final model = Mat4.translation(Vec3(t.x + 0.5, t.y + 0.5, t.z + 0.5));
      r.drawMesh(_blockOutline, mvp: vp * model);
    }
  }

  // =========================================================================
  @override
  void onImGui() => _drawHud();

  void _drawHud() {
    final W = window.width.toDouble();
    final H = window.height.toDouble();

    // Crosshair
    _hudWin('##xhair', W / 2 - 12, H / 2 - 14, 24, 24, 0, () {
      ImGui.textColored(1, 1, 1, 0.9, '  +');
    });

    // Hotbar
    const slotW  = 46.0;
    final barW   = slotW * kHotbar.length + 12;
    _hudWin('##hotbar', W / 2 - barW / 2, H - 66, barW, 54, 0.65, () {
      for (var i = 0; i < kHotbar.length; i++) {
        if (i > 0) { ImGui.sameLine(); }
        if (i == _hotbarSlot) {
          ImGui.pushStyleColor(ImGuiCol.button, 0.78, 0.58, 0.08, 1.0);
        }
        ImGui.button(_label(kHotbar[i]), width: slotW - 4, height: 38);
        if (i == _hotbarSlot) { ImGui.popStyleColor(); }
      }
    });

    // Block break progress bar (appears above crosshair while holding LMB)
    if (_lmbHeld && _breakProgress > 0 && _target != null) {
      _hudWin('##break', W / 2 - 60, H / 2 - 38, 120, 14, 0.7, () {
        final filled = (_breakProgress * 116).round();
        final bar = '█' * (filled ~/ 4);
        ImGui.textColored(1.0, 0.65, 0.1, 1.0, bar.padRight(29));
      });
    }

    // "Click to capture" hint when mouse is free
    if (!_captured) {
      _hudWin('##hint', W / 2 - 130, H / 2 - 24, 260, 34, 0.55, () {
        ImGui.textColored(1, 1, 0.4, 1, '  Click to capture mouse');
      });
    }
  }

  void _hudWin(String id, double x, double y, double w, double h,
      double alpha, void Function() body) {
    ImGui.setNextWindowPos(x, y, cond: ImGuiCond.always);
    ImGui.setNextWindowSize(w, h, cond: ImGuiCond.always);
    ImGui.setNextWindowBgAlpha(alpha);
    ImGui.begin(id,
        flags: ImGuiWinFlags.noDecoration | ImGuiWinFlags.noMove |
               ImGuiWinFlags.noNav       | ImGuiWinFlags.noBringToFront);
    body();
    ImGui.end();
  }

  static String _label(BlockType t) => switch (t) {
    BlockType.grass  => 'Grass',
    BlockType.dirt   => 'Dirt',
    BlockType.stone  => 'Stone',
    BlockType.wood   => 'Wood',
    BlockType.leaves => 'Leaf',
    BlockType.sand   => 'Sand',
    BlockType.gravel => 'Gravel',
    _                => t.name,
  };

  // =========================================================================
  @override
  Future<void> run({String title = '', int width = 1280, int height = 720}) async {
    await super.run(title: title, width: width, height: height);
    for (final s in _subs) { await s.cancel(); }
    _player.dispose();
    _world.dispose();
    RxInput.dispose();
  }
}
