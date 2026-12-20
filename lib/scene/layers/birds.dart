import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame/components.dart';

import '../../art/terrarium_art.dart';
import '../depth.dart';
import '../terrarium_game.dart';
import '../window_days.dart';

/// One bird of a flight: where it flies relative to the leader (pixels
/// behind it, and up or down) and when its wings beat.
typedef FlockMember = ({ui.Offset behind, double phase});

/// A flight of far birds crossing the window, from one side to the other.
class BirdFlight {
  BirdFlight({
    required this.rightward,
    required this.row,
    required this.speed,
    required this.climb,
    required this.members,
  });

  /// Which way it crosses.
  final bool rightward;

  /// The leader's row as it sets off.
  final double row;

  /// Art pixels a second.
  final double speed;

  /// Rows risen (negative) or sunk per pixel crossed.
  final double climb;

  /// The leader first, at no offset.
  final List<FlockMember> members;

  /// How far it has flown, in art pixels.
  double flown = 0;

  /// Seconds since it set off.
  double time = 0;

  static final _sky = TerrariumArt.birds.area;

  /// How far outside the window's sides a flight starts and ends, so each
  /// bird comes in from behind the frame.
  static const margin = 8.0;

  double get _start => rightward ? _sky.left - margin : _sky.right + margin;

  double get _length =>
      _sky.width +
      2 * margin +
      members.map((m) => m.behind.dx).reduce(math.max);

  /// Whether every bird has crossed out of sight.
  bool get done => flown >= _length;

  /// Each bird's body now, to the whole coarse pixel, and its flapping frame
  /// (an index into [TerrariumArt.birdFrames]).
  List<(ui.Offset, int)> get birds {
    final dir = rightward ? 1.0 : -1.0;
    final frames = TerrariumArt.birdFrames.length;
    return [
      for (final m in members)
        (
          ui.Offset(
            TerrariumArt.snapCoarse(_start + dir * (flown - m.behind.dx)),
            TerrariumArt.snapCoarse(row + climb * flown + m.behind.dy),
          ),
          ((time + m.phase) / TerrariumArt.birds.flap).floor() % frames,
        ),
    ];
  }

  void update(double dt) {
    time += dt;
    flown += speed * dt;
  }
}

/// Far birds now and then crossing the lower panes above the town
/// ([TerrariumArt.birds]): a flight of one to a few tiny silhouettes, two
/// flapping frames each, every 8 to 24 seconds.
///
/// Seen only through the glass: they're drawn only on the sky's pixels
/// ([TerrariumArt.skyFile]), so the frame and the town stay in front. The panes are unlit, so a bird is one palette color
/// (`Lighting.bird`), graded with the frame like the sky. With Reduce
/// Motion none fly. Each bird is drawn at whole coarse pixels.
class BirdLayer extends Component with HasGameReference<TerrariumGame> {
  BirdLayer({required this.sky, math.Random? random})
    : _random = random ?? math.Random(),
      super(priority: Depth.birds) {
    _wait = _between(TerrariumArt.birds.every);
  }

  /// The sky they may cover: opaque where they may show (the art's size).
  final ui.Image sky;

  final math.Random _random;

  /// The flight crossing now, if any.
  BirdFlight? flight;

  /// Seconds until the next flight may set off.
  double get wait => _wait;
  late double _wait;

  double _between((double, double) range) =>
      range.$1 + _random.nextDouble() * (range.$2 - range.$1);

  @override
  void update(double dt) {
    if (game.reduceMotion) {
      flight = null;
      return;
    }
    final current = flight;
    if (current != null) {
      current.update(dt);
      if (current.done) flight = null;
      return;
    }
    _wait -= dt;
    if (_wait > 0) return;
    _wait = _between(TerrariumArt.birds.every);
    // None set off on a day without birds (the night).
    if (!WindowDays.all[game.windowDay.shown].birds) return;
    flight = _newFlight();
  }

  BirdFlight _newFlight() {
    final sky = TerrariumArt.birds;
    final count = 1 + _random.nextInt(sky.flock);
    // Kept far enough inside its rows that the whole flock stays in them
    // however it climbs.
    final reach =
        sky.climb * (sky.area.width + 2 * BirdFlight.margin + 8.0 * sky.flock) +
        6;
    final row = _between((sky.area.top + reach, sky.area.bottom - reach));
    return BirdFlight(
      rightward: _random.nextBool(),
      row: row,
      speed: _between(sky.speed),
      // Never so steep it leaves its rows on the way across.
      climb: _between((-sky.climb, sky.climb)),
      members: [
        (behind: ui.Offset.zero, phase: _random.nextDouble()),
        for (var k = 1; k < count; k++)
          (
            behind:
                ui.Offset(
                  4.0 * k + _random.nextInt(3),
                  (_random.nextInt(5) - 2).toDouble(),
                ) *
                TerrariumArt.coarse.toDouble(),
            phase: _random.nextDouble(),
          ),
      ],
    );
  }

  /// Every bird pixel's top-left now, whole coarse pixels.
  List<ui.Offset> get pixels {
    final current = flight;
    if (current == null) return const [];
    return [
      for (final (body, frame) in current.birds)
        for (final (y, row) in TerrariumArt.birdFrames[frame].indexed)
          for (var x = 0; x < row.length; x++)
            if (row[x] == '#')
              body +
                  (ui.Offset(x.toDouble(), y * 1.0) - TerrariumArt.birdBody) *
                      _px,
    ];
  }

  /// A bird's pixel: a coarse one, as the birds were drawn before the art
  /// went fine.
  static const double _px = TerrariumArt.coarse * 1.0;

  static final _mask = ui.Paint()
    ..blendMode = ui.BlendMode.dstIn
    ..filterQuality = ui.FilterQuality.none
    ..isAntiAlias = false;

  @override
  void render(ui.Canvas canvas) {
    final dots = pixels;
    if (dots.isEmpty) return;
    final bounds = TerrariumArt.birds.area
        .inflate(BirdFlight.margin * 3)
        .intersect(ui.Offset.zero & TerrariumArt.size);
    final paint = ui.Paint()
      ..color = game.lighting.bird
      ..isAntiAlias = false;
    canvas.saveLayer(bounds, ui.Paint());
    for (final p in dots) {
      canvas.drawRect(p & const ui.Size(_px, _px), paint);
    }
    // Only on the sky: behind the frame, the steeple and the town.
    canvas.drawImageRect(sky, bounds, bounds, _mask);
    canvas.restore();
  }
}
