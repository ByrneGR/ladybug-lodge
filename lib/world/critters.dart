import 'dart:ui';

import '../content/content.dart';
import 'ball.dart';
import 'ball_moves.dart';
import 'nursery.dart';
import 'plants.dart';
import 'shelf.dart';
import 'stats.dart';

/// What a critter is doing in one frame of its sheet. A sheet holds one
/// frame per pose, side by side, in this order.
enum CritterPose {
  /// Standing still: most of the time.
  rest,

  /// Breathing out, halfway: its shell sags a pixel under its head.
  breatheHalf,

  /// Settled a pixel lower, as if breathing out.
  breathe,

  /// Eyes half shut, on the way into a blink and out of it (and of a smile).
  blinkHalf,

  /// Eyes shut.
  blink,

  /// An antenna flicking out a pixel, on the way to [twitch] and back.
  twitchHalf,

  /// An antenna flicked out two pixels.
  twitch,

  /// Facing straight out, its face in the middle of its head: halfway
  /// through turning round, so the turn doesn't snap (the same either way).
  front,

  /// The walk cycle, eight frames: each foot is planted for four (sliding
  /// back a pixel a frame on the canvas as the critter moves a pixel on, so
  /// it stays put on the ground) and swings forward for four, lifted a row,
  /// then two, then one. One foot is always down.
  walk0,
  walk1,
  walk2,
  walk3,
  walk4,
  walk5,
  walk6,
  walk7,

  /// Taking off, still on its feet: its wings slide out from under its
  /// shell, then the shell parts at the seam a pixel at a time as they
  /// rise, up to [fly0]'s. Landing plays them the other way.
  liftoff0,
  liftoff1,
  liftoff2,
  liftoff3,

  /// Its wings up and out, crouched onto its feet: pushing off, just before
  /// it lifts into the air.
  pushOff,

  /// Its wings still out, squashed onto its feet: touching down, just
  /// before it folds them away.
  touchdown,

  /// The wing beat, six frames, legs tucked up and the shell held up: the
  /// wings, hinged at the shell's front, start up and sweep out and down a
  /// step a frame (the downstroke: up, high, out, level, down), then come
  /// back up a little folded (the upstroke) to start over.
  fly0,
  fly1,
  fly2,
  fly3,
  fly4,
  fly5,

  /// The wing beat again, its feet paddling: the front one tucked up and
  /// forward, the back one hanging back (a kick now and then in the air).
  flyKick0,
  flyKick1,
  flyKick2,
  flyKick3,
  flyKick4,
  flyKick5,

  /// The wing beat again, its feet stretched down and apart to the bottom
  /// row, reaching for the ground (just off it, and coming in to land).
  flyReach0,
  flyReach1,
  flyReach2,
  flyReach3,
  flyReach4,
  flyReach5,

  /// The wing beat again with its happy face: a happy flight (now and then,
  /// all the way).
  flyHappy0,
  flyHappy1,
  flyHappy2,
  flyHappy3,
  flyHappy4,
  flyHappy5,

  /// A hop-flutter's bump back down: wings out a little below level, its
  /// body squashed a pixel onto its feet.
  flutterLand,

  /// Landing a hop-flutter badly: pitched forward over its front foot, its
  /// back foot off the ground, eyes wide and its wings drooping askew.
  stumble,

  /// Catching itself after a [stumble]: leaning back, feet planted wide,
  /// its wings folded away and a sheepish wink.
  steady,

  /// Happy: eyes shut in upturned curves, a grin and rosier cheeks (tapped,
  /// or now and then at rest).
  happy,

  /// Happy, crouched a pixel onto its feet: before a joy hop, and landing.
  crouch,

  /// Happy, stretched a row taller with its legs hanging: the top of a joy
  /// hop.
  stretch,

  /// Happy, squashed lower than a crouch: landing from a joy hop.
  squash,

  /// Curious: looking up a pixel, antennae perked out and a little "o" of a
  /// mouth (beside a plant it went to see).
  curious,

