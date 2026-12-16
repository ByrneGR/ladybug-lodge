import 'dart:math' as math;
import 'dart:ui';

/// One of an ant's keys in a [BuildStory]: from [t] seconds in, it shows
/// [frames] (one, or cycled at [fps]) at ([x], [y]) from the thing's foot,
/// facing left or not, walking across to [to] by [by] if it's going
/// somewhere, hopping [lift] if it does.
class StoryKey {
  const StoryKey({
    required this.t,
    required this.frames,
    required this.x,
    this.y = 0,
    this.left = false,
    this.fps = 6,
    this.to,
    this.by,
    this.lift = 0,
  });

  factory StoryKey.fromJson(Map<String, Object?> map) => StoryKey(
    t: _num(map['t']),
    frames: [for (final f in map['f']! as List) f! as String],
    x: _num(map['x']),
    y: _num(map['y']),
    left: map['left'] == true,
    fps: _num(map['fps'], 6),
    to: map['to'] == null ? null : _num(map['to']),
    by: map['by'] == null ? null : _num(map['by']),
    lift: _num(map['lift']),
  );

  final double t;
  final List<String> frames;
  final double x;
  final double y;
  final bool left;
  final double fps;
  final double? to;
  final double? by;
  final double lift;
}

/// What a story's prop does at its time.
enum StoryPropKind {
  /// The tape measure pulled out to Chip's hand: from an ant's hand
  /// ([StoryProp.from]) or hooked on a pebble ([StoryProp.pebble]).
  tape,

  /// The tape zipping back into Chip's case, over [StoryProp.seconds].
  zip,

  /// A pebble set down, the tape's hook on it.
  pebble,

  /// An X pencilled on the moss.
  x,

  /// A stake popping up.
  stake,

  /// The pebble, marks and stakes taken away.
  clear,

  /// The leaf held between them as they pull it over the hoop, and let go.
  leaf,
  noLeaf,

  /// The mallet landing: a spark where it hits.
  tap,

  /// The thing shows [StoryProp.frame] from now on.
  build,
}

/// A prop's cue in a [BuildStory].
class StoryProp {
  const StoryProp({
    required this.t,
    required this.kind,
    this.x = 0,
    this.from,
    this.pebble,
    this.length = 0,
    this.seconds = 0,
    this.frame,
    this.wobble = false,
  });

  factory StoryProp.fromJson(Map<String, Object?> map) {
    final kind = StoryPropKind.values.asNameMap()[map['kind']];
    if (kind == null) throw FormatException('no story prop "${map['kind']}"');
    return StoryProp(
      t: _num(map['t']),
      kind: kind,
      x: _num(map['x']),
      from: map['from'] as String?,
      pebble: map['pebble'] == null ? null : _num(map['pebble']),
      length: _num(map['length']),
      seconds: _num(map['dur']),
      frame: map['frame'] as String?,
      wobble: map['wobble'] == true,
    );
  }

  final double t;
  final StoryPropKind kind;

  /// Across from the thing's foot (a pebble, mark, stake or tap).
  final double x;

  /// A tape's far end: the ant holding it, or the pebble's x.
  final String? from;
  final double? pebble;

  /// How long a tape gets: shorter than that, it droops.
  final double length;

  /// How long a zip takes.
  final double seconds;

  /// The thing's frame, from a `build` cue.
  final String? frame;

  /// Whether the thing wobbles as it changes (springing into place).
  final bool wobble;
}

/// A named stretch of a [BuildStory], for the plan and the storyboard.
typedef StoryBeat = ({double t, String name, String text});

/// Where an ant is in a [BuildStory] and what it shows: its feet across
/// and down from the thing's foot, its frame, its facing, how high it hops.
typedef StoryPose = ({Offset at, String frame, bool left, double lift});

/// The tape now: its ends (from the thing's foot, the near one Chip's
/// hand) and how much it droops; null if none's out.
typedef StoryTape = ({Offset from, Offset to, double slack});

/// Everything round the thing [BuildStory.sceneAt] a moment: the props.
class StoryScene {
  const StoryScene({
    this.tape,
    this.pebble,
    this.marks = const [],
    this.stakes = const [],
    this.leaf,
    this.taps = const [],
    this.frame = 'build0',
    this.wobble = 0,
  });

  final StoryTape? tape;

