import 'dart:math' as math;
import 'dart:ui';

import '../art/palette.dart';
import '../content/content.dart';
import 'moss_bed.dart';
import 'overgrowth.dart';
import 'shelf.dart';
import 'sowing.dart';

export 'moss_bed.dart' show PlantSide;
export 'overgrowth.dart';

/// One stage of a plant's growth: its sprite and the maps the light shader
/// reads, as image files under `assets/images/` (written by
/// `art/pipeline/build_plants.py`).
class PlantStage {
  const PlantStage({
    required this.sprite,
    required this.normal,
    required this.occlusion,
    required this.haze,
    this.shadow,
    this.growTime,
    this.waterings,
  });

  /// `plants/<name>`: the sprite and its maps, named as the pipeline
  /// writes them.
  const PlantStage.named(
    String name, {
    this.shadow,
    this.growTime,
    this.waterings,
  }) : sprite = 'plants/$name.png',
       normal = 'plants/${name}_normal.png',
       occlusion = 'plants/${name}_occlusion.png',
       haze = 'plants/${name}_haze.png';

  /// From a manifest's stage: its `name`, and optionally its own `shadow`,
  /// `growHours` and `waterings`.
  factory PlantStage.fromJson(Map<String, Object?> map) {
    final json = Json(map);
    final hours = map['growHours'] as num?;
    final waterings = map['waterings'] as num?;
    return PlantStage.named(
      json.string('name'),
      shadow: map['shadow'] == null
          ? null
          : FootShadow.fromJson(json.object('shadow').map),
      growTime: hours == null
          ? null
          : Duration(seconds: (hours * Duration.secondsPerHour).round()),
      waterings: waterings?.toInt().clamp(1, PlantType.maxWaterings),
    );
  }

  /// How many waterings it takes to grow into the next stage, if it says
  /// (the manifest's `waterings`): a stage of a few minutes takes more
  /// than its time over its kind's `wetHours` ([PlantType.wateringsAt]).
  final int? waterings;

  /// The shadow it casts, if smaller than its kind's ([PlantType.shadow],
  /// the grown plant's): a nub casts a little one.
  final FootShadow? shadow;

  /// How long it takes to grow into the next stage; null for the last.
  final Duration? growTime;

  final String sprite;
  final String normal;

  /// Its contact shadows (stems under their caps, and their feet), in
  /// shares of `SceneLight.shadeSteps`.
  final String occlusion;

  /// How much of the plant's haze each pixel takes (the outline less).
  final String haze;
}

/// The shadow a plant casts on the ground around its foot: an oval of
/// light-ramp steps darker, [steps] in its middle (about two once the haze
/// softens it, on a hill partway back) and fading to none at its
/// edge, [halfWidth] by [halfHeight] art pixels, its middle [offset] from
/// the foot (down and right, away from the sun, so most of it lands on the
/// moss in front of the foot rather than behind the stems). Drawn into the
/// art's occlusion map, so the moss under it steps darker along its ramps.
class FootShadow {
  const FootShadow({
    required this.halfWidth,
    this.halfHeight = 6,
    this.offset = const Offset(3, 1),
    this.steps = 2.4,
  });

  /// From a manifest's `shadow`: `halfWidth`, and optionally
  /// `halfHeight`, `offset` (`[x, y]`) and `steps`.
  factory FootShadow.fromJson(Map<String, Object?> map) {
    final json = Json(map);
    const d = FootShadow(halfWidth: 0);
    return FootShadow(
      halfWidth: json.number('halfWidth'),
      halfHeight: json.number('halfHeight', d.halfHeight),
      offset: json.offset('offset', d.offset),
      steps: json.number('steps', d.steps),
    );
  }

  final double halfWidth;
  final double halfHeight;
  final Offset offset;
  final double steps;

  /// How many steps darker the ground at [p] is, for a plant whose foot is
  /// at [foot].
  double stepsAt(Offset foot, Offset p) {
    final d = p - (foot + offset);
    final r =
        (d.dx / halfWidth) * (d.dx / halfWidth) +
        (d.dy / halfHeight) * (d.dy / halfHeight);
    return r >= 1 ? 0 : steps * (1 - r);
  }

  /// From [raisedFull] art pixels up, a shadow is [raisedSize] its size
  /// and [raisedSteps] as dark (`raised`).
  static const raisedFull = 60.0;
  static const raisedSize = 0.55;
  static const raisedSteps = 0.9;

  /// The shadow of something [lift] art pixels up off the ground (a
  /// critter flying): smaller and fainter the higher it is, down to
  /// [raisedSize] and [raisedSteps] of this one from [raisedFull] up. It
  /// stays put around the foot below it.
  FootShadow raised(double lift) {
    final k = (lift / raisedFull).clamp(0.0, 1.0);
    final size = 1 - (1 - raisedSize) * k;
    return FootShadow(
      halfWidth: halfWidth * size,
      halfHeight: halfHeight * size,
      offset: offset,
      steps: steps * (1 - (1 - raisedSteps) * k),
    );
  }

  /// The art pixels it can touch around [foot].
  Rect boundsAt(Offset foot) => Rect.fromCenter(
    center: foot + offset,
    width: halfWidth * 2,
    height: halfHeight * 2,
  );
}

/// The patch of turned earth a planted plant stands in, so it reads as
/// planted: drawn by `art/pipeline/build_plants.py` (`PATCHES`) in the
/// jar's soil browns, lit like the plant, just behind it. It belongs to the
/// planting, not a growth stage: every stage stands in the same soil.
class SoilPatch {
  /// How the soil darkens under a plant whose soil is wet, as a shadow
  /// around its foot: most of the patch about two steps darker, fading at
  /// its rim (each pixel keeps the darker of this and its own shade).
  static const wet = FootShadow(
    halfWidth: 28,
    halfHeight: 9,
    offset: Offset(0, 1),
    steps: 2,
  );

  const SoilPatch({
    required this.id,
    required this.maps,
    required this.size,
    required this.foot,
  });

  /// From its manifest (`assets/content/soil_patches/<id>.json`): its
  /// sprite and maps are `plants/<id>`.
  factory SoilPatch.fromJson(Map<String, Object?> map) {
    final json = Json(map);
    final id = json.string('id');
    return SoilPatch(
      id: id,
      maps: PlantStage.named(id),
      size: json.size('size'),
      foot: json.offset('foot'),
    );
  }