  /// A wink: one eye shut in a happy curve, grinning (tapped again soon
  /// after a cheer, or now and then glancing at another critter).
  wink,

  /// Surprised: eyes a row taller, a round open mouth, antennae shot out
  /// (the first beat of noticing the jar change, before it's curious).
  surprised,

  /// Eating nectar: its mouth wide open for the drop, eyes up at it and
  /// antennae perked.
  gulp,

  /// Chewing: its mouth shut in a little "w", eyes shut happy, cheeks full.
  munch,

  /// Chewing, bobbed a pixel onto its feet.
  munchDown,

  /// Licking its lips after: its happy face with its tongue poking out.
  yum,

  /// Biting a plant: on tiptoe, its head leaning over its shell toward the
  /// plant, mouth wide.
  reach,

  /// Biting: its head pushed further in, mouth shut on the plant's edge.
  chomp,

  /// Pulling the bite away: back off its toes, its head still leaning a
  /// little, chewing.
  tug,

  /// Kicking a ball ([BallMove]): winding up, its kicking foot drawn back
  /// and its head rocked back.
  kickWindup,

  /// Kicking: its foot swung out in front, where it meets the ball.
  kick,

  /// After a kick: its foot carried on up, beaming.
  kickFollow,

  /// A tail smack, its back to the ball: its tail curled up over its back.
  tailWindup,

  /// The smack: its tail whipped down and back onto the moss.
  tailSwipe,

  /// After a smack: its tail lifting off the moss, grinning.
  tailFollow,

  /// Flying up to kick a ball: wings up, its front foot drawn back.
  airKickWindup,

  /// The kick in the air: its foot swung out in front, wings sweeping down.
  airKick,

  /// After it: its foot carried on up, beaming, wings out.
  airKickFollow,

  /// Hiding (hide and seek): crouched low behind something, antennae
  /// tucked down, looking up with a hushed little smile.
  hide,

  /// Peeking out from hiding: its head leaned out over its shell, eyes
  /// wide (a baby curls its tail up over its back instead).
  peek,

  /// Giggling in its hiding spot: eyes squeezed shut, grinning, bobbing
  /// between this and [giggle1].
  giggle0,
  giggle1,

  /// Counting with its hands over its eyes, bobbing between this and
  /// [coverEyes1].
  coverEyes0,
  coverEyes1,

  /// Lying in bed on its back (`TuckIn`): only its body, from its chin
  /// ([CritterStage.chinRow]) down the mattress, foreshortened, seen from
  /// above; its head is drawn from the face it's making.
  lying,

  /// Rolling up into a ball (a Roly Poly's way of getting about, and back
  /// out of it, backwards): its shell pulled up over its face, then drawn
  /// up into an oval over its feet.
  curl0,
  curl1,

  /// Rolled up in a ball, turning as it rolls: sixteen frames to a turn,
  /// its hood on top in the first.
  roll0,
  roll1,
  roll2,
  roll3,
  roll4,
  roll5,
  roll6,
  roll7,
  roll8,
  roll9,
  roll10,
  roll11,
  roll12,
  roll13,
  roll14,
  roll15,

  /// An egg rocked onto its left side, about the point it stands on.
  wobbleLeft,

  /// An egg rocked onto its right side.
  wobbleRight,

  /// An egg hatching: a zigzag crack across its upper half.
  crack,

  /// An egg hatching: its cap knocked up off it, crumbs of shell flying.
  burst;

  /// The walk cycle, in order.
  static const walk = [walk0, walk1, walk2, walk3, walk4, walk5, walk6, walk7];

  /// Taking off, in order (landing is the same, backwards).
  static const liftoff = [liftoff0, liftoff1, liftoff2, liftoff3];

  /// The wing beat, in order.
  static const fly = [fly0, fly1, fly2, fly3, fly4, fly5];

  /// Its wings up, at the top of the beat (its body dips a touch).
  static const wingsUp = fly0;

