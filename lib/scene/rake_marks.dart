import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame/components.dart';

import '../art/palette.dart';
import '../art/terrarium_art.dart';
import '../world/litter.dart';
import '../world/rake.dart';
import 'depth.dart';
import 'ground_mark.dart';
import 'scene_light.dart';

/// Contact-shadow gray for [steps] light-ramp steps darker.
ui.Paint shadePaint(double steps) {
  final g = (255 * steps / SceneLight.day.shadeSteps).round().clamp(0, 255);
  return ui.Paint()
    ..isAntiAlias = false
    ..color = ui.Color.fromARGB(255, g, g, g);
}

/// Every piece of debris's shadow on the moss under it: a low oval from
/// its middle row down, [steps] darker, so it lies on the moss rather than
/// floating over it. A piece the rake carries is drawn [shiftOf] aside
/// (the pile's drag), and its shadow with it. A piece falling in casts a
/// smaller shadow ([shareOf]), growing as it comes down, and none while it
/// waits its turn. On the open moss, so nothing is drawn in front of it.
class DebrisShadows implements GroundMark {
  DebrisShadows(
    this.litter,
    this.widthOf, {
    ui.Offset Function(int)? shiftOf,
    double Function(int)? shareOf,
  }) : shiftOf = shiftOf ?? ((_) => ui.Offset.zero),
       shareOf = shareOf ?? ((_) => 1);

  final Litter litter;

  /// How wide a kind of debris is (art pixels), by its id; null if it
  /// isn't drawn.
  final double? Function(String kind) widthOf;

  /// How far a piece is drawn from where it lies, by its id.
  final ui.Offset Function(int id) shiftOf;

  /// How big a piece's shadow is, as a share of its full size, by its id:
  /// 0 for none.
  final double Function(int id) shareOf;

  /// How many light-ramp steps darker its middle is.
  static const steps = 1.0;

  @override
  Object get look => (
    litter.changes,
    Object.hashAll([
      for (final d in litter.pieces) (shiftOf(d.id), shareOf(d.id)),
    ]),
  );

  @override
  ui.Rect get area => ui.Offset.zero & TerrariumArt.size;

  @override
  int get priority => 1 << 40;

  @override
  void paint(ui.Canvas canvas) {
    final paint = shadePaint(steps);
    for (final d in litter.pieces) {
      final w = widthOf(d.kind);
      final share = shareOf(d.id);
      if (w == null || share <= 0) continue;
      final at = d.at + shiftOf(d.id);
      final x = at.dx.roundToDouble(), y = at.dy.roundToDouble();
      final half = math.max(1.0, (math.max(2.0, w / 2 - 2) * share).round());
      final tall = math.max(1.0, (4 * share).roundToDouble());
      canvas.drawOval(ui.Rect.fromLTRB(x - half, y, x + half, y + tall), paint);
    }
  }
}

/// The furrows the rake's tines combed in the moss ([Rake.furrows]): a
/// pixel under each tine ([Rake.tines]) where it combs ([Rake.combs]),
/// [Rake.furrowSteps] darker, fluffing back up ([Rake.furrowDepth]) in
/// [shades] steps, so the art is relit only that often for it. On sand
/// ([Rake.sandAt]) each is a zen garden's groove: [Rake.sandSteps] deep
/// with its sunward wall [Rake.sandWallSteps] beside it ([Rake.wallOf]),
/// keeping its lines far longer.
class RakeFurrows implements GroundMark {
  RakeFurrows(this.rake, this.clock);

  final Rake rake;

  /// The scene's seconds.
  final double Function() clock;

  static const shades = 8;

  static int shadeOf(double age, {bool sand = false}) =>
      (Rake.furrowDepth(age, sand: sand) * shades).round();

  @override
  Object get look {
    final f = rake.furrows;
    if (f.isEmpty) return 0;
    final now = clock();
    // Every furrow's shade, run-length counted, so any one easing out
    // relights (cheap: a few runs, as furrows are combed in time order).
    final runs = <int>[];
    var last = -1;
    for (final p in f) {
      final s = shadeOf(now - p.at, sand: p.sand) * 2 + (p.sand ? 1 : 0);
      if (s != last) runs.add(s);
      last = s;
    }
    return (f.length, f.last.head, f.first.at, Object.hashAll(runs));
  }