  final String id;

  /// Its sprite and maps (`PlantStage.named`).
  final PlantStage maps;

  /// Its canvas, in art pixels.
  final Size size;

  /// Where the plant's foot lands on it: most of the patch shows in front
  /// of the stems, and a little at their sides.
  final Offset foot;
}

/// One of the colors a kind of plant comes in: its [name] for the player
/// and the palette colors it swaps in ([tones]: a palette color's name, as
/// the sprites are written, to the name of the one drawn in its place).
/// The first color of a kind is as painted, with no tones. Swapped as the
/// sprites load, so every color stays on the palette and is lit the same.
class PlantColor {
  const PlantColor({required this.name, this.tones = const {}});

  /// From a manifest's color: its `name`, and optionally its `tones`.
  /// Throws a [FormatException] for a tone that isn't a palette color.
  factory PlantColor.fromJson(Map<String, Object?> map) {
    final json = Json(map);
    final tones = <String, String>{
      for (final MapEntry(:key, :value)
          in (map['tones'] as Map<String, Object?>? ?? {}).entries)
        key: value! as String,
    };
    for (final name in [...tones.keys, ...tones.values]) {
      if (paletteColor(name) == null) {
        throw FormatException('no palette color "$name"');
      }
    }
    return PlantColor(name: json.string('name'), tones: tones);
  }

  final String name;
  final Map<String, String> tones;

  /// The palette color called [name] (`rose8`: the family's ramp, darkest
  /// first, and its place in it), or null if there's none.
  static Color? paletteColor(String name) {
    final m = RegExp(r'^([a-z]+)(\d+)$').firstMatch(name);
    final ramp = m == null ? null : Palette.ramps[m[1]];
    final i = m == null ? null : int.parse(m[2]!);
    if (ramp == null || i == null || i >= ramp.length) return null;
    return ramp[i];
  }

  /// [tones] as colors, each as 0xRRGGBB.
  Map<int, int> get swaps => {
    for (final MapEntry(:key, :value) in tones.entries)
      paletteColor(key)!.toARGB32() & 0xFFFFFF:
          paletteColor(value)!.toARGB32() & 0xFFFFFF,
  };
}

/// How many bites have been taken from each side of a grown plant.
class Bitten {
  const Bitten(this.left, this.right);

  /// Whole.
  static const none = Bitten(0, 0);

  final int left, right;

  /// Bites taken in all.
  int get total => left + right;

  /// Bites taken from [side].
  int on(PlantSide side) => side == PlantSide.left ? left : right;

  /// With one more taken from [side].
  Bitten plus(PlantSide side) => side == PlantSide.left
      ? Bitten(left + 1, right)
      : Bitten(left, right + 1);

  /// With [n] bites grown back, each on the side missing more (the left on
  /// a tie), never past whole.
  Bitten regrown(int n) {
    var l = left, r = right;
    for (var i = 0; i < n && l + r > 0; i++) {
      if (l >= r) {
        l--;
      } else {
        r--;
      }
    }
    return Bitten(l, r);
  }

  /// With no side past [perSide] or below none.
  Bitten clamp(int perSide) =>
      Bitten(left.clamp(0, perSide), right.clamp(0, perSide));

  @override
  bool operator ==(Object other) =>
      other is Bitten && other.left == left && other.right == right;

  @override
  int get hashCode => Object.hash(left, right);

  @override
  String toString() => 'Bitten($left, $right)';
}

/// How a kind of plant is eaten, grown (the manifest's `bites`): [perSide]
/// bites a side, growing back one a watering while its kind makes no
/// nectar ([Plant.watered]), else one per [regrowTime] of wet soil. Each way
/// it can look bitten ([looks]) is its own sprite and maps, drawn by its
/// draw script (`draw_mushroom.py`) from the manifest's `sites`.
class PlantBites {
  const PlantBites({
    required this.perSide,
    required this.regrowTime,
    this.regrowFrames = 0,
  });

  /// From a manifest's `bites`: `perSide` (at least 1), `regrowHours` and
  /// `regrowFrames` (none if it hasn't any).
  factory PlantBites.fromJson(Map<String, Object?> map) {
    final json = Json(map);
    final per = json.number('perSide').round();
    final hours = json.number('regrowHours');
    final frames = (map['regrowFrames'] as num?)?.round() ?? 0;
    if (per < 1) throw const FormatException('bites: perSide under 1');
    if (hours <= 0) {
      throw const FormatException('bites: regrowHours not over 0');
    }
    return PlantBites(
      perSide: per,
      regrowTime: Duration(seconds: (hours * Duration.secondsPerHour).round()),
      regrowFrames: frames < 2 ? 0 : frames,
    );
  }

  final int perSide;
  final Duration regrowTime;

  /// How many frames a bite takes to grow back in (`art/pipeline/
  /// regrowth.py`): its bitten look is frame 0, the look with it back
  /// [regrowFrames], and between them overlays drawn over the bitten look,
  /// `<last>_regrow_<side>_<bite>_<k>`, its leaf growing back out from the
  /// plant. 0: none, it just pops back.
  final int regrowFrames;

  /// How many regrowth overlays its sheet holds a color: each side's
  /// every bite, [regrowFrames] less one each.
  int get regrowLooks =>
      regrowFrames < 2 ? 0 : 2 * perSide * (regrowFrames - 1);

  /// Bites a whole one has.
  int get total => perSide * 2;

  /// Every bitten look, in the order its sheet holds them after its
  /// stages: left-major, whole left out (`content.bitten_looks`).
  List<Bitten> get looks => [
    for (var l = 0; l <= perSide; l++)
      for (var r = 0; r <= perSide; r++)
        if (l + r > 0) Bitten(l, r),
  ];

  /// [bitten]'s place in [looks].
  int lookOf(Bitten bitten) {
    final b = bitten.clamp(perSide);
    return b.left * (perSide + 1) + b.right - 1;
  }
}

/// How a kind of plant makes nectar, grown (the manifest's `nectar`): a
/// drop over [refillTime] of wet soil, held over its top until it's
/// picked. Dry soil only pauses it.
class PlantNectar {
  const PlantNectar({required this.refillTime});