  /// Its wings straight out, gliding (turning round in the air).
  static const glide = fly2;

  /// Its wings pressing down, the end of the downstroke (its body heaves
  /// up).
  static const downstroke = [fly3, fly4];

  /// A quick buzz of the beat, every other frame (an adolescent's
  /// hop-flutter, too fast to show them all).
  static const buzz = [fly0, fly2, fly4];

  /// The wing beat with its feet kicking, and reaching for the ground, in
  /// the same order: each frame's wings are [fly]'s.
  static const flyKick = [
    flyKick0,
    flyKick1,
    flyKick2,
    flyKick3,
    flyKick4,
    flyKick5,
  ];
  static const flyReach = [
    flyReach0,
    flyReach1,
    flyReach2,
    flyReach3,
    flyReach4,
    flyReach5,
  ];

  /// The wing beat with its happy face, in the same order.
  static const flyHappy = [
    flyHappy0,
    flyHappy1,
    flyHappy2,
    flyHappy3,
    flyHappy4,
    flyHappy5,
  ];

  /// Every frame of the wing beat, whatever its feet are doing.
  static const inFlight = [...fly, ...flyKick, ...flyReach, ...flyHappy];

  /// The faces it makes, each on its standing frame with only its face (and
  /// the curious one's antennae) changed.
  static const expressions = [happy, curious];

  /// Faces only some sheets have (others show their [fallback]): a wink,
  /// surprise.
  static const moreFaces = [wink, surprised];

  /// Eating nectar, in order: open wide, chew (and bob), lick its lips.
  static const eating = [gulp, munch, munchDown, yum];

  /// Taking a bite of a plant, in order: reach, chomp, tug (then it chews,
  /// [munch], and licks its lips, [yum]).
  static const biting = [reach, chomp, tug];

  /// Landing from trying its soft wings: the bump down, a stumble and
  /// catching itself (an adolescent's; a flyer never needs them).
  static const tryingWings = [flutterLand, stumble, steady];

  /// Playing ball ([BallMove]): a kick, and a tail smack, each wound up,
  /// struck and followed through.
  static const kicking = [kickWindup, kick, kickFollow];
  static const tailSmack = [tailWindup, tailSwipe, tailFollow];
  static const airKicking = [airKickWindup, airKick, airKickFollow];

  /// Hide and seek's: hiding, peeking, giggling, covering its eyes.
  static const seeking = [hide, peek, giggle0, giggle1, coverEyes0, coverEyes1];

  /// Rolling up, in order (unrolling is the same, backwards), and the ball's
  /// turn.
  static const curling = [curl0, curl1];
  static const roll = [
    roll0,
    roll1,
    roll2,
    roll3,
    roll4,
    roll5,
    roll6,
    roll7,
    roll8,
    roll9,
    roll10,
    roll11,
    roll12,
    roll13,
    roll14,
    roll15,
  ];

  /// An egg's frames: rocking, then hatching.
  static const egg = [wobbleLeft, wobbleRight, crack, burst];

  /// Off the ground: its feet don't reach the bottom of the frame (reaching
  /// for the ground, they do).
  bool get airborne =>
      fly.contains(this) ||
      flyKick.contains(this) ||
      flyHappy.contains(this) ||
      airKicking.contains(this);

  /// The plain wing-beat frame with the same wings as this one: itself
  /// unless it's a kick, reach or happy frame.
  CritterPose get wings {
    for (final set in [flyKick, flyReach, flyHappy]) {
      final i = set.indexOf(this);
      if (i >= 0) return fly[i];
    }
    return this;
  }