  @override
  ui.Rect get area => ui.Offset.zero & TerrariumArt.size;

  @override
  int get priority => 1 << 40;

  @override
  void paint(ui.Canvas canvas) {
    final now = clock();
    final paints = <double, ui.Paint>{};
    ui.Paint paintOf(double steps) => paints[steps] ??= shadePaint(steps);
    // Walls first, so a groove crossing another's wall stays its depth.
    for (final wall in [true, false]) {
      for (final f in rake.furrows) {
        final age = now - f.at;
        final mossShade = shadeOf(age);
        final sandShade = f.sand ? shadeOf(age, sand: true) : 0;
        final side = Rake.wallOf(f.direction);
        for (final m in f.marks) {
          final shade = m.sand ? sandShade : mossShade;
          if (shade == 0) continue;
          final share = shade / shades;
          if (!m.sand) {
            if (wall) continue;
            canvas.drawRect(
              ui.Rect.fromLTWH(m.at.dx, m.at.dy, 1, 1),
              paintOf(Rake.furrowSteps * share),
            );
            continue;
          }
          final p = wall ? m.at + side : m.at;
          canvas.drawRect(
            ui.Rect.fromLTWH(p.dx, p.dy, 1, 1),
            paintOf((wall ? Rake.sandWallSteps : Rake.sandSteps) * share),
          );
        }
      }
    }
  }
}

/// Flecks of moss kicked up off the rake's tines as it pulls (more at
/// speed): one-pixel specks in the moss's light greens that hop up and
/// back behind it and drop, on whole art pixels. The scene makes none with
/// Reduce Motion.
class RakeFlecks extends Component {
  RakeFlecks({math.Random? random})
    : _random = random ?? math.Random(),
      super(priority: Depth.guide - 1);

  final math.Random _random;

  /// How many flecks a pixel of pull kicks up: [base], and up to [fast]
  /// more at [fullSpeed] (art pixels a second) or more.
  static const base = 0.05, fast = 0.25, fullSpeed = 200.0;

  /// How fast they fall, in art pixels a second each second.
  static const gravity = 260.0;

  static const colors = [Palette.turf8, Palette.turf9, Palette.turf10];

  final _flecks = <_Fleck>[];

  /// How many are in the air.
  int get count => _flecks.length;

  /// The rake's head went [distance] art pixels its [way] (a unit step,
  /// its [Rake.direction] [direction]) to [head] at [speed]: kicks up flecks off
  /// its tines, back the way it came, in [colors] (the moss's, or the
  /// ground it's combing: `TerrariumGame.specksAt`).
  void kick(
    ui.Offset head,
    ui.Offset way,
    double distance,
    double speed, {
    int direction = Rake.right,
    List<ui.Color> colors = RakeFlecks.colors,
  }) {
    final share = base + fast * (speed.abs() / fullSpeed).clamp(0.0, 1.0);
    var n = distance * share;
    while (n > 0) {
      if (n < 1 && _random.nextDouble() > n) break;
      n -= 1;
      final tine = Rake.tines[_random.nextInt(Rake.tines.length)];
      _flecks.add(
        _Fleck(
          at: Rake.tineAt(head, tine, direction: direction),
          v:
              -way * (12 + _random.nextDouble() * 40) +
              ui.Offset(0, -(28 + _random.nextDouble() * 46)),
          life: 0.3 + _random.nextDouble() * 0.3,
          paint: ui.Paint()..color = colors[_random.nextInt(colors.length)],
        ),
      );
    }
  }

  @override
  void update(double dt) {
    for (final f in _flecks) {
      f.age += dt;
      f.at += f.v * dt;
      f.v = f.v.translate(0, gravity * dt);
    }
    _flecks.removeWhere((f) => f.age >= f.life);
  }

  @override
  void render(ui.Canvas canvas) {
    for (final f in _flecks) {
      canvas.drawRect(
        ui.Rect.fromLTWH(
          f.at.dx.roundToDouble(),
          f.at.dy.roundToDouble(),
          1,
          1,
        ),
        f.paint,
      );
    }
  }
}

class _Fleck {
  _Fleck({
    required this.at,
    required this.v,
    required this.life,
    required this.paint,
  });

  ui.Offset at, v;
  final double life;
  final ui.Paint paint;
  double age = 0;
}