  /// From a manifest's `nectar`: `refillHours` (over 0).
  factory PlantNectar.fromJson(Map<String, Object?> map) {
    final hours = Json(map).number('refillHours');
    if (hours <= 0) {
      throw const FormatException('nectar: refillHours not over 0');
    }
    return PlantNectar(
      refillTime: Duration(seconds: (hours * Duration.secondsPerHour).round()),
    );
  }

  /// Wet time a drop takes.
  final Duration refillTime;
}

/// A kind of plant: its growth stages, first to last, all drawn on one
/// canvas of [size] art pixels with the foot at [foot], so a plant stays put
/// on its plot as it grows. Grown, it may be eaten ([bites]).
class PlantType implements Placeable {
  const PlantType({
    required this.id,
    String? name,
    required this.size,
    required this.foot,
    required this.stages,
    required this.shadow,
    required this.patch,
    this.colors = const [PlantColor(name: 'Natural')],
    this.wetTime = defaultWetTime,
    this.bites,
    this._nectar,
    this.growFrames = 1,
    this.price,
    this.overgrowth,
    this.fact,
  }) : name = name ?? id;

  /// A fun fact about it, for its field book page once it's crossed off
  /// (the manifest's `fact`).
  final String? fact;

  /// What its seeds cost in the shop, in dewdrops (the manifest's
  /// `price`); null if it isn't sold.
  final int? price;

  /// How many frames each stage but the last is drawn in as it grows
  /// toward the next (the manifest's `growFrames`): the stage itself, then
  /// `<stage>_g1` to `_g<growFrames - 1>`, that share of the way to the
  /// next. 1 for a kind drawn only at its stages.
  final int growFrames;

  /// How long a watering keeps a kind's soil wet when its manifest doesn't
  /// say (`wetHours`).
  static const defaultWetTime = Duration(hours: 4);

  /// From its manifest (`assets/content/plants/<id>.json`); its `patch`
  /// names one of [patches].
  factory PlantType.fromJson(
    Map<String, Object?> map,
    Map<String, SoilPatch> patches,
  ) {
    final json = Json(map);
    final patch = json.string('patch');
    final wet = map['wetHours'] as num?;
    return PlantType(
      id: json.string('id'),
      name: map['name'] as String?,
      size: json.size('size'),
      foot: json.offset('foot'),
      stages: [
        for (final s in json.list('stages'))
          PlantStage.fromJson(s! as Map<String, Object?>),
      ],
      shadow: FootShadow.fromJson(json.object('shadow').map),
      patch:
          patches[patch] ?? (throw FormatException('no soil patch "$patch"')),
      colors: map['colors'] == null
          ? const [PlantColor(name: 'Natural')]
          : [
              for (final c in json.list('colors'))
                PlantColor.fromJson(c! as Map<String, Object?>),
            ],
      wetTime: wet == null
          ? defaultWetTime
          : Duration(minutes: (wet * 60).round()),
      bites: map['bites'] == null
          ? null
          : PlantBites.fromJson(json.object('bites').map),
      nectar: map['nectar'] == null
          ? null
          : PlantNectar.fromJson(json.object('nectar').map),
      growFrames: math.max(1, (map['growFrames'] as num?)?.round() ?? 1),
      price: _priceOf(map['price']),
      overgrowth: map['overgrowth'] == null
          ? null
          : PlantOvergrowth.fromJson(json.object('overgrowth').map),
      fact: map['fact'] as String?,
    );
  }

  /// How it overgrows once grown, or null if it doesn't.
  final PlantOvergrowth? overgrowth;

  /// How it's eaten once grown, or null if it isn't.
  final PlantBites? bites;

  /// How it makes nectar once grown, or null if it doesn't (or nectar is
  /// shelved, [Shelf.nectar]).
  PlantNectar? get nectar => Shelf.nectar ? null : _nectar;
  final PlantNectar? _nectar;

  /// Its manifest's nectar, shelved or not.
  PlantNectar? get nectarAsMade => _nectar;

  /// Whether a plant of it at [stage] can be eaten: it's grown and its
  /// kind has [bites].
  bool edibleAt(int stage) => bites != null && stage >= stages.length - 1;

  /// Every look its sheet holds, in order: its [stages], then its last
  /// stage bitten ([PlantBites.looks]), each `<last>_bitten_<left>_<right>`,
  /// then each stage but the last part way grown ([growFrames]), each
  /// `<stage>_g<frame>`, then each piece of its [overgrowth] drying in,
  /// `<last>_over_<piece>_<k>`, then each of its bites growing back
  /// ([PlantBites.regrowFrames]), `<last>_regrow_<side>_<bite>_<k>`
  /// (`content.plant_looks`).
  List<PlantStage> get looks {
    final last = stages.last;
    final file = last.sprite;
    final name = file.substring(file.lastIndexOf('/') + 1).split('.').first;
    return [
      ...stages,
      for (final b in bites?.looks ?? const <Bitten>[])
        PlantStage.named(
          '${name}_bitten_${b.left}_${b.right}',
          shadow: last.shadow,
        ),
      for (final stage in stages.take(stages.length - 1))
        for (var frame = 1; frame < growFrames; frame++)
          PlantStage.named(
            '${_nameOf(stage)}_g$frame',
            shadow: stage.shadow,
            growTime: stage.growTime,
          ),
      for (final piece in overgrowth?.pieces ?? const <OvergrowthPiece>[])
        for (var k = 1; k <= overgrowth!.frames; k++)
          PlantStage.named('${name}_over_${piece.name}_$k'),
      if (bites case final b? when b.regrowLooks > 0)
        for (final side in const ['left', 'right'])
          for (var bite = 1; bite <= b.perSide; bite++)
            for (var k = 1; k < b.regrowFrames; k++)
              PlantStage.named('${name}_regrow_${side}_${bite}_$k'),
    ];
  }

  static String _nameOf(PlantStage stage) {
    final file = stage.sprite;
    return file.substring(file.lastIndexOf('/') + 1).split('.').first;
  }

  int get _bittenCount => bites?.looks.length ?? 0;

  /// How many looks its sheet holds a color ([looks]).
  int get lookCount => _regrowAt + (bites?.regrowLooks ?? 0);

  /// Where its bites' regrowth looks start in a color's row.
  int get _regrowAt =>
      _overgrowthAt + (overgrowth?.pieces.length ?? 0) * _overFrames;