  /// The frame a sheet without this in-between or variant shows instead
  /// (null for the frames every sheet with them needs): a half frame its
  /// whole one, [front] the standing frame, [crouch] and [stretch] the
  /// happy face, [squash] the crouch, pushing off and touching down the
  /// last takeoff frame, a hop-flutter's landing the breath out, a stumble surprise and catching itself a wink, the wink the happy one, surprise and the eating faces the
  /// nearest face it has (curious, or happy), a bite's frames the eating
  /// face each leans with (open wide, then chewing), and a kick, reach or happy
  /// flight frame the plain wing beat ([wings]).
  CritterPose? get fallback => switch (this) {
    breatheHalf => breathe,
    blinkHalf => blink,
    twitchHalf => twitch,
    front => rest,
    crouch => happy,
    stretch => happy,
    squash => crouch,
    pushOff => liftoff3,
    touchdown => liftoff3,
    flutterLand => breathe,
    stumble => surprised,
    steady => wink,
    wink => happy,
    surprised => curious,
    gulp => curious,
    munch => happy,
    munchDown => munch,
    yum => happy,
    reach => gulp,
    chomp => munch,
    tug => munchDown,
    kickWindup || tailWindup => crouch,
    kick => stretch,
    tailSwipe => wink,
    kickFollow || tailFollow => happy,
    airKickWindup => fly0,
    airKick => flyKick3,
    airKickFollow => flyHappy2,
    hide => crouch,
    peek => curious,
    giggle0 => happy,
    giggle1 => giggle0,
    coverEyes0 => blink,
    coverEyes1 => coverEyes0,
    _ when wings != this => wings,
    _ => null,
  };
}

/// Which way a critter faces. Sheets are drawn facing right; the pipeline
/// writes each one facing left too ([CritterLook.facing]).
enum Facing { right, left }

/// A critter's sprite sheet and the maps the light shader reads, as image
/// files under `assets/images/` (written by `art/pipeline/build_critters.py`):
/// one frame per [CritterPose], side by side, each on the critter's canvas.
class CritterLook {
  /// `critters/<name>`: the sprite and its maps, named as the pipeline
  /// writes them.
  const CritterLook.named(this.name);

  final String name;

  String get sprite => 'critters/$name.png';
  String get normal => 'critters/${name}_normal.png';

  /// Its contact shadows (the body's underside), in shares of
  /// `SceneLight.shadeSteps`.
  String get occlusion => 'critters/${name}_occlusion.png';

  /// How much of the critter's haze each pixel takes (the outline and its
  /// dark marks none).
  String get haze => 'critters/${name}_haze.png';

  /// The same critter facing [facing]: its sheets as drawn (facing right),
  /// or `<name>_left`, which the pipeline writes mirrored with its painted
  /// light kept on the sun's side (`face_left` in `build_critters.py`).
  CritterLook facing(Facing facing) =>
      facing == Facing.right ? this : CritterLook.named('${name}_left');
}

/// How a critter stage gets into the air.
enum CritterFlight {
  /// It doesn't: no wings yet (an egg, a larva).
  none,

  /// Its wings are too soft to fly on: now and then it tries, a hop and a
  /// buzz on its spot, and lands again (an adolescent).
  flutter,

  /// It flies from node to node.
  fly,
}

/// One stage of a critter's growing up (egg, baby, adolescent, grown): its
/// look, on a canvas of [size] art pixels with its feet at [foot], the
/// shadow it casts, and the poses its sheet holds ([poses], a subset of
/// [CritterPose] in that order: an egg has no walk, a baby no flight).
class CritterStage {
  const CritterStage({
    required this.name,
    required this.look,
    required this.size,
    required this.foot,
    this.mouth,
    this.front,
    this.head,
    this.chin,
    required this.shadow,
    this.poses = CritterPose.values,
    this.flight = CritterFlight.fly,
    this.growTime,
    this.needs = const {},
    this.sips = 1,
    this.fact,
    this.ownBallMoves,
  }) : assert(sips >= 1);

  /// The ways it plays the ball back (the manifest's `ball`, [BallMove]),
  /// with a [BallMove.header] if none of them heads it on the ground (a
  /// flying kick is a treat beside it, not instead); with none, the old
  /// hops ([BallMove.defaultsFor]).
  List<BallMove> get ballMoves {
    final own = ownBallMoves;
    if (own == null || own.isEmpty) return BallMove.defaultsFor(this);
    return [
      if (!own.any((m) => m.touches.contains(BallTouch.header) && !m.airborne))
        BallMove.header,
      ...own,
    ];
  }

