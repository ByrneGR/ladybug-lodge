import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flame/components.dart';

import '../../art/palette.dart';
import '../../art/terrarium_art.dart';
import '../depth.dart';
import '../terrarium_game.dart';

/// A glint of sun on the pond: a pixel that flares into a little cross and
/// back ([PondLife.glintFor]).
class Glint {
  Glint(this.at);
  final ui.Offset at;
  double age = 0;
}

/// A drop of spray thrown up where the falls land, falling back.
class Spray {
  Spray(this.from, this.velocity);
  final ui.Offset from;
  ui.Offset velocity;
  late ui.Offset at = from;
}

/// A soft puff of mist rising off the falls' foot.
class Mist {
  Mist(this.at, this.drift);
  ui.Offset at;
  final double drift;
  double age = 0;
}

/// Life on the waterfall's pond, over the water the art paints
/// ([TerrariumArt.water]): glints of sun winking on its surface, drops of
/// spray jumping up where the falls land and falling back, and soft mist
/// rising off them.
///
/// Glints and spray are crisp pixels on the art's grid, in the palette's
/// creams; the mist is soft, like the light in the air. It sorts just in
/// front of the waterfall's rocks ([footRow]), so a critter in front of
/// the pond still draws over it. With Reduce Motion there's none: the
/// pond is as painted.
class PondLife extends Component with HasGameReference<TerrariumGame> {
  PondLife({required this.water, math.Random? random})
    : _random = random ?? math.Random(),
      super(priority: Depth.of(footRow) + 1);

  /// The water's frames (`water_frames.png`): its first cell says which
  /// pixels are water.
  final ui.Image water;

  final math.Random _random;

  /// Just in front of the waterfall's rocks (its occluder's `baseY`).
  static const footRow = 241.0;

  /// Where the falls land: spray and mist come up from here. Keep it
  /// inside `FOAM` in `build_water.py`.
  static const foam = ui.Rect.fromLTRB(262, 208, 298, 214);

  /// The pond's top row: glints wink only below it, off the foam.
  static const pondTop = 213.0;

  /// About how many glints, drops and puffs a second.
  static const glintRate = 2.2;
  static const sprayRate = 5.0;
  static const mistRate = 1.4;

  /// How long a glint lasts, seconds; its cross shows in the middle third.
  static const glintFor = 0.45;

  /// Art pixels a second a drop falls faster each second.
  static const gravity = 85.0;

  /// How long a puff of mist lasts, seconds, and how much it shows at most.
  static const mistFor = 2.6;
  static const mistShows = 0.13;

  /// The pond's pixels glints may wink on.
  final pond = <ui.Offset>[];
  late final Set<ui.Offset> _onPond = pond.toSet();

  final glints = <Glint>[];
  final spray = <Spray>[];
  final mist = <Mist>[];

  @override
  Future<void> onLoad() async {
    final frames = TerrariumArt.water;
    final rect = frames.rect;
    final bytes = (await water.toByteData())!.buffer.asUint8List();
    pond.addAll(pondPixels(bytes, water.width, rect));
  }

  /// The water's pixels in the first frame's cell, in the jar, that are
  /// the pond's: below [pondTop] and off the [foam].
  static List<ui.Offset> pondPixels(Uint8List rgba, int width, ui.Rect rect) {
    final out = <ui.Offset>[];
    for (var y = 0; y < rect.height; y++) {
      for (var x = 0; x < rect.width; x++) {
        if (rgba[(y * width + x) * 4 + 3] == 0) continue;
        final p = ui.Offset(rect.left + x, rect.top + y);
        if (p.dy < pondTop || foam.inflate(2).contains(p)) continue;
        out.add(p);
      }
    }
    return out;
  }

  bool _chance(double rate, double dt) => _random.nextDouble() < rate * dt;

  @override
  void update(double dt) {
    if (game.reduceMotion) {
      glints.clear();
      spray.clear();
      mist.clear();
      return;
    }
    final r = _random;
    for (final g in glints) {
      g.age += dt;
    }
    glints.removeWhere((g) => g.age >= glintFor);
    if (pond.isNotEmpty && glints.length < 5 && _chance(glintRate, dt)) {
      glints.add(Glint(pond[r.nextInt(pond.length)]));
    }

    for (final s in spray) {
      s.velocity = s.velocity.translate(0, gravity * dt);
      s.at += s.velocity * dt;
    }
    spray.removeWhere((s) => s.velocity.dy > 0 && s.at.dy >= s.from.dy);
    if (spray.length < 14 && _chance(sprayRate, dt)) {
      final from = ui.Offset(
        foam.left + r.nextDouble() * foam.width,
        foam.top + r.nextDouble() * foam.height,
      );
      spray.add(
        Spray(
          from,
          ui.Offset(-7 + r.nextDouble() * 14, -16 - r.nextDouble() * 14),
        ),
      );
    }

    for (final m in mist) {
      m.age += dt;
      m.at = m.at.translate(m.drift * dt, -4.5 * dt);
    }
    mist.removeWhere((m) => m.age >= mistFor);
    if (mist.length < 6 && _chance(mistRate, dt)) {
      mist.add(
        Mist(
          ui.Offset(
            foam.left + 4 + r.nextDouble() * (foam.width - 8),
            foam.top + 2,
          ),
          -2.5 + r.nextDouble() * 5,
        ),
      );
    }
  }

  /// How much a puff of mist [age] seconds old shows: in fast, out slow.
  static double mistAt(double age) {
    final k = age / mistFor;
    if (k <= 0 || k >= 1) return 0;
    final rise = math.min(1.0, k / 0.2);
    return mistShows * rise * (1 - k);
  }

  @override
  void render(ui.Canvas canvas) {
    if (game.reduceMotion) return;
    final paint = ui.Paint()..isAntiAlias = false;
    void dot(double x, double y, ui.Color c) {
      paint.color = c;
      canvas.drawRect(ui.Rect.fromLTWH(x, y, 1, 1), paint);
    }

    final soft = ui.Paint()
      ..blendMode = ui.BlendMode.screen
      ..maskFilter = const ui.MaskFilter.blur(ui.BlurStyle.normal, 2.5);
    for (final m in mist) {
      final a = mistAt(m.age);
      if (a <= 0) continue;
      soft.color = Palette.cream3.withValues(alpha: a);
      canvas.drawCircle(m.at, 3 + 4 * (m.age / mistFor), soft);
    }

    for (final s in spray) {
      dot(s.at.dx.floorToDouble(), s.at.dy.floorToDouble(), Palette.cream2);
    }

    for (final g in glints) {
      final x = g.at.dx, y = g.at.dy;
      final k = g.age / glintFor;
      dot(x, y, k < 0.2 || k > 0.8 ? Palette.cream2 : Palette.cream3);
      if (k >= 1 / 3 && k <= 2 / 3) {
        for (final (dx, dy) in const [(-1, 0), (1, 0), (0, -1), (0, 1)]) {
          // Only on the water: never over the rocks round it.
          if (!_onPond.contains(g.at.translate(dx * 1.0, dy * 1.0))) continue;
          dot(x + dx, y + dy, Palette.cream2);
        }
      }
    }
  }
}