  /// Its batch's cell for bite [bite] (1, the first eaten, to
  /// `perSide`) on its [left] side or its right growing back, frame [k]
  /// (1 to `regrowFrames` less one) of its [PlantBites.regrowFrames], in
  /// [color]: an overlay drawn over its bitten look. Null if its kind has
  /// no regrow frames.
  int? regrowCellOf({
    required bool left,
    required int bite,
    required int k,
    required int color,
  }) {
    final b = bites;
    if (b == null || b.regrowLooks == 0) return null;
    final per = b.regrowFrames - 1;
    final side = left ? 0 : 1;
    return colorIndex(color) * lookCount +
        _regrowAt +
        (side * b.perSide + bite.clamp(1, b.perSide) - 1) * per +
        k.clamp(1, per) -
        1;
  }

  /// Where its overgrowth's looks start in a color's row.
  int get _overgrowthAt =>
      stages.length + _bittenCount + (stages.length - 1) * (growFrames - 1);

  int get _overFrames => overgrowth?.frames ?? 0;

  /// Its batch's cell for piece [piece] of its [overgrowth] in [color],
  /// look [k] of its frames (1, just its tip, to `frames`, whole).
  int pieceCellOf(int piece, int k, int color) =>
      colorIndex(color) * lookCount +
      _overgrowthAt +
      piece * _overFrames +
      (k.clamp(1, _overFrames) - 1);

  /// Which look a plant at [stage] with [bitten] shows: its stage, or
  /// grown with bites out of it, its bitten look; [frame] of its
  /// [growFrames] on toward the next stage, that frame.
  int lookOf(int stage, [Bitten bitten = Bitten.none, int frame = 0]) {
    final b = bites;
    if (b != null && bitten.total > 0 && edibleAt(stage)) {
      return stages.length + b.lookOf(bitten);
    }
    if (frame <= 0 || frame >= growFrames || stage >= stages.length - 1) {
      return stage;
    }
    return stages.length + _bittenCount + stage * (growFrames - 1) + frame - 1;
  }

  /// How far grown [growth] of wet growth is, in stages: its stage, plus
  /// the share of the way it is to the next (0 to 1). The last stage at
  /// most.
  double positionOf(Duration growth) {
    final stage = stageAt(growth);
    if (stage >= stages.length - 1) return (stages.length - 1).toDouble();
    final start = growthTo(stage), time = stages[stage].growTime!;
    return stage + (growth - start).inMicroseconds / time.inMicroseconds;
  }

  /// How far toward its last stage a plant still growing into it is drawn:
  /// held here till it's really there, so one still growing never looks
  /// grown, and it fills out as it grows up.
  static const nearlyGrown = 0.5;

  /// Where a plant grown to [position] ([positionOf]) is drawn: there, but
  /// growing into its last stage only [nearlyGrown] of the way.
  double drawnAt(double position) {
    final from = stages.length - 2;
    if (position <= from || position >= from + 1) return position;
    return from + (position - from) * nearlyGrown;
  }

  /// The wet growth it takes to be grown to [position] ([positionOf]).
  Duration growthOf(double position) {
    final last = stages.length - 1;
    if (position >= last) return growthTo(last);
    if (position <= 0) return Duration.zero;
    final stage = position.floor();
    final time = stages[stage].growTime ?? Duration.zero;
    return growthTo(stage) +
        Duration(
          microseconds: ((position - stage) * time.inMicroseconds).round(),
        );
  }

  /// The stage and frame ([growFrames]) a plant grown to [position]
  /// ([positionOf]) shows.
  ({int stage, int frame}) frameAt(double position) {
    final last = stages.length - 1;
    if (position >= last) return (stage: last, frame: 0);
    final stage = math.max(0, position.floor());
    final frame = ((position - stage) * growFrames).floor().clamp(
      0,
      growFrames - 1,
    );
    return (stage: stage, frame: frame);
  }

  @override
  final String id;

  /// What the player calls it (the manifest's `name`; its id if none).
  @override
  final String name;

  /// Every stage's canvas, in art pixels.
  @override
  final Size size;

  /// Where the plant meets the ground on the canvas, in art pixels from its
  /// top-left: on the moss bed, this lands on its plot's foot
  /// (`MossBed.footOf`).
  @override
  final Offset foot;

  /// How far it reaches above its foot: its canvas above the foot.
  @override
  double get height => foot.dy;

  @override
  String get ghostSprite => stages.last.sprite;

  @override
  Size get patchSize => patch.size;

  @override
  Offset get patchFoot => patch.foot;

  final List<PlantStage> stages;

  /// The shadow it casts around its foot (on the moss and its soil patch),
  /// grown.
  final FootShadow shadow;

  /// The shadow it casts at [stage]: the stage's own, or [shadow].
  FootShadow shadowAt(int stage) => stages[stage].shadow ?? shadow;

  /// Which stage a plant with [growth] of wet growth is at: each stage
  /// takes its [PlantStage.growTime] of it, and it stays at the last.
  int stageAt(Duration growth) {
    var left = growth;
    for (var i = 0; i < stages.length - 1; i++) {
      final t = stages[i].growTime;
      if (t == null || left < t) return i;
      left -= t;
    }
    return stages.length - 1;
  }

  /// The wet growth it takes to reach [stage] from planting.
  Duration growthTo(int stage) {
    var sum = Duration.zero;
    for (var i = 0; i < stage && i < stages.length - 1; i++) {
      sum += stages[i].growTime ?? Duration.zero;
    }
    return sum;
  }

  /// About how long one watering keeps its soil wet (the manifest's
  /// `wetHours`): each stage's growth is split into [wateringsAt] equal
  /// waterings of about this long.
  final Duration wetTime;

  /// How long a watering keeps it wet once grown: one bite's
  /// [PlantBites.regrowTime] for a kind eaten and making no nectar (a
  /// watering grows back one bite at once, then the soil has to dry before
  /// the next, so food comes from plants and waterings, not wet hours);
  /// else [wetTime].
  Duration get grownWetTime {
    final b = bites;
    return b != null && nectar == null ? b.regrowTime : wetTime;
  }

  /// The most waterings a stage takes.
  static const maxWaterings = 5;

  /// The fewest the first stage takes: a seedling dries out fast.
  static const seedlingWaterings = 2;