  /// Its manifest's own `ball` moves, if any.
  final List<BallMove>? ownBallMoves;

  /// Its [ballMoves] that play [touch].
  List<BallMove> ballMovesFor(BallTouch touch) => [
    for (final m in ballMoves)
      if (m.touches.contains(touch)) m,
  ];

  /// A fun fact about the bug at this stage, for its field book page once
  /// it's crossed off (the manifest's `fact`).
  final String? fact;

  /// From a manifest's stage: its `name`, `sheet`, `size`, `foot`,
  /// `shadow`, `poses`, optionally `flight` ([CritterFlight]'s name: by
  /// default `fly` if it has the flight's poses, else `none`) and, on all
  /// but the last, `growHours` and optionally `sips` (1 if none; not on an
  /// egg or the last). Its `poses` must be in [CritterPose] order,
  /// start with `rest`, and hold a whole walk cycle and a whole flight if
  /// any of either; fluttering or flying needs the flight's.
  factory CritterStage.fromJson(Map<String, Object?> map) {
    final json = Json(map);
    final names = [for (final p in json.list('poses')) p! as String];
    final byName = {for (final p in CritterPose.values) p.name: p};
    final poses = [
      for (final n in names)
        byName[n] ?? (throw FormatException('no pose "$n"')),
    ];
    for (var i = 1; i < poses.length; i++) {
      if (poses[i].index <= poses[i - 1].index) {
        throw FormatException(
          'poses must be in CritterPose order, without repeats: $names',
        );
      }
    }
    if (poses.isEmpty || poses.first != CritterPose.rest) {
      throw FormatException('poses must start with rest: $names');
    }
    for (final (what, set) in [
      ('walk', CritterPose.walk),
      ('flight', [...CritterPose.liftoff, ...CritterPose.fly]),
      ('kick', CritterPose.flyKick),
      ('reach', CritterPose.flyReach),
      ('happy flight', CritterPose.flyHappy),
      ('roll', [...CritterPose.curling, ...CritterPose.roll]),
    ]) {
      final has = set.where(poses.contains).length;
      if (has != 0 && has != set.length) {
        throw FormatException('a $what needs all of $set: $names');
      }
    }
    final winged = poses.contains(CritterPose.fly0);
    final flightName = map['flight'] as String?;
    final flight = flightName == null
        ? (winged ? CritterFlight.fly : CritterFlight.none)
        : CritterFlight.values.asNameMap()[flightName] ??
              (throw FormatException('no flight "$flightName"'));
    if (flight != CritterFlight.none && !winged) {
      throw FormatException(
        'flight "${flight.name}" needs the flight\'s poses',
      );
    }
    if (!winged &&
        (poses.contains(CritterPose.flyKick0) ||
            poses.contains(CritterPose.flyReach0) ||
            poses.contains(CritterPose.flyHappy0))) {
      throw FormatException(
        'kicking, reaching or a happy flight needs the flight: $names',
      );
    }
    final hours = map['growHours'] as num?;
    final sips = map['sips'] ?? 1;
    if (sips is! int || sips < 1) {
      throw FormatException('sips must be a whole number from 1: $sips');
    }
    if (map['sips'] != null && (hours == null || map['name'] == 'egg')) {
      throw const FormatException('only a growing stage, not an egg, sips');
    }
    final ball = [
      for (final m in map['ball'] as List? ?? const [])
        BallMove.fromJson(m! as Map<String, Object?>),
    ];
    for (final m in ball) {
      if (m.airborne && flight != CritterFlight.fly) {
        throw FormatException(
          'ball move "${m.name}" leaves the ground: only a stage that flies',
        );
      }
      for (final (pose, _) in m.steps) {
        if (!poses.contains(pose)) {
          throw FormatException(
            'ball move "${m.name}" shows ${pose.name}, not on the sheet',
          );
        }
      }
    }
    return CritterStage(
      name: json.string('name'),
      look: CritterLook.named(json.string('sheet')),
      size: json.size('size'),
      foot: json.offset('foot'),
      mouth: map['mouth'] == null ? null : json.offset('mouth'),
      front: map['front'] == null ? null : json.number('front'),
      head: map['head'] == null ? null : json.offset('head'),
      chin: map['chin'] == null ? null : json.number('chin'),
      shadow: FootShadow.fromJson(json.object('shadow').map),
      poses: poses,
      flight: flight,
      growTime: hours == null
          ? null
          : Duration(seconds: (hours * Duration.secondsPerHour).round()),
      needs: Stats.needsFromJson(map['needs']),
      sips: sips,
      fact: map['fact'] as String?,
      ownBallMoves: ball,
    );
  }

