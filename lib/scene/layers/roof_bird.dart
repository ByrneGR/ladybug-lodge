import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame/components.dart';

import '../../art/palette.dart';
import '../../art/terrarium_art.dart';
import '../depth.dart';
import '../terrarium_game.dart';
import '../window_days.dart';

/// The robin's colors on a day through the window (`WindowDay.robin`):
/// palette colors, as the view is drawn as painted, outside the light.
class RobinColors {
  const RobinColors({
    required this.back,
    required this.shade,
    required this.light,
    required this.breast,
    required this.breastShade,
    required this.belly,
    required this.eye,
    required this.beak,
  });

  final ui.Color back;
  final ui.Color shade;
  final ui.Color light;
  final ui.Color breast;
  final ui.Color breastShade;
  final ui.Color belly;
  final ui.Color eye;

  /// Its beak and legs.
  final ui.Color beak;

  /// The painting's midday: the art's own colors.
  static const midday = RobinColors(
    back: Palette.dirt0,
    shade: Palette.room1,
    light: Palette.room35,
    breast: Palette.wood15,
    breastShade: Palette.wood11,
    belly: Palette.rock12,
    eye: Palette.chitin0,
    beak: Palette.room0,
  );

  /// The color of a pixel of [TerrariumArt.robinFrames], by its letter.
  ui.Color? of(String pixel) => switch (pixel) {
    'B' => back,
    'b' => shade,
    'L' => light,
    'R' => breast,
    'r' => breastShade,
    'W' => belly,
    'E' => eye,
    'K' => beak,
    _ => null,
  };

  List<ui.Color> get all => [
    back,
    shade,
    light,
    breast,
    breastShade,
    belly,
    eye,
    beak,
  ];
}

/// What the robin is doing.
enum RobinDoing { arriving, perched, leaving }

/// The robin on one visit: it flies in from beyond one side of the window,
/// lands on a ridge ([perch]), potters about on it a while and flies off.
class Robin {
  Robin({
    required this.perch,
    required ui.Offset from,
    required ui.Offset to,
    required this.stay,
    required this.random,
  }) : feet = from,
       facingRight = to.dx >= from.dx {
    _fly(from, to, landing: true);
  }

  final Perch perch;

  /// Seconds it stays on the ridge once it's landed.
  final double stay;

  final math.Random random;

  /// Where its feet are, in art pixels.
  ui.Offset feet;

  bool facingRight;

  RobinDoing doing = RobinDoing.arriving;

  /// Its pose: a key of [TerrariumArt.robinFrames].
  String pose = 'up';

  double _time = 0;

  // The flight: a curve from [_from] to [_to] bent toward [_bend].
  ui.Offset _from = ui.Offset.zero;
  ui.Offset _to = ui.Offset.zero;
  ui.Offset _bend = ui.Offset.zero;
  double _flight = 1;
  double _flown = 0;

  // On the ridge.
  double _perched = 0;
  double _poseLeft = 0;
  double _actWait = 0;

  /// Whether it has flown out of sight.
  bool get done => doing == RobinDoing.leaving && _flown >= _flight;

  static const _sky = TerrariumArt.robin;

  double _between((double, double) r) =>
      r.$1 + random.nextDouble() * (r.$2 - r.$1);

  void _fly(ui.Offset from, ui.Offset to, {required bool landing}) {
    _from = from;
    _to = to;
    // Coming in it drops early and glides in level to land; going it
    // takes off level and climbs away.
    _bend = landing
        ? ui.Offset((from.dx + to.dx) / 2, to.dy - 4)
        : ui.Offset(from.dx + (to.dx - from.dx) * 0.4, from.dy - 3);
    _flight = (to - from).distance / _sky.speed;
    _flown = 0;
    facingRight = to.dx >= from.dx;
  }

  ui.Offset _along(double t) {
    final u = 1 - t;
    return _from * (u * u) + _bend * (2 * u * t) + _to * (t * t);
  }

  /// Flies off now, out past the side it faces.
  void leave() {
    if (doing == RobinDoing.leaving) return;
    final view = TerrariumArt.view;
    final away = ui.Offset(
      facingRight ? view.right + 12 : view.left - 12,
      math.max(view.top + 6, feet.dy - 34 - random.nextDouble() * 16),
    );
    doing = RobinDoing.leaving;
    _fly(feet, away, landing: false);
  }

  void update(double dt) {
    _time += dt;
    switch (doing) {
      case RobinDoing.arriving:
      case RobinDoing.leaving:
        _flown += dt;
        final t = (_flown / _flight).clamp(0.0, 1.0);
        // Slowing as it lands, gathering speed as it goes.
        final eased = doing == RobinDoing.arriving
            ? 1 - math.pow(1 - t, 1.6).toDouble()
            : math.pow(t, 1.4).toDouble();
        feet = _along(eased);
        pose = (_time / _sky.flap).floor().isEven ? 'up' : 'down';
        if (doing == RobinDoing.arriving && t >= 1) {
          doing = RobinDoing.perched;
          feet = _to;
          pose = 'sit';
          _actWait = _between(_sky.actEvery);
        }
      case RobinDoing.perched:
        _perched += dt;
        if (_poseLeft > 0) {
          _poseLeft -= dt;
          if (_poseLeft <= 0) pose = 'sit';
          return;
        }
        if (_perched >= stay) {
          leave();
          return;
        }
        _actWait -= dt;
        if (_actWait <= 0) {
          _actWait = _between(_sky.actEvery);
          act();
        }
    }
  }