  /// How many waterings [stage] takes to grow into the next: its own
  /// [PlantStage.waterings] if it says, else as many whole [wetTime]s as
  /// fit in its [PlantStage.growTime], from 1 (the first stage,
  /// [seedlingWaterings]) to [maxWaterings]. None at the last.
  int wateringsAt(int stage) {
    if (stage >= stages.length - 1) return 0;
    if (stages[stage].waterings case final n?) return n;
    final time = stages[stage].growTime ?? Duration.zero;
    return (time.inMicroseconds ~/ wetTime.inMicroseconds).clamp(
      stage == 0 ? seedlingWaterings : 1,
      maxWaterings,
    );
  }

  /// Where a watering given at [growth] stops growing it: the end of the
  /// watering step [growth] is in (each stage split into [wateringsAt]
  /// equal steps). The last step of a stage ends at the next stage, so it's
  /// thirsty again right as it grows. [growth] itself once it's grown.
  Duration stepEnd(Duration growth) {
    final stage = stageAt(growth);
    final steps = wateringsAt(stage);
    if (steps == 0) return growth;
    final start = growthTo(stage).inMicroseconds;
    final total = growthTo(stage + 1).inMicroseconds - start;
    final into = growth.inMicroseconds - start;
    final step = math.min(steps, into * steps ~/ total + 1);
    return Duration(microseconds: start + total * step ~/ steps);
  }

  /// What the player calls [stage]: its sprite's name past the kind's id
  /// (`mushroom_button` is "Button").
  String stageLabel(int stage) {
    final file = stages[stage].sprite;
    final name = file.substring(file.lastIndexOf('/') + 1).split('.').first;
    final bare = name.startsWith('${id}_')
        ? name.substring(id.length + 1)
        : name;
    final words = bare.replaceAll('_', ' ');
    return words.isEmpty ? words : words[0].toUpperCase() + words.substring(1);
  }

  /// How long it takes from planting to the last stage.
  Duration get growTime => stages.fold(
    Duration.zero,
    (sum, s) => sum + (s.growTime ?? Duration.zero),
  );

  /// The soil it's planted in.
  final SoilPatch patch;

  /// The colors it comes in (the manifest's `colors`), as painted first.
  /// A kind with none listed comes only as painted.
  final List<PlantColor> colors;

  /// [color] as one of its [colors]: the first if it's out of range (a
  /// color a kind no longer comes in).
  int colorIndex(int color) => color >= 0 && color < colors.length ? color : 0;

  /// Its batch's cell for [stage] in [color], [bitten] if grown, [frame]
  /// of its way to the next stage ([lookOf]): a row of [looks] per color.
  int cellOf(
    int stage,
    int color, [
    Bitten bitten = Bitten.none,
    int frame = 0,
  ]) => colorIndex(color) * lookCount + lookOf(stage, bitten, frame);
}

/// A plant in the jar: which kind (a [PlantType]'s id), on which plot of
/// the moss bed, when it was planted and how far it has grown.
///
/// It grows only while its soil is wet. Each watering ([watered]) grows it
/// one step ([PlantType.stepEnd]) over the time that takes, then the soil
/// is dry and it waits for the next. Dry soil only pauses it: nothing is
/// ever undone.
///
/// Grown, a kind with [PlantType.bites] can be eaten ([eaten]): a bite out
/// of one side of its cap. While its kind makes no nectar, a watering grows
/// one bite back at once and keeps its soil wet for
/// [PlantType.grownWetTime] (one bite's [PlantBites.regrowTime]) before it
/// can be watered again; else bites grow back while its soil is wet, one
/// per [PlantBites.regrowTime] ([bittenAt]). Being eaten never touches its
/// growth.
class Plant {
  const Plant(
    this.type, {
    required this.plot,
    this.stage = 0,
    this.plantedAt,
    this.color = 0,
    this.growth = Duration.zero,
    this.wateredAt,
    this.bites = Bitten.none,
    this.bitesAt,
    this.regrowth = Duration.zero,
    this.sowing,
    this.seen,
    this.tidyAt,
    this.snipped = const {},
    this.nectarAt,
    this.nectarWet = Duration.zero,
    this.mistedAt,
  });
  final String type;

  /// When it was last misted, or null if never. Grown, a plant makes
  /// nectar only while it's misted: for [mistTime] after this
  /// ([isMisted]). Misting again starts the window over; it never makes
  /// nectar faster, and an unmisted plant only stops making it.
  final DateTime? mistedAt;

  /// How long a misting lets a grown plant make nectar.
  static const mistTime = Duration(hours: 24);

  /// When its misting wears off, or null if it's never been misted.
  DateTime? get mistedUntil => mistedAt?.add(mistTime);

  /// Whether it's misted at [now]: within [mistTime] of [mistedAt] (a
  /// clock set back before it counts as misted).
  bool isMisted(DateTime now) {
    final until = mistedUntil;
    return until != null && now.isBefore(until);
  }

  /// How long its misting lasts from [now], or null if it isn't misted.
  Duration? mistLeft(DateTime now) =>
      isMisted(now) ? mistedUntil!.difference(now) : null;

  /// Whether it can be misted at [now]: grown, of any kind (with nectar
  /// shelved every grown plant takes a misting, for a dewdrop and a glow;
  /// with it, only a kind that makes nectar). Misted or not: misting
  /// again refreshes it.
  bool canMist(PlantType type, DateTime now) =>
      !isSeed &&
      (Shelf.nectar || type.nectar != null) &&
      stageAt(type, now) >= type.stages.length - 1;

  /// Whether it wants misting at [now]: it could make nectar ([canMist])
  /// but isn't misted.
  bool wantsMisting(PlantType type, DateTime now) =>
      canMist(type, now) && !isMisted(now);

  /// It, misted at [now] (it must be [canMist]): it makes nectar for
  /// [mistTime] from now. What its wet soil made toward a drop is kept.
  Plant misted(PlantType type, DateTime now) {
    assert(canMist(type, now));
    final nectar = nectarWetAt(type, now);
    return _with(
      sowing: sowing,
      wateredAt: wateredAt,
      nectarAt: nectar == null ? null : now,
      nectarWet: nectar,
      mistedAt: now,
    );
  }

  /// How long its soil was wet while it was misted, between [from] and
  /// [to].
  Duration wetMistedBetween(PlantType type, DateTime from, DateTime to) {
    final misted = mistedAt;
    if (misted == null) return Duration.zero;
    final start = misted.isAfter(from) ? misted : from;
    final until = mistedUntil!;
    final end = until.isBefore(to) ? until : to;
    if (!end.isAfter(start)) return Duration.zero;
    return wetBetween(type, start, end);
  }