  /// The stats it needs, in whole blocks, to grow into the next stage, as
  /// well as its [growTime] fed (the manifest's `needs`).
  final Map<Stat, int> needs;

  /// What the stage is called (`egg`, `baby`, `adolescent`, `grown`).
  final String name;

  /// Whether it's an egg: it doesn't eat or move, and rather than growing
  /// it hatches, tapped, once it's had its [growTime] (`EggRock`).
  bool get isEgg => name == 'egg';

  final CritterLook look;

  /// One frame's canvas, in art pixels (the sheet is one per pose), with
  /// room around the critter for anything that reaches out of it (the
  /// ladybug's wings, above and behind).
  final Size size;

  /// Where it meets the ground on the canvas, in art pixels from its
  /// top-left: on a path node, this lands on the node's `at`.
  final Offset foot;

  /// The shadow it casts around its feet.
  final FootShadow shadow;

  /// Where its mouth is open wide on its [CritterPose.gulp] frame, in art
  /// pixels from its canvas's top-left (facing right): where a drop of
  /// nectar goes in. The manifest's `mouth`; by default half its height
  /// above its feet.
  final Offset? mouth;

  /// How far ahead of its feet its face reaches, in art pixels (facing
  /// right, on its rest frame): where a ball it heads meets it. The
  /// manifest's `front`; by default half the canvas ahead of its feet.
  final double? front;

  /// The top of its head, in art pixels from its canvas's top-left (facing
  /// right, on its rest frame, its antennae left out): where a ball it
  /// heads meets it. The manifest's `head`; by default over its feet, four
  /// fifths of the canvas up.
  final Offset? head;

  /// The row under its chin, on its canvas: where its head is cut off
  /// lying in bed ([CritterPose.lying]). The manifest's `chin`; by default
  /// four rows under its [mouth].
  final double? chin;

  /// [chin], or its default.
  double get chinRow => chin ?? mouthFacing(Facing.right).dy + 4;

  /// [head] (or its default) from its feet, facing [facing]: how far
  /// ahead and how far up.
  Offset headFrom(Facing facing) {
    final h = head ?? Offset(foot.dx, foot.dy - size.height * 0.8);
    final ahead = h.dx - foot.dx;
    return Offset(facing == Facing.right ? ahead : -ahead, foot.dy - h.dy);
  }

  /// [front], or its default.
  double get frontReach => front ?? (size.width - foot.dx) / 2;

  /// [mouth] (or its default) on a frame facing [facing].
  Offset mouthFacing(Facing facing) {
    final m = mouth ?? Offset(foot.dx, foot.dy - size.height / 2);
    return facing == Facing.right ? m : Offset(size.width - m.dx, m.dy);
  }

  /// The frames its sheet holds, in order, side by side.
  final List<CritterPose> poses;

  /// How it gets into the air, if at all.
  final CritterFlight flight;

  /// How long it takes to grow into the next stage (fed); null for the
  /// last. An egg's is how long it takes to be ready to hatch, from when
  /// it arrived.
  final Duration? growTime;

