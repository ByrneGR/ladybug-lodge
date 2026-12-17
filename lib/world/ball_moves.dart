import 'dart:ui';

import 'ball.dart';
import 'cheer.dart';
import 'critters.dart';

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
class BallMove {
  const BallMove({
    required this.name,
    required this.touches,
    this.steps = const [],
    required this.contactAt,
    required this.reach,
    this.weight = 1,
    this.hopHeight = 0,
  });

  /// From a manifest stage's `ball` list: its `name`, the `touches` it
  /// plays ([BallTouch] names), its `steps` (`[pose, until]`, seconds from
  /// the start, in order), its `contact` (seconds, while one of its steps
  /// shows), its `reach` (canvas pixels, facing right) and optionally its
  /// `weight` (how likely it is beside the others that play the same
  /// touch; 1).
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
    final steps = <(CritterPose, double)>[
      for (final s in map['steps'] as List? ?? const [])
        switch (s) {
          [final String p, final num until] => (
            poseNames[p] ?? (throw FormatException('$name: no pose "$p"')),
            until.toDouble(),
          ),
          _ => throw FormatException('$name: a step is [pose, until]: $s'),
        },
    ];
    if (steps.isEmpty) throw FormatException('$name: no steps');
    for (var i = 1; i < steps.length; i++) {
      if (steps[i].$2 <= steps[i - 1].$2) {
        throw FormatException('$name: steps must go on in time');
      }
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
    );
  }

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