  /// When its nectar's wet time ([nectarWet]) was last counted up to (a
  /// watering grown, or a pick), or null to count from when it grew up
  /// ([grownAt]).
  final DateTime? nectarAt;

  /// Wet time toward its next drop of nectar as of [nectarAt].
  final Duration nectarWet;

  /// When it's tidy from: the start of the day after it was last trimmed
  /// all the way ([tidied]), or (kept once watered grown) when it grew up;
  /// null to work it out ([grownAt]). Its overgrowth dries out a while
  /// after (`Overgrowing.overgrowthAt`), so once a day at most.
  final DateTime? tidyAt;

  /// The pieces of its overgrowth sawn off so far this time, by index
  /// (`Overgrowing.trimmed`); none once it's tidy again.
  final Set<int> snipped;

  /// When its wet growth reached its last stage, or null if it hasn't (as
  /// of its last watering's step). One saved grown before it was ever
  /// watered grown counts from its last watering, or its planting.
  DateTime? grownAt(PlantType type) {
    if (isSeed) return null;
    final full = type.growthTo(type.stages.length - 1);
    if (growth >= full) return wateredAt ?? plantedAt;
    final at = wateredAt;
    if (at == null || type.stepEnd(growth) < full) return null;
    return at.add(full - growth);
  }

  /// It trimmed all the way at [now]: nothing of its overgrowth left, and
  /// tidy from the start of the next day ([nextDayAfter]), so it dries out
  /// again once a day at most.
  Plant tidied(DateTime now) => Plant(
    type,
    plot: plot,
    stage: stage,
    plantedAt: plantedAt,
    color: color,
    growth: growth,
    wateredAt: wateredAt,
    bites: bites,
    bitesAt: bitesAt,
    regrowth: regrowth,
    sowing: sowing,
    seen: seen,
    tidyAt: nextDayAfter(now),
    nectarAt: nectarAt,
    nectarWet: nectarWet,
    mistedAt: mistedAt,
  );

  /// The local midnight after [at], in UTC.
  static DateTime nextDayAfter(DateTime at) {
    final local = at.toLocal();
    return DateTime(local.year, local.month, local.day + 1).toUtc();
  }

  /// It with [pieces] of its overgrowth sawn off, tidy since [tidyAt].
  Plant withSnipped(Set<int> pieces, {DateTime? tidyAt}) => Plant(
    type,
    plot: plot,
    stage: stage,
    plantedAt: plantedAt,
    color: color,
    growth: growth,
    wateredAt: wateredAt,
    bites: bites,
    bitesAt: bitesAt,
    regrowth: regrowth,
    sowing: sowing,
    seen: seen,
    tidyAt: tidyAt ?? this.tidyAt,
    snipped: pieces,
    nectarAt: nectarAt,
    nectarWet: nectarWet,
    mistedAt: mistedAt,
  );

  /// How much of its wet growth the player has seen it grow, or null for
  /// the start of its [stage]. Growth it did while the jar was closed is
  /// played when it next opens (`PlantSprite.growToward`), from here.
  final Duration? seen;

  /// How far its sowing has got (`Sowing`: the steps done, 0 to
  /// `Sowing.total`), or null once it has sprouted. A seed doesn't grow
  /// and isn't drawn; once patted down ([sown]) it wants water, and its
  /// first watering sprouts it ([watered]).
  final int? sowing;

  /// Whether it's still a seed in the ground (not yet sprouted).
  bool get isSeed => sowing != null;

  /// Whether it's a seed patted down and waiting for water.
  bool get sown => sowing != null && sowing! >= Sowing.total;

  /// It, a step further along its sowing (a seed not yet patted down).
  Plant sowStep() {
    assert(isSeed && !sown);
    return _with(wateredAt: wateredAt, sowing: sowing! + 1);
  }

  /// Index into [PlantType.colors]: the color the player picked (the
  /// first, as painted, until they do).
  final int color;

  /// The id of the plot it grows on (`TerrariumMap.bed`).
  final String plot;

  /// Index into [PlantType.stages]: the furthest it has grown. Saved, so a
  /// clock set backwards never shrinks it.
  final int stage;

  /// When it was planted, or null for one that never grows (the stress
  /// test's).
  final DateTime? plantedAt;

  /// Its wet growth up to its last watering ([wateredAt]), or all of it if
  /// it's never been watered.
  final Duration growth;

  /// When it was last watered, or null if never. The soil stays wet until
  /// that watering's growth is done ([PlantType.stepEnd] of [growth]), or
  /// for [PlantType.grownWetTime] if it was grown then ([wetUntil]).
  final DateTime? wateredAt;

  /// The bites out of it as of [bitesAt] (it may have grown some back
  /// since: [bittenAt]).
  final Bitten bites;

  /// When [bites] was last set (a bite, or a watering), or null if never.
  final DateTime? bitesAt;

  /// Wet time toward growing back its next bite, as of [bitesAt].
  final Duration regrowth;

  /// When its soil dries from its last watering, or null if it's never
  /// been watered. A watering while growing lasts its step's growth
  /// ([PlantType.stepEnd]); one when grown (its [growth] then, which it
  /// keeps, was all its stages'), [PlantType.grownWetTime].
  DateTime? wetUntil(PlantType type) {
    final at = wateredAt;
    if (at == null) return null;
    final grown = type.stageAt(growth) >= type.stages.length - 1;
    return at.add(grown ? type.grownWetTime : type.stepEnd(growth) - growth);
  }

  /// How long until it's all grown, or null if it is already or its last
  /// watering doesn't take it that far (it needs more).
  Duration? grownIn(PlantType type, DateTime now) {
    final grown = grownAt(type);
    return grown != null && grown.isAfter(now) ? grown.difference(now) : null;
  }

  /// How long its soil was wet between [from] and [to].
  Duration wetBetween(PlantType type, DateTime from, DateTime to) {
    final at = wateredAt, until = wetUntil(type);
    if (at == null || until == null) return Duration.zero;
    final start = at.isAfter(from) ? at : from;
    final end = until.isBefore(to) ? until : to;
    final wet = end.difference(start);
    return wet.isNegative ? Duration.zero : wet;
  }