  /// How many sips of nectar it takes to grow into the next stage (the
  /// manifest's `sips`): each keeps it fed for [sipTime], then it's hungry
  /// again, so a baby is hand-fed a few times a stage, the way a plant's
  /// stage takes a few waterings.
  final int sips;

  /// How long one sip keeps it fed: its share of [growTime]. Null for an
  /// egg or the last stage, which don't sip.
  Duration? get sipTime => isEgg || growTime == null ? null : growTime! ~/ sips;

  /// Whether it's fed nectar by hand (a stage that grows, out of its egg).
  /// Grown bugs find their own food, and with nectar shelved
  /// ([Shelf.nectar]) so does every stage: its [sips] are bites.
  bool get sipsNectar => sipTime != null && !Shelf.nectar;

  /// How long a bite of a plant keeps it fed ([Nursling.ate]): a growing
  /// stage's [sipTime] (its meals are [sips]), the grown one's
  /// [Nursling.biteFill].
  Duration get mealTime => sipTime ?? Nursling.biteFill;

  /// Whether it gets about on foot (it has a walk cycle).
  bool get walks => poses.contains(CritterPose.walk0);

  /// Whether it can curl into a ball and roll where it's going (its sheet
  /// has the frames, [CritterPose.roll]).
  bool get rolls => walks && poses.contains(CritterPose.roll0);

  /// Whether it flies from node to node.
  bool get flies => flight == CritterFlight.fly;

  /// Whether it only hop-flutters on its spot.
  bool get flutters => flight == CritterFlight.flutter;

  /// Whether its sheet has a frame for [pose].
  bool has(CritterPose pose) => poses.contains(pose);

  /// Where [pose]'s frame starts on the sheet, in the sheet's pixels.
  double frameLeft(CritterPose pose) => _column(pose) * size.width;

  /// The cell of its sprite batch showing [pose] facing [facing]: every
  /// pose facing right, then every one facing left. A frame its sheet
  /// doesn't have shows its [CritterPose.fallback] (a kick or reach frame
  /// the plain wing beat, an in-between the frame it eases into).
  int cellOf(Facing facing, CritterPose pose) =>
      facing.index * poses.length + _column(shown(pose));

  /// The frame its sheet shows for [pose]: [pose], or the first of its
  /// fallbacks it has.
  CritterPose shown(CritterPose pose) {
    var p = pose;
    while (!has(p)) {
      final next = p.fallback;
      if (next == null) return pose;
      p = next;
    }
    return p;
  }

  int _column(CritterPose pose) {
    final i = poses.indexOf(pose);
    if (i < 0) throw ArgumentError.value(pose, 'pose', 'not on $name\'s sheet');
    return i;
  }

  /// Where its feet are on a frame facing [facing]: mirrored for left.
  Offset footFacing(Facing facing) =>
      facing == Facing.right ? foot : Offset(size.width - foot.dx, foot.dy);
}

/// A kind of critter: the stages it grows through, first to last
/// ([stages]; [grown] is the last).
class CritterType {
  const CritterType({
    required this.id,
    String? name,
    required this.stages,
    this.eats = const [],
    this.price,
    this.names = const [],
    this.shy = false,
  }) : name = name ?? id;

  /// Whether it's shy (the manifest's `shy`): tapped, it ducks into its
  /// shell and peeks out before it smiles, and it hides from a bug passing
  /// close (`Wander.shy`).
  final bool shy;

  /// Names offered for one as it hatches (the manifest's `names`;
  /// `critter_names.dart`), each leaning on what the bug is like.
  final List<String> names;

  /// What one costs in the shop, in dewdrops (the manifest's `price`):
  /// it arrives as its first stage (an egg, if it [hatches]). Null if it
  /// isn't sold.
  final int? price;