  /// The pebble's x, if it's down.
  final double? pebble;

  /// The X marks' x.
  final List<double> marks;

  /// The stakes: their x and how far up they've popped (0 to 1).
  final List<({double x, double up})> stakes;

  /// The leaf held between their hands, if it is.
  final ({Offset from, Offset to})? leaf;

  /// Where the mallet's just landed (x), its spark fading (1 to 0).
  final List<({double x, double fade})> taps;

  /// The thing's frame.
  final String frame;

  /// How far it's wobbling aside, art pixels.
  final int wobble;
}

/// What the carpenter ants do while they build a thing, beat by beat: the
/// thing's manifest's `story`, written by `art/pipeline/build_story.py`
/// (the storyboard plays the same). It starts as they get to the spot and
/// ends as the thing's built; [loop] is a stretch of it (one swing of the
/// mallet) played over and over to fill a longer build ([lengthWith]).
/// Each ant (by its visitor id) has its [keys]; [props] are the tape, the
/// marks, the leaf and the thing's own frames; [hands] is where each ant's
/// near hand is from its feet in each frame, facing right, so the tape
/// and leaf run between them. All in art pixels and seconds, across
/// ([StoryPose.at]'s dx) from the thing's foot, through [squeeze] so it
/// fits the moss beside a plot near a wall.
class BuildStory {
  BuildStory({
    required this.seconds,
    required this.loop,
    required this.beats,
    required this.keys,
    required this.props,
    required this.hands,
  });

  factory BuildStory.fromJson(Map<String, Object?> map) {
    final loop = map['loop']! as List;
    final keys = map['keys']! as Map<String, Object?>;
    final hands = map['hands']! as Map<String, Object?>;
    return BuildStory(
      seconds: _num(map['seconds']),
      loop: (from: _num(loop[0]), to: _num(loop[1])),
      beats: [
        for (final b in map['beats']! as List)
          (
            t: _num((b as Map)['t']),
            name: b['name'] as String,
            text: b['text'] as String,
          ),
      ],
      keys: {
        for (final MapEntry(:key, :value) in keys.entries)
          key: [
            for (final k in value! as List)
              StoryKey.fromJson(k as Map<String, Object?>),
          ]..sort((a, b) => a.t.compareTo(b.t)),
      },
      props: [
        for (final p in map['props']! as List)
          StoryProp.fromJson(p as Map<String, Object?>),
      ]..sort((a, b) => a.t.compareTo(b.t)),
      hands: {
        for (final MapEntry(:key, :value) in hands.entries)
          key: {
            for (final MapEntry(key: frame, value: at)
                in (value! as Map<String, Object?>).entries)
              frame: _offset(at! as List),
          },
      },
    );
  }

  /// How long it is, played once through.
  final double seconds;

  /// The stretch played over and over to fill a longer build.
  final ({double from, double to}) loop;
  final List<StoryBeat> beats;
  final Map<String, List<StoryKey>> keys;
  final List<StoryProp> props;
  final Map<String, Map<String, Offset>> hands;

  double get loopTime => loop.to - loop.from;

  /// Every frame each ant shows in it.
  Map<String, Set<String>> get frames => {
    for (final MapEntry(:key, :value) in keys.entries)
      key: {for (final k in value) ...k.frames},
  };

  /// How long it is with [loops] more times through its loop.
  double lengthWith(int loops) => seconds + loops * loopTime;

  /// How many more times through its loop fill [time] seconds (none if
  /// it's longer than that).
  int loopsFor(double time) =>
      loopTime <= 0 ? 0 : math.max(0, ((time - seconds) / loopTime).floor());

  /// Where [t] seconds into it, played with [loops] more times through
  /// its loop, falls in it played once.
  double timeIn(double t, int loops) {
    if (t < loop.to || loops <= 0) return t;
    final extra = loops * loopTime;
    if (t < loop.to + extra) return loop.from + (t - loop.from) % loopTime;
    return t - extra;
  }