  /// The bites out of it at [now]: [bites], less those its wet soil has
  /// grown back since [bitesAt] (one per [PlantBites.regrowTime], with
  /// [regrowth] toward the next) if its kind makes nectar; a kind making
  /// none grows them back only as it's watered ([watered]).
  Bitten bittenAt(PlantType type, DateTime now) => _regrown(type, now).bitten;

  ({Bitten bitten, Duration toward}) _regrown(PlantType type, DateTime now) {
    final b = type.bites;
    final at = bitesAt;
    // A kind making no nectar grows a bite back as it's watered
    // ([watered]), not over its wet soil.
    if (b == null || bites.total == 0 || at == null || type.nectar == null) {
      return (bitten: b == null ? Bitten.none : bites, toward: Duration.zero);
    }
    final wet = regrowth + wetBetween(type, at, now);
    final back = wet.inMicroseconds ~/ b.regrowTime.inMicroseconds;
    final bitten = bites.regrown(back);
    return (
      bitten: bitten,
      toward: bitten.total == 0
          ? Duration.zero
          : Duration(
              microseconds:
                  wet.inMicroseconds - back * b.regrowTime.inMicroseconds,
            ),
    );
  }

  /// How many bites it has left at [now] on [side], or in all with none
  /// given: none if it isn't grown or can't be eaten.
  int bitesLeft(PlantType type, DateTime now, [PlantSide? side]) {
    final b = type.bites;
    if (b == null || !type.edibleAt(stageAt(type, now))) return 0;
    final bitten = bittenAt(type, now);
    return side == null ? b.total - bitten.total : b.perSide - bitten.on(side);
  }

  /// It with a bite taken out of its [side] at [now] (it must have one
  /// left there: [bitesLeft]). What its wet soil had grown back by then is
  /// kept.
  Plant eaten(PlantType type, DateTime now, PlantSide side) {
    assert(bitesLeft(type, now, side) > 0);
    final r = _regrown(type, now);
    return _with(
      sowing: sowing,
      wateredAt: wateredAt,
      bites: r.bitten.plus(side),
      bitesAt: now,
      regrowth: r.toward,
    );
  }

  /// Its wet growth at [now]: [growth], plus however much of its last
  /// watering's step has grown since [wateredAt] (none for a clock set
  /// before it).
  Duration growthAt(PlantType type, DateTime now) {
    final at = wateredAt;
    if (at == null) return growth;
    final since = now.difference(at);
    if (since <= Duration.zero) return growth;
    final step = type.stepEnd(growth) - growth;
    return growth + (since < step ? since : step);
  }

  /// How long until its soil is dry at [now], or null if it's dry.
  Duration? dryIn(PlantType type, DateTime now) {
    final at = wateredAt, until = wetUntil(type);
    if (at == null || until == null) return null;
    // A clock set before the watering: the whole of it is still to come.
    final left = until.difference(now.isBefore(at) ? at : now);
    return left > Duration.zero ? left : null;
  }

  /// Whether it can be watered at [now]: its soil is dry, and it isn't
  /// grown yet, has bites to grow back or is making nectar ([wantsNectar]).
  /// A grown plant holding a drop of nectar needs no more till it's
  /// picked.
  bool canWater(PlantType type, DateTime now) => isSeed
      ? sown
      : dryIn(type, now) == null &&
            (stageAt(type, now) < type.stages.length - 1 ||
                needsRegrowing(type, now) ||
                wantsNectar(type, now));

  /// Whether it wants water at [now] only to grow or to grow its bites
  /// back, not for nectar ([canWater] less [wantsNectar]).
  bool needsGrowing(PlantType type, DateTime now) =>
      !isSeed &&
      dryIn(type, now) == null &&
      (stageAt(type, now) < type.stages.length - 1 ||
          needsRegrowing(type, now));

  /// When its nectar counts from: [nectarAt], or when it grew up.
  DateTime? _nectarSince(PlantType type) => nectarAt ?? grownAt(type);

  /// Wet time while misted ([wetMistedBetween]) toward its next drop at
  /// [now], up to a whole drop's ([PlantNectar.refillTime]), or null if
  /// it makes none: its kind makes none, or it isn't grown (a seed, or
  /// one that never grows).
  Duration? nectarWetAt(PlantType type, DateTime now) {
    final n = type.nectar;
    if (n == null || isSeed) return null;
    if (stageAt(type, now) < type.stages.length - 1) return null;
    final since = _nectarSince(type);
    if (since == null) return null;
    final wet = nectarWet + wetMistedBetween(type, since, now);
    return wet > n.refillTime ? n.refillTime : wet;
  }

  /// Whether a drop of nectar is ready to pick at [now].
  bool nectarReady(PlantType type, DateTime now) {
    final wet = nectarWetAt(type, now);
    return wet != null && wet >= type.nectar!.refillTime;
  }

  /// Whether it's making nectar at [now] and has no drop ready: misted,
  /// wet soil fills one, so it wants water while it's dry. Unmisted, it
  /// wants misting first ([wantsMisting]), not water.
  bool wantsNectar(PlantType type, DateTime now) =>
      isMisted(now) &&
      nectarWetAt(type, now) != null &&
      !nectarReady(type, now);

  /// Wet time still to go till its next drop at [now], or null if it
  /// isn't making nectar now ([wantsNectar]: unmisted, or one's ready).
  Duration? nectarIn(PlantType type, DateTime now) {
    final wet = nectarWetAt(type, now);
    if (wet == null || !wantsNectar(type, now)) return null;
    return type.nectar!.refillTime - wet;
  }

  /// It, with its drop of nectar picked at [now] (it must have one:
  /// [nectarReady]): the next starts filling from then.
  Plant picked(PlantType type, DateTime now) {
    assert(nectarReady(type, now));
    return _with(
      sowing: sowing,
      wateredAt: wateredAt,
      nectarAt: now,
      nectarWet: Duration.zero,
    );
  }

  /// Whether it's grown and has bites out of it at [now] to grow back.
  bool needsRegrowing(PlantType type, DateTime now) =>
      type.edibleAt(stageAt(type, now)) && bittenAt(type, now).total > 0;