  /// From its manifest (`assets/content/critters/<id>.json`): its `id` and
  /// its `stages`, first to last.
  factory CritterType.fromJson(Map<String, Object?> map) {
    final json = Json(map);
    final stages = [
      for (final s in json.list('stages'))
        CritterStage.fromJson(s! as Map<String, Object?>),
    ];
    if (stages.isEmpty) throw const FormatException('no stages');
    for (final (i, s) in stages.indexed) {
      final last = i == stages.length - 1;
      if (last != (s.growTime == null)) {
        throw FormatException(
          'every stage but the last needs growHours (${s.name})',
        );
      }
    }
    final names = {for (final s in stages) s.name};
    if (names.length != stages.length) {
      throw const FormatException('two stages share a name');
    }
    if (stages.skip(1).any((s) => s.isEgg) ||
        (stages.first.isEgg && stages.length == 1)) {
      throw const FormatException('an egg is only ever the first stage');
    }
    return CritterType(
      id: json.string('id'),
      name: map['name'] as String?,
      stages: stages,
      eats: [for (final e in map['eats'] as List? ?? const []) e! as String],
      names: [for (final n in map['names'] as List? ?? const []) n! as String],
      shy: map['shy'] as bool? ?? false,
      price: switch (map['price']) {
        final int p when p >= 0 => p,
        null => null,
        final p => throw FormatException('price must be whole dew: $p'),
      },
    );
  }

  final String id;

  /// What the player calls it (the manifest's `name`; its id if none).
  final String name;

  /// Its stages, first to last.
  final List<CritterStage> stages;

  /// The kinds of plant it likes to eat, by id (`PlantType.id`; the
  /// manifest's `eats`): the plant a player buys to raise it.
  final List<String> eats;

  /// Its last stage: all grown up.
  CritterStage get grown => stages.last;

  /// Whether it starts as an egg ([CritterStage.isEgg]).
  bool get hatches => stages.first.isEgg;

  /// The stage it hatches into (an index): its first after the egg.
  int get firstAfterEgg => hatches ? 1 : 0;

  /// The stage called [name], or null.
  CritterStage? stageNamed(String name) {
    for (final s in stages) {
      if (s.name == name) return s;
    }
    return null;
  }

  /// Which stage (an index into [stages]) a critter that has grown for
  /// [age] (since it hatched, if it [hatches]) is at: each stage takes its
  /// [CritterStage.growTime], and it stays at the last. It only ever
  /// grows. An egg isn't grown out of (it hatches), so this is never the
  /// egg.
  int stageAt(Duration age) {
    var left = age;
    for (var i = firstAfterEgg; i < stages.length - 1; i++) {
      final t = stages[i].growTime!;
      if (left < t) return i;
      left -= t;
    }
    return stages.length - 1;
  }

  /// How long a critter has grown (since it hatched, if it [hatches]) when
  /// it starts the stage at [index]: the [CritterStage.growTime]s of the
  /// stages before it. The reverse of [stageAt].
  Duration startOf(int index) {
    var start = Duration.zero;
    for (var i = firstAfterEgg; i < index && i < stages.length - 1; i++) {
      start += stages[i].growTime!;
    }
    return start;
  }

  /// How long it takes from its first stage to its last (an egg's wait
  /// included).
  Duration get growTime => stages.fold(
    Duration.zero,
    (sum, s) => sum + (s.growTime ?? Duration.zero),
  );
}

/// A critter in the jar: which kind (a [CritterType]'s id), at which of
/// its stages (by name; null is grown), standing on which path node.
class Critter {
  const Critter(this.type, {required this.node, this.stage});
  final String type;

  /// The path node's id (`TerrariumMap.nodes`).
  final String node;

  /// Its stage's name ([CritterStage.name]); null for its last.
  final String? stage;

  /// Its stage of [kind]: the one named [stage], or the last.
  CritterStage stageOf(CritterType kind) {
    final name = stage;
    if (name == null) return kind.grown;
    return kind.stageNamed(name) ??
        (throw ArgumentError.value(
          name,
          'stage',
          'no such stage of ${kind.id}',
        ));
  }
}