  /// Does one thing on the ridge: blinks, pecks, flicks its tail, hops
  /// along or turns round.
  void act() {
    switch (random.nextInt(6)) {
      case 0 || 1:
        pose = 'blink';
        _poseLeft = 0.15;
      case 2:
        pose = 'peck';
        _poseLeft = 0.3;
      case 3:
        pose = 'flick';
        _poseLeft = 0.2;
      case 4:
        hop();
      default:
        facingRight = !facingRight;
    }
  }

  /// A little hop along the ridge, the way it faces if there's room.
  void hop() {
    final step = 2.0 + random.nextInt(3);
    var dir = facingRight ? 1.0 : -1.0;
    if (feet.dx + dir * step > perch.right ||
        feet.dx + dir * step < perch.left) {
      dir = -dir;
      facingRight = !facingRight;
    }
    feet = ui.Offset(
      (feet.dx + dir * step).clamp(perch.left, perch.right),
      feet.dy,
    );
    pose = 'hop';
    _poseLeft = 0.2;
  }
}

/// A robin that now and then flies in and lands on one of the near roofs
/// ([TerrariumArt.robin]), blinks, pecks, flicks its tail, hops along the
/// ridge and turns about, then flies off out of the window's view. Drawn
/// on fine pixels ([TerrariumArt.robinFrames]) in the day's own colors
/// (`WindowDay.robin`), only in the window's opening ([TerrariumArt.view]).
/// None at night (it flies off if night comes while it's there), and none
/// with Reduce Motion.
class RoofBird extends Component with HasGameReference<TerrariumGame> {
  RoofBird({math.Random? random})
    : _random = random ?? math.Random(),
      super(priority: Depth.roofBird) {
    _wait = _between(TerrariumArt.robin.firstVisit);
  }

  final math.Random _random;

  /// The robin visiting now, if any.
  Robin? robin;

  /// Seconds till the next visit may start.
  double get wait => _wait;
  late double _wait;

  RobinColors _colors = RobinColors.midday;

  double _between((double, double) r) =>
      r.$1 + _random.nextDouble() * (r.$2 - r.$1);

  @override
  void update(double dt) {
    if (game.reduceMotion) {
      robin = null;
      return;
    }
    final colors = WindowDays.all[game.windowDay.shown].robin;
    if (colors != null) _colors = colors;
    final current = robin;
    if (current != null) {
      if (colors == null) current.leave();
      current.update(dt);
      if (current.done) {
        robin = null;
        _wait = _between(TerrariumArt.robin.every);
      }
      return;
    }
    _wait -= dt;
    if (_wait > 0) return;
    _wait = _between(TerrariumArt.robin.every);
    if (colors != null) visit();
  }

  /// A robin flies in now, toward a ridge picked at random.
  void visit() {
    final sky = TerrariumArt.robin;
    final perch = sky.perches[_random.nextInt(sky.perches.length)];
    final to = ui.Offset(
      (perch.left + _random.nextDouble() * (perch.right - perch.left))
          .roundToDouble(),
      perch.row - 1,
    );
    final view = TerrariumArt.view;
    // From whichever side it's further from, so it crosses some of the
    // view on its way.
    final fromLeft = to.dx > view.center.dx;
    final from = ui.Offset(
      fromLeft ? view.left - 12 : view.right + 12,
      math.max(view.top + 6, to.dy - 30 - _random.nextDouble() * 24),
    );
    robin = Robin(
      perch: perch,
      from: from,
      to: to,
      stay: _between(sky.stay),
      random: _random,
    );
  }

  /// Every pixel of the robin now: its top-left (whole art pixels) and its
  /// letter in [TerrariumArt.robinFrames].
  List<(ui.Offset, String)> get pixels {
    final r = robin;
    if (r == null) return const [];
    final frame = TerrariumArt.robinFrames[r.pose]!;
    const feet = TerrariumArt.robinFeet;
    final width = frame.first.length;
    final x0 = r.feet.dx.floorToDouble();
    final y0 = r.feet.dy.floorToDouble() - feet.dy;
    return [
      for (final (y, row) in frame.indexed)
        for (var x = 0; x < width; x++)
          if (row[x] != '.')
            (
              // Facing left, mirrored about its feet.
              ui.Offset(
                r.facingRight ? x0 + x - feet.dx : x0 - x + feet.dx,
                y0 + y,
              ),
              row[x],
            ),
    ];
  }

  @override
  void render(ui.Canvas canvas) {
    final dots = pixels;
    if (dots.isEmpty) return;
    canvas
      ..save()
      ..clipRect(TerrariumArt.view);
    final paint = ui.Paint()..isAntiAlias = false;
    for (final (p, letter) in dots) {
      final color = _colors.of(letter);
      if (color == null) continue;
      paint.color = color;
      canvas.drawRect(p & const ui.Size(1, 1), paint);
    }
    canvas.restore();
  }
}
