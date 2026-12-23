import 'dart:math' as math;
import 'dart:ui';

/// One of an ant's keys in a [BuildStory]: from [t] seconds in, it's at
/// ([x], [y]) from the thing's foot, facing left or not, showing [frames]:
/// each for its own time in [holds], keeping the last (acting), or cycled
/// at [fps], or, walking to ([to], [toY]) by [by], one every [stride] it
/// covers, easing off and in, so its feet keep to the ground. It hops
/// [lift] if it does.
class StoryKey {
  const StoryKey({
    required this.t,
    required this.frames,
    required this.x,
    this.y = 0,
    this.left = false,
    this.fps = 6,
    this.holds = const [],
    this.stride = 0,
    this.to,
    this.toY,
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
    holds: [for (final d in (map['d'] as List?) ?? const []) _num(d)],
    stride: _num(map['stride']),
    to: map['to'] == null ? null : _num(map['to']),
    toY: map['toY'] == null ? null : _num(map['toY']),
    by: map['by'] == null ? null : _num(map['by']),
    lift: _num(map['lift']),
  );

  final double t;
  final List<String> frames;
  final double x;
  final double y;
  final bool left;
  final double fps;
  final List<double> holds;
  final double stride;
  final double? to;
  final double? toY;
  final double? by;
  final double lift;

  /// Where it is [since] seconds into it, and how far it's walked.
  ({double x, double y, double walked}) placeAt(double since) {
    final to = this.to;
    if (to == null) return (x: x, y: y, walked: 0);
    final by = this.by ?? t;
    final s = by > t ? eased(since / (by - t)) : 1.0;
    final way = Offset(to - x, (toY ?? y) - y);
    return (x: x + way.dx * s, y: y + way.dy * s, walked: way.distance * s);
  }

  /// The frame it shows [since] seconds into it, [walked] so far.
  String frameAt(double since, double walked) {
    if (frames.length == 1) return frames.first;
    if (stride > 0) return frames[(walked / stride).floor() % frames.length];
    if (holds.isEmpty) return frames[(since * fps).floor() % frames.length];
    var left = since;
    for (final (i, d) in holds.indexed) {
      if (left < d) return frames[i];
      left -= d;
    }
    return frames.last;
  }

  /// How it holds still (Reduce Motion): acting, how it ends up; walking,
  /// its first step.
  String get heldFrame => holds.isEmpty ? frames.first : frames.last;

  /// How much of a walk it takes to get going, and to stop.
  static const ease = 0.2;

  /// How far along a walk [s] of its time in is (`eased` in
  /// `art/pipeline/build_story.py`).
  static double eased(double s) {
    if (s <= 0) return 0;
    if (s >= 1) return 1;
    const top = 1 / (1 - ease);
    if (s < ease) return top * s * s / (2 * ease);
    if (s > 1 - ease) return 1 - top * (1 - s) * (1 - s) / (2 * ease);
    return top * (s - ease / 2);
  }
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

  /// The mallet landing: a spark where it hits, a burst if it's [StoryProp.big].
  tap,

  /// A puff of dust kicked up off the ground.
  puff,

  /// The thing shows [StoryProp.frame] from now on.
  build,

  /// One of the makings ([StoryProp.id]) is somewhere else from now on: on
  /// the ground, in their hands ([StoryProp.by]), or, with no
  /// [StoryProp.frame], part of the thing.
  piece,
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
    this.flipped,
    this.wobble = false,
    this.big = false,
    this.at,
    this.id = '',
    this.by = const [],
    this.y = 0,
    this.up = 0,
    this.row,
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
      flipped: map['flipped'] as String?,
      wobble: map['wobble'] == true,
      big: map['big'] == true,
      at: map['at'] == null ? null : _num(map['at']),
      id: map['id'] as String? ?? '',
      by: [for (final w in (map['by'] as List?) ?? const []) w as String],
      y: _num(map['y']),
      up: _num(map['up']),
      row: map['row'] == null ? null : _num(map['row']),
    );
  }

  final double t;
  final StoryPropKind kind;

  /// Across from the thing's foot (a pebble, mark, stake or tap; a piece
  /// on the ground), or, a piece in hand, how far ahead of the hand.
  final double x;

  /// A tape's far end: the ant holding it, or the pebble's x.
  final String? from;
  final double? pebble;

  /// How long a tape gets: shorter than that, it droops.
  final double length;

  /// How long a zip takes.
  final double seconds;

  /// The thing's frame, from a `build` cue, and the one it shows instead
  /// played mirrored, if it's not the same both ways; or a piece's.
  final String? frame;
  final String? flipped;

  /// The one mark and stake a `clear` takes away (its x); null, all.
  final double? at;

  /// Which of the makings a `piece` is, and who has it in hand (between
  /// them, if both do); none, it's on the ground at ([x], [y]).
  final String id;
  final List<String> by;
  final double y;

  /// How far its foot is above the ground, or above the hand.
  final double up;

  /// The row it sorts by on the ground, if not [y].
  final double? row;

  /// Whether the thing wobbles as it changes (springing into place).
  final bool wobble;

  /// Whether a tap is a whack.
  final bool big;
}