  /// Where ant [who] is and what it shows [t] seconds into it played once
  /// (before it starts, as it starts). With [still] (Reduce Motion) it
  /// doesn't hop and holds the first of frames it'd cycle.
  StoryPose? poseOf(
    String who,
    double t, {
    bool still = false,
    StorySqueeze squeeze = StorySqueeze.none,
  }) {
    final list = keys[who];
    if (list == null || list.isEmpty) return null;
    var k = list.first;
    for (final q in list) {
      if (q.t > t) break;
      k = q;
    }
    final since = math.max(0.0, t - k.t);
    var x = k.x;
    if (k.to case final to?) {
      final by = k.by ?? k.t;
      final s = by > k.t ? (since / (by - k.t)).clamp(0.0, 1.0) : 1.0;
      x += (to - k.x) * s;
    }
    final frame = still || k.frames.length == 1
        ? k.frames.first
        : k.frames[(since * k.fps).floor() % k.frames.length];
    var lift = 0.0;
    if (!still && k.lift > 0 && since < hopTime) {
      lift = (k.lift * math.sin(math.pi * since / hopTime)).roundToDouble();
    }
    return (
      at: Offset(squeeze.of(x), k.y),
      frame: frame,
      left: k.left != squeeze.flip,
      lift: lift,
    );
  }

  /// How long a key's hop takes.
  static const hopTime = 0.4;

  /// Where ant [who]'s near hand is in [pose], from the thing's foot: its
  /// sheet's [width] and [foot] mirror it facing left; its case or end
  /// sits a pixel past the hand.
  Offset handOf(String who, StoryPose pose, double width, Offset foot) {
    final h = hands[who]?[pose.frame] ?? hands[who]?['rest'] ?? Offset.zero;
    var dx = h.dx;
    if (pose.left) dx = (width - 1 - (foot.dx + h.dx)) - foot.dx;
    return Offset(
      pose.at.dx + dx + (pose.left ? -1 : 1),
      pose.at.dy + h.dy - pose.lift,
    );
  }

  /// The props [t] seconds into it played once: [hand] says where an
  /// ant's hand is then (from [handOf]). With [still] nothing zips, pops
  /// or sparks.
  StoryScene sceneAt(
    double t,
    Offset? Function(String who) hand, {
    String holder = 'ant_chip',
    bool still = false,
    StorySqueeze squeeze = StorySqueeze.none,
  }) {
    StoryProp? tape, zip;
    double? pebble;
    var marks = <double>[];
    var stakes = <({double x, double up})>[];
    var leaf = false;
    var frame = 'build0';
    var wobbleAt = double.negativeInfinity;
    final taps = <({double x, double fade})>[];
    for (final p in props) {
      if (p.t > t) break;
      switch (p.kind) {
        case StoryPropKind.tape:
          tape = p;
          zip = null;
        case StoryPropKind.zip:
          zip = p;
        case StoryPropKind.pebble:
          pebble = squeeze.of(p.x);
        case StoryPropKind.x:
          marks.add(squeeze.of(p.x));
        case StoryPropKind.stake:
          final up = still ? 1.0 : ((t - p.t) / stakeTime).clamp(0.0, 1.0);
          stakes.add((x: squeeze.of(p.x), up: up));
        case StoryPropKind.clear:
          pebble = null;
          marks = [];
          stakes = [];
        case StoryPropKind.leaf:
          leaf = true;
        case StoryPropKind.noLeaf:
          leaf = false;
        case StoryPropKind.tap:
          if (!still && t - p.t < tapTime) {
            taps.add((x: squeeze.of(p.x), fade: 1 - (t - p.t) / tapTime));
          }
        case StoryPropKind.build:
          frame = p.frame ?? frame;
          if (p.wobble) wobbleAt = p.t;
      }
    }
    StoryTape? line;
    final near = hand(holder);
    if (tape != null && near != null) {
      final far = tape.pebble != null
          ? Offset(squeeze.of(tape.pebble!), 0)
          : tape.from == null
          ? null
          : hand(tape.from!);
      if (far != null) {
        var from = far;
        var shown = true;
        if (zip != null) {
          // Zipping back: its far end rushes in to the case, quicker and
          // quicker, the tape taut.
          final s = still || zip.seconds <= 0
              ? 1.0
              : ((t - zip.t) / zip.seconds).clamp(0.0, 1.0);
          from = Offset.lerp(far, near, s * s)!;
          shown = s < 1;
        }
        if (shown) {
          final slack = zip != null
              ? 0.0
              : math.max(0.0, tape.length - (near - from).distance);
          line = (from: from, to: near, slack: slack);
        }
      }
    }
    final wob = t - wobbleAt;
    return StoryScene(
      tape: line,
      pebble: pebble,
      marks: marks,
      stakes: stakes,
      leaf: leaf && hand('ant_randy') != null && near != null
          ? (from: hand('ant_randy')!, to: near)
          : null,
      taps: taps,
      frame: frame,
      wobble: still || wob >= wobbleTime
          ? 0
          : (math.sin(wob * 40) * (1 - wob / wobbleTime) * 1.5).round(),
    );
  }

