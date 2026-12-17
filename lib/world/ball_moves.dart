import 'dart:math' as math;
import 'dart:ui';

import 'ball.dart';
import 'cheer.dart';
import 'critters.dart';
import 'flight.dart';

/// One way a bug stage plays the ball back: a kick, a tail smack, a
/// header. It's data, so a new bug (or a new stage) brings its own moves in
/// its manifest's `ball` list ([BallMove.fromJson]) with the frames drawn
/// for them; a stage with none plays the old way ([defaultsFor]: a hop to
/// head it, a little hop to bump it).
///
/// A move is its frames in order, each until its time ([steps]), and the
/// moment it meets the ball ([contactAt], on its strike frame) at a point
/// on its canvas ([reach], facing right: a kicking foot's tip, a tail's).
/// The game plans each throw so the ball gets to that point just then
/// (`TerrariumGame._touchesAt`), so the foot plainly hits it. A move that
/// reaches behind its feet ([backward], a tail) is played with the bug's
/// back to the ball.
///
/// A move may leave the ground ([lift]: how high its feet are, over its
/// time), for a stage that flies: it flies up to meet a ball still high,
/// kicks it and comes back down. Such a move plays only throws at least
/// [minPower] hard, so it's an occasional treat on a big throw.
class BallMove {
  const BallMove({
    required this.name,
    required this.touches,
    this.steps = const [],
    required this.contactAt,
    required this.reach,
    this.weight = 1,
    this.hopHeight = 0,
    this.lift = const [],
    this.minPower = 0,
  });

  /// From a manifest stage's `ball` list: its `name`, the `touches` it
  /// plays ([BallTouch] names), its `steps` (`[pose, until]`, seconds from
  /// the start, in order), its `contact` (seconds, while one of its steps
  /// shows), its `reach` (canvas pixels, facing right) and optionally its
  /// `weight` (how likely it is beside the others that play the same
  /// touch; 1). A step's pose may be a wing beat's name instead (`fly`,
  /// `flyKick`, `flyReach`, `flyHappy`: [cycles]), its frames cycled at
  /// the flight's pace till its time. Off the ground: its `lift`
  /// (`[time, pixels]` keys, in order: [liftAt]) and `power` (the least
  /// throw it plays, 0 to 1: [minPower]).
  factory BallMove.fromJson(Map<String, Object?> map) {
    final name = map['name'];
    if (name is! String) {
      throw const FormatException('a ball move needs a name');
    }
    final touchNames = BallTouch.values.asNameMap();
    final touches = {
      for (final t in map['touches'] as List? ?? const [])
        touchNames[t] ?? (throw FormatException('$name: no touch "$t"')),
    };
    if (touches.isEmpty) throw FormatException('$name: no touches');
    final poseNames = CritterPose.values.asNameMap();
    final steps = <(CritterPose, double)>[];
    var from = 0.0;
    for (final s in map['steps'] as List? ?? const []) {
      final (String p, double until) = switch (s) {
        [final String p, final num until] => (p, until.toDouble()),
        _ => throw FormatException('$name: a step is [pose, until]: $s'),
      };
      if (until <= from) {
        throw FormatException('$name: steps must go on in time');
      }
      if (cycles[p] case final beat?) {
        // The wing beat's frames, one a beat frame's time, cycled.
        final n = math.max(1, ((until - from) * beatPace).round());
        for (var i = 0; i < n; i++) {
          steps.add((
            beat[i % beat.length],
            i == n - 1 ? until : from + (until - from) * (i + 1) / n,
          ));
        }
      } else {
        steps.add((
          poseNames[p] ?? (throw FormatException('$name: no pose "$p"')),
          until,
        ));
      }
      from = until;
    }
    if (steps.isEmpty) throw FormatException('$name: no steps');
    final lift = <(double, double)>[
      for (final k in map['lift'] as List? ?? const [])
        switch (k) {
          [final num t, final num up] => (t.toDouble(), up.toDouble()),
          _ => throw FormatException('$name: a lift key is [time, up]: $k'),
        },
    ];
    for (var i = 1; i < lift.length; i++) {
      if (lift[i].$1 <= lift[i - 1].$1) {
        throw FormatException('$name: lift keys must go on in time');
      }
    }
    if (lift.isNotEmpty && (lift.first.$2 != 0 || lift.last.$2 != 0)) {
      throw FormatException('$name: it must leave the ground and land');
    }
    final contact = (map['contact'] as num?)?.toDouble();
    if (contact == null || contact <= 0 || contact >= steps.last.$2) {
      throw FormatException('$name: contact must be within its steps');
    }
    final reach = map['reach'];
    if (reach is! List || reach.length != 2) {
      throw FormatException('$name: reach is [x, y]');
    }
    return BallMove(
      name: name,
      touches: touches,
      steps: steps,
      contactAt: contact,
      reach: Offset((reach[0] as num).toDouble(), (reach[1] as num).toDouble()),
      weight: (map['weight'] as num?)?.toDouble() ?? 1,
      lift: lift,
      minPower: (map['power'] as num?)?.toDouble() ?? 0,
    );
  }