  /// It, watered at [now]: what it grew from its last watering is kept and
  /// a new step starts; so are the bites it had grown back. Grown and
  /// nibbled, a kind making no nectar grows one back at once. A seed patted
  /// down sprouts, and this is its first watering.
  Plant watered(PlantType type, DateTime now) {
    final r = _regrown(type, now);
    // Grown and nibbled, a watering of a kind making no nectar grows one
    // bite back at once.
    final regrowsNow =
        type.bites != null &&
        type.nectar == null &&
        type.edibleAt(stageAt(type, now));
    final bitten = regrowsNow && r.bitten.total > 0
        ? r.bitten.regrown(1)
        : r.bitten;
    // The nectar its last watering's wet soil made, kept: wet time counts
    // only from the last watering on.
    final nectar = nectarWetAt(type, now);
    return _with(
      nectarAt: nectar == null ? null : now,
      nectarWet: nectar,
      // When it grew up, kept, so watering it grown doesn't reset its
      // overgrowth.
      tidyAt: tidyAt ?? grownAt(type),
      sowing: null,
      growth: growthAt(type, now),
      wateredAt: now,
      bites: bitten,
      bitesAt: bitten.total == 0 ? null : now,
      regrowth: regrowsNow ? Duration.zero : r.toward,
    );
  }

  /// Which watering of its stage's [PlantType.wateringsAt] the next one is
  /// (from 1), at [now].
  int wateringNumber(PlantType type, DateTime now) {
    final g = growthAt(type, now);
    final stage = type.stageAt(g);
    final steps = type.wateringsAt(stage);
    if (steps == 0) return 0;
    final start = type.growthTo(stage);
    final total = type.growthTo(stage + 1) - start;
    return math.min(
      steps,
      (g - start).inMicroseconds * steps ~/ total.inMicroseconds + 1,
    );
  }

  /// Its waterings toward its next stage at [now]: how many of its
  /// stage's [PlantType.wateringsAt] are done, and how far the one soaking
  /// in now has grown (0 to 1; 0 when its soil is dry). Null once grown.
  ({int done, int needed, double current})? wateringSteps(
    PlantType type,
    DateTime now,
  ) {
    final stage = stageAt(type, now);
    final needed = type.wateringsAt(stage);
    if (needed == 0) return null;
    final start = type.growthTo(stage);
    final total = type.growthTo(stage + 1) - start;
    final into = growthAt(type, now) - start;
    final steps = into.inMicroseconds * needed / total.inMicroseconds;
    final done = steps.floor().clamp(0, needed);
    return (
      done: done,
      needed: needed,
      current: dryIn(type, now) == null
          ? 0.0
          : (steps - done).clamp(0.0, 1.0).toDouble(),
    );
  }

  /// Its stage at [now]: from its wet growth ([growthAt],
  /// [PlantType.stageAt]), but never less than it has already grown
  /// ([stage]). A plant only ever grows.
  int stageAt(PlantType type, DateTime now) {
    final last = type.stages.length - 1;
    return math.max(stage.clamp(0, last), type.stageAt(growthAt(type, now)));
  }

  /// How far grown the player has seen it, in stages
  /// ([PlantType.positionOf]): at least the start of its [stage], and
  /// before the next.
  double seenPosition(PlantType type) {
    final last = type.stages.length - 1;
    final at = stage.clamp(0, last);
    final seen = this.seen;
    if (seen == null || at == last) return at.toDouble();
    final p = type.positionOf(seen);
    final most = at == last - 1 ? at + PlantType.nearlyGrown : at + 1 - 1e-9;
    return p < at ? at.toDouble() : math.min(p, most);
  }

  /// How far grown it's drawn at [now], in stages ([PlantType.positionOf]
  /// of [growthAt], as [PlantType.drawnAt] shows it), never less than its
  /// [stage].
  double positionAt(PlantType type, DateTime now) => math.max(
    stage.clamp(0, type.stages.length - 1).toDouble(),
    type.drawnAt(type.positionOf(growthAt(type, now))),
  );

  /// How far grown it's drawn just after a watering ([watered]), in
  /// stages: where that watering's growth ends ([PlantType.stepEnd]), so
  /// the player sees it grow at once, as in v1; but short of its next
  /// stage, which it's drawn reaching (with its pop) only once it has, and
  /// well short of its last ([PlantType.drawnAt]).
  double wateredPosition(PlantType type) {
    final stage = type.stageAt(growth);
    final end = type.positionOf(type.stepEnd(growth));
    if (stage >= type.stages.length - 1) return end;
    return type.drawnAt(math.min(end, stage + 1 - 1e-6));
  }

  Plant copyWith({
    String? plot,
    int? stage,
    int? color,
    Duration? growth,
    Bitten? bites,
    Duration? seen,
  }) => _with(
    seen: seen,
    sowing: sowing,
    plot: plot,
    stage: stage,
    color: color,
    growth: growth,
    wateredAt: wateredAt,
    bites: bites,
    bitesAt: bitesAt,
    regrowth: regrowth,
  );

  Plant _with({
    String? plot,
    int? stage,
    int? color,
    Duration? growth,
    required DateTime? wateredAt,
    Bitten? bites,
    DateTime? bitesAt,
    Duration? regrowth,
    required int? sowing,
    Duration? seen,
    DateTime? tidyAt,
    DateTime? nectarAt,
    Duration? nectarWet,
    DateTime? mistedAt,
  }) => Plant(
    type,
    plot: plot ?? this.plot,
    stage: stage ?? this.stage,
    plantedAt: plantedAt,
    color: color ?? this.color,
    growth: growth ?? this.growth,
    wateredAt: wateredAt,
    bites: bites ?? this.bites,
    bitesAt: bitesAt ?? (bites == null ? this.bitesAt : null),
    regrowth: regrowth ?? this.regrowth,
    sowing: sowing,
    seen: seen ?? this.seen,
    tidyAt: tidyAt ?? this.tidyAt,
    snipped: snipped,
    nectarAt: nectarAt ?? this.nectarAt,
    nectarWet: nectarWet ?? this.nectarWet,
    mistedAt: mistedAt ?? this.mistedAt,
  );
}

/// A manifest's `price`: a whole number of dewdrops, or null if it isn't
/// sold (none, or one that isn't a whole number at least 0).
int? _priceOf(Object? price) => switch (price) {
  final int p when p >= 0 => p,
  null => null,
  _ => throw FormatException('price must be a whole number of dew: $price'),
};