  /// How long a stake takes to pop up, a tap's spark lasts, and the thing
  /// wobbles springing into place.
  static const stakeTime = 0.15;
  static const tapTime = 0.12;
  static const wobbleTime = 0.5;

  /// How long, played through [squeeze], two of the ants stand closer
  /// than [StorySqueeze.apart] across, so one covers the other, seconds
  /// (sampled every [sampleEvery]).
  double crowdedFor(StorySqueeze squeeze) {
    final who = keys.keys.toList();
    var crowded = 0.0;
    for (var t = 0.0; t < seconds; t += sampleEvery) {
      final xs = [for (final w in who) poseOf(w, t, squeeze: squeeze)!.at.dx];
      var close = false;
      for (var i = 0; i < xs.length && !close; i++) {
        for (var j = i + 1; j < xs.length; j++) {
          if ((xs[i] - xs[j]).abs() < StorySqueeze.apart) close = true;
        }
      }
      if (close) crowded += sampleEvery;
    }
    return crowded;
  }

  static const sampleEvery = 0.1;

  /// How far across it goes each way from the thing's foot (every key's x
  /// and where it walks to, and the props').
  ({double left, double right}) get reach {
    var lo = 0.0, hi = 0.0;
    void see(double x) {
      lo = math.min(lo, x);
      hi = math.max(hi, x);
    }

    for (final list in keys.values) {
      for (final k in list) {
        see(k.x);
        if (k.to case final to?) see(to);
      }
    }
    for (final p in props) {
      see(p.x);
      if (p.pebble case final x?) see(x);
    }
    return (left: -lo, right: hi);
  }
}

/// Fitting a [BuildStory] beside a plot near a wall: played mirrored if
/// that gives it more room ([flip]: everything across the other way, each
/// ant facing the other way), and within [keep] of the thing's foot
/// nothing moves (where they work on it), but past it what's across is
/// drawn in by [left] or [right] (1: as written), so it stays on the moss.
class StorySqueeze {
  const StorySqueeze({this.left = 1, this.right = 1, this.flip = false});

  static const none = StorySqueeze();

  /// Across from the thing's foot, art pixels, never drawn in.
  static const keep = 46.0;

  /// How far apart across two ants stand without one covering the other
  /// much, art pixels.
  static const apart = 18.0;

  /// How far a story's outside bits may come to the moss's edge: about
  /// half an ant.
  static const margin = 12.0;

  /// The squeeze for [story] at [site] on moss from [mossLeft] to
  /// [mossRight] on its row.
  factory StorySqueeze.fit(
    BuildStory story,
    Offset site,
    double mossLeft,
    double mossRight,
  ) {
    final reach = story.reach;
    double share(double room, double goes) => goes <= keep
        ? 1
        : ((room - margin - keep) / (goes - keep)).clamp(0.0, 1.0);
    final asIs = StorySqueeze(
      left: share(site.dx - mossLeft, reach.left),
      right: share(mossRight - site.dx, reach.right),
    );
    final flipped = StorySqueeze(
      left: share(site.dx - mossLeft, reach.right),
      right: share(mossRight - site.dx, reach.left),
      flip: true,
    );
    // Whichever has them covering each other less.
    double cost(StorySqueeze s) =>
        s.left == 1 && s.right == 1 ? 0 : story.crowdedFor(s);
    return cost(flipped) < cost(asIs) ? flipped : asIs;
  }

  final double left;
  final double right;

  /// Whether it's played mirrored.
  final bool flip;

  /// Where [x] across, as written, is played.
  double of(double x) {
    if (flip) x = -x;
    final a = x.abs();
    if (a <= keep) return x;
    final k = x < 0 ? left : right;
    return x.sign * (keep + (a - keep) * k);
  }
}

Offset _offset(List at) => Offset(_num(at[0]), _num(at[1]));

double _num(Object? v, [double or = 0]) => switch (v) {
  final num n => n.toDouble(),
  _ => or,
};