  /// The wing beats a step may name: cycled at [beatPace].
  static const cycles = {
    'fly': CritterPose.fly,
    'flyKick': CritterPose.flyKick,
    'flyReach': CritterPose.flyReach,
    'flyHappy': CritterPose.flyHappy,
  };

  /// Beat frames a second: the flight's ([Flight.beatRate]).
  static const beatPace = Flight.beatRate * 6;

  /// What it's called (`kick`, `tail`, `header`): for tests and tuning.
  final String name;

  /// The ways of meeting a throw it plays.
  final Set<BallTouch> touches;

  /// Its frames, each until its time in seconds from the start. Empty for
  /// a hop ([hopHeight]): a [Cheer]'s crouch, stretch and beam.
  final List<(CritterPose, double)> steps;

  /// When, from its start, it meets the ball.
  final double contactAt;

  /// Where it meets the ball on its canvas, facing right, in art pixels
  /// from the canvas's top-left (on a hop, the point on the ground in front
  /// of it: the hop's what lifts it).
  final Offset reach;

  /// How likely it is beside the others playing the same touch.
  final double weight;

  /// How high it hops, for a hop ([steps] empty); 0 for a move of frames.
  final double hopHeight;

  /// How high its feet are off the ground over its time, for a move that
  /// leaves it: `(seconds, pixels)` keys, eased between, from the ground
  /// and back to it; empty for one on the ground.
  final List<(double, double)> lift;

  /// The least hard a throw it plays (0 to 1).
  final double minPower;

  /// Whether it leaves the ground (flying up to the ball): only a stage
  /// that flies has one.
  bool get airborne => lift.isNotEmpty;

  /// How high its feet are [t] seconds in ([lift], eased between keys).
  double liftAt(double t) {
    if (lift.isEmpty || t <= lift.first.$1 || t >= lift.last.$1) return 0;
    for (var i = 1; i < lift.length; i++) {
      final (t1, h1) = lift[i];
      if (t > t1) continue;
      final (t0, h0) = lift[i - 1];
      final k = (t - t0) / (t1 - t0);
      return h0 + (h1 - h0) * k * k * (3 - 2 * k);
    }
    return 0;
  }

  /// How long it lasts.
  double get length =>
      steps.isEmpty ? Cheer.crouchTime + Cheer.hopTime + 0.4 : steps.last.$2;

  /// How far ahead of its feet it meets the ball on [stage] (behind them if
  /// negative), facing right.
  double aheadOn(CritterStage stage) => reach.dx - stage.foot.dx;

  /// How high above its feet it meets the ball on [stage].
  double upOn(CritterStage stage) => stage.foot.dy - reach.dy;

  /// Whether it meets the ball behind it on [stage]: played with its back
  /// to the ball.
  bool backwardOn(CritterStage stage) => aheadOn(stage) < 0;

  /// The frame it shows [t] seconds in (null past its [steps]; a hop has
  /// none: [Cheer] draws it).
  CritterPose? poseAt(double t) {
    for (final (pose, until) in steps) {
      if (t < until) return pose;
    }
    return null;
  }

  /// The old moves, for a stage whose manifest gives none: it hops to head
  /// it, and bumps it with a little hop at its front.
  static List<BallMove> defaultsFor(CritterStage stage) => [
    header,
    BallMove(
      name: 'bump',
      touches: const {
        BallTouch.volley,
        BallTouch.bounce,
        BallTouch.roll,
        BallTouch.rest,
      },
      contactAt: Cheer.crouchTime + Cheer.hopTime * BallGame.kickShare,
      reach: Offset(stage.foot.dx + stage.frontReach, stage.foot.dy),
      hopHeight: BallGame.kickHop,
    ),
  ];

  /// A header: a hop, meeting the ball on the top of its head at the top
  /// of it (where on the head is the stage's `head`).
  static const header = BallMove(
    name: 'header',
    touches: {BallTouch.header},
    contactAt: Cheer.crouchTime + Cheer.hopTime / 2,
    reach: Offset.zero,
    hopHeight: Cheer.hopHeight,
  );
}