/// A named stretch of a [BuildStory], for the plan and the storyboard.
typedef StoryBeat = ({double t, String name, String text});

/// A stretch of a [BuildStory] a build plays only if it has time to: a gag
/// that begins and ends with the ants as they stand there, so the story
/// reads on without it.
typedef StoryGag = ({double from, double to, String name});

/// Where an ant is in a [BuildStory] and what it shows: its feet across
/// and down from the thing's foot, its frame, its facing, how high it hops.
typedef StoryPose = ({Offset at, String frame, bool left, double lift});

/// The tape now: its ends (from the thing's foot, the near one Chip's
/// hand) and how much it droops; null if none's out.
typedef StoryTape = ({Offset from, Offset to, double slack});

/// One of the makings now: which, its frame on the thing's sheet, where its
/// foot is drawn and the row it sorts by, both from the thing's foot.
typedef StoryPiece = ({String id, String frame, Offset at, double row});

/// Everything round the thing [BuildStory.sceneAt] a moment: the props.
class StoryScene {
  const StoryScene({
    this.tape,
    this.pebble,
    this.marks = const [],
    this.stakes = const [],
    this.leaf,
    this.taps = const [],
    this.puffs = const [],
    this.pieces = const [],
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

  /// Where the mallet's just landed (x), its spark fading (1 to 0), and
  /// whether it was a whack.
  final List<({double x, double fade, bool big})> taps;

  /// Dust kicked up (x), blowing away (1 to 0).
  final List<({double x, double fade})> puffs;

  /// The makings not in it yet, on the ground or in their hands.
  final List<StoryPiece> pieces;

  /// The thing's frame.
  final String frame;

  /// How far it's wobbling aside, art pixels.
  final int wobble;
}

/// What the carpenter ants do while they build a thing, beat by beat: the
/// thing's manifest's `story`, written by `art/pipeline/build_story.py`
/// (the storyboard plays the same). It starts as they get to the spot and
/// ends as the thing's built. [seconds] is all of it, its [gags] too; a
/// build plays it with as many of those as it has time for ([cutFor]).
/// Each ant (by its visitor id) has its [keys]; [props] are the tape, the
/// marks, the leaf and the thing's own frames; [hands] is where each ant's
/// near hand is from its feet in each frame, facing right, so the tape
/// and leaf run between them. All in art pixels and seconds, across
/// ([StoryPose.at]'s dx) from the thing's foot, through [squeeze] so it
/// fits the moss beside a plot near a wall.
class BuildStory {
  BuildStory({
    required this.seconds,
    this.gags = const [],
    required this.beats,
    required this.keys,
    required this.props,
    required this.hands,
    this.mirrors = true,
  });

  factory BuildStory.fromJson(Map<String, Object?> map) {
    final keys = map['keys']! as Map<String, Object?>;
    final hands = map['hands']! as Map<String, Object?>;
    return BuildStory(
      seconds: _num(map['seconds']),
      gags: [
        for (final g in (map['gags'] as List?) ?? const [])
          (
            from: _num((g as Map)['from']),
            to: _num(g['to']),
            name: g['name'] as String,
          ),
      ]..sort((a, b) => a.from.compareTo(b.from)),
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
      mirrors: map['mirrors'] != false,
    );
  }

  /// How long it is with every gag, seconds: the time its keys and props
  /// are in.
  final double seconds;

  /// Its gags, in order, none overlapping.
  final List<StoryGag> gags;
  final List<StoryBeat> beats;
  final Map<String, List<StoryKey>> keys;
  final List<StoryProp> props;
  final Map<String, Map<String, Offset>> hands;

  /// Whether it can be played mirrored (not if the thing itself is built
  /// from one side: the waterfall's rim).
  final bool mirrors;

  /// The makings it has ([StoryProp.id]).
  Set<String> get pieceIds => {
    for (final p in props)
      if (p.kind == StoryPropKind.piece) p.id,
  };

  /// Every frame each ant shows in it.
  Map<String, Set<String>> get frames => {
    for (final MapEntry(:key, :value) in keys.entries)
      key: {for (final k in value) ...k.frames},
  };

  /// The cut a build with [time] seconds to fill plays: with whichever of
  /// its gags fit, picked by [seed] so each build goes its own way, none
  /// twice until they've all been seen (a long build).
  StoryCut cutFor(double time, {int seed = 0}) {
    final random = math.Random(seed);
    final picked = <StoryGag>[];
    var left = time - const StoryCut([]).lengthOf(this);
    while (gags.isNotEmpty) {
      final before = left;
      for (final g in [...gags]..shuffle(random)) {
        final d = g.to - g.from;
        if (d <= 0 || d > left) continue;
        picked.add(g);
        left -= d;
      }
      if (left == before) break;
    }
    return StoryCut(picked);
  }

  /// Where ant [who] is and what it shows [t] seconds into it played once
  /// (before it starts, as it starts). With [still] (Reduce Motion) it
  /// doesn't hop, and holds one pose a key ([StoryKey.heldFrame]).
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
    final place = k.placeAt(since);
    final frame = still ? k.heldFrame : k.frameAt(since, place.walked);
    var lift = 0.0;
    if (!still && k.lift > 0 && since < hopTime) {
      lift = (k.lift * math.sin(math.pi * since / hopTime)).roundToDouble();
    }
    return (
      at: Offset(squeeze.of(place.x), place.y),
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
  /// ant's hand is then (from [handOf]), and [facing] whether it's facing
  /// left and the row it's on. With [still] nothing zips, pops
  /// or sparks.
  StoryScene sceneAt(
    double t,
    Offset? Function(String who) hand, {
    ({bool left, double row})? Function(String who)? facing,
    String holder = 'ant_chip',
    bool still = false,
    StorySqueeze squeeze = StorySqueeze.none,
  }) {
    StoryProp? tape, zip;
    double? pebble;
    var marks = <double>[];
    var stakes = <({double x, double up})>[];
    var leaf = false;
    // Each piece's last two cues: where it is, and where it came from.
    final pieces = <String, (StoryProp?, StoryProp)>{};
    var frame = 'build0';
    var wobbleAt = double.negativeInfinity;
    final taps = <({double x, double fade, bool big})>[];
    final puffs = <({double x, double fade})>[];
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
          if (p.at case final x?) {
            final at = squeeze.of(x);
            marks.remove(at);
            stakes.removeWhere((s) => s.x == at);
          } else {
            pebble = null;
            marks = [];
            stakes = [];
          }
        case StoryPropKind.piece:
          pieces[p.id] = (pieces[p.id]?.$2, p);
        case StoryPropKind.leaf:
          leaf = true;
        case StoryPropKind.noLeaf:
          leaf = false;
        case StoryPropKind.tap:
          final lasts = p.big ? whackTime : tapTime;
          if (!still && t - p.t < lasts) {
            final fade = 1 - (t - p.t) / lasts;
            taps.add((x: squeeze.of(p.x), fade: fade, big: p.big));
          }
        case StoryPropKind.puff:
          if (!still && t - p.t < puffTime) {
            puffs.add((x: squeeze.of(p.x), fade: 1 - (t - p.t) / puffTime));
          }
        case StoryPropKind.build:
          frame = (squeeze.flip ? p.flipped : null) ?? p.frame ?? frame;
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
    ({Offset at, double row})? placeOf(StoryProp? p) {
      if (p == null || p.frame == null) return null;
      if (p.by.isEmpty) {
        return (at: Offset(squeeze.of(p.x), p.y - p.up), row: p.row ?? p.y);
      }
      final hands = [for (final who in p.by) ?hand(who)];
      if (hands.length < p.by.length) return null;
      final ways = [for (final who in p.by) facing?.call(who)];
      final middle = hands.reduce((a, b) => a + b) / hands.length.toDouble();
      final ahead = p.by.length > 1
          ? (squeeze.flip ? -p.x : p.x)
          : (ways.first?.left ?? false)
          ? -p.x
          : p.x;
      return (
        at: middle.translate(ahead, -p.up),
        // In front of whoever has it.
        row: 1 + ways.fold(0.0, (m, w) => math.max(m, w?.row ?? 0)),
      );
    }

    final there = <StoryPiece>[];
    for (final MapEntry(key: id, value: (was, now)) in pieces.entries) {
      final to = placeOf(now);
      if (to == null) continue;
      var at = to.at;
      final s = (t - now.t) / pieceTime;
      if (!still && s < 1) {
        if (placeOf(was) case final from?) at = Offset.lerp(from.at, at, s)!;
      }
      there.add((id: id, frame: now.frame!, at: at, row: to.row));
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
      puffs: puffs,
      pieces: there,
      frame: frame,
      wobble: still || wob >= wobbleTime
          ? 0
          : (math.sin(wob * 40) * (1 - wob / wobbleTime) * 1.5).round(),
    );
  }

  /// How long a stake takes to pop up, a tap's spark, a whack's burst
  /// and a puff of dust last, and the thing
  /// wobbles springing into place.
  static const stakeTime = 0.15;
  static const tapTime = 0.12;
  static const whackTime = 0.21;
  static const puffTime = 0.45;
  static const wobbleTime = 0.5;

  /// How long a piece takes from the ground to their hands, or hand to
  /// hand, or down.
  static const pieceTime = 0.12;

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

/// A [BuildStory] as one build plays it: its story, with [gags] of it (in
/// the order they were picked) let in where they come. At one spot they
/// play as picked; one picked again plays again.
class StoryCut {
  const StoryCut(this.gags);

  final List<StoryGag> gags;

  /// How long [story] is so cut, seconds.
  double lengthOf(BuildStory story) {
    var length = story.seconds;
    for (final g in story.gags) {
      length -= g.to - g.from;
    }
    for (final g in gags) {
      length += g.to - g.from;
    }
    return length;
  }

  /// Where [t] seconds into it, so cut, falls in [story]'s own time.
  double timeIn(BuildStory story, double t) {
    var at = 0.0, left = t;
    final all = story.gags;
    for (var i = 0; i < all.length;) {
      // The gags one after another here, as one spot.
      var end = i + 1;
      while (end < all.length && all[end].from - all[end - 1].to < 1e-3) {
        end++;
      }
      final here = all.sublist(i, end);
      final before = here.first.from - at;
      if (left < before) return at + left;
      left -= before;
      for (final g in gags) {
        if (!here.contains(g)) continue;
        final d = g.to - g.from;
        if (left < d) return g.from + left;
        left -= d;
      }
      at = here.last.to;
      i = end;
    }
    return math.min(at + left, story.seconds);
  }
}

/// Fitting a [BuildStory] beside a plot near a wall: played mirrored if
/// that gives it more room (and it can be, [BuildStory.mirrors]) ([flip]: everything across the other way, each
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
    if (!story.mirrors) return asIs;
    // Whichever has them covering each other less.
    double cost(StorySqueeze s) =>
        s.left == 1 && s.right == 1 ? 0 : story.crowdedFor(s);
    final better = cost(flipped).compareTo(cost(asIs));
    if (better != 0) return better < 0 ? flipped : asIs;
    // As good either way: whichever has less of it drawn in.
    double lost(double goes, double kept) =>
        math.max(0, goes - keep) * (1 - kept);
    return lost(reach.right, flipped.left) + lost(reach.left, flipped.right) <
            lost(reach.left, asIs.left) + lost(reach.right, asIs.right)
        ? flipped
        : asIs;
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
