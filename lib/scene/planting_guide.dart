import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame/components.dart';

import '../art/palette.dart';
import '../art/terrarium_art.dart';
import '../world/moss_bed.dart';
import 'depth.dart';
import 'terrarium_game.dart';

/// What a tap while planting did (`TerrariumGame.plantingTapAt`).
enum PlantingTapKind {
  /// It picked an open plot: the plant shows grown there.
  picked,

  /// It planted on the picked plot.
  planted,

  /// The plot it landed on won't do: [PlantingTap.why] says why.
  refused,

  /// It landed away from every plot.
  missed,
}

/// What a tap while planting did, and why not when it was refused.
class PlantingTap {
  const PlantingTap.picked() : kind = PlantingTapKind.picked, why = null;
  const PlantingTap.planted() : kind = PlantingTapKind.planted, why = null;
  const PlantingTap.missed() : kind = PlantingTapKind.missed, why = null;
  const PlantingTap.no(String this.why) : kind = PlantingTapKind.refused;

  final PlantingTapKind kind;

  /// A few words for the player when it was refused.
  final String? why;
}

/// While planting, every plot of the moss bed drawn as the soil patch a
/// [type] of plant would be planted in, over the ground and under the
/// light, on whole art pixels: an open plot it fits as a pale oval with a
/// rim, glowing softly in and out ([pulse]; still with Reduce Motion), one
/// too low for it or where it would hide a neighbor or be hidden by one
/// ([PlotLook.tooTall], `MossBed.crowding`) as a faint rim, so it's plain
/// why it's left out, one on a terrace not open yet ([PlotLook.locked],
/// `Terraces`) as a fainter dashed rim, and a taken one not at all. The [picked] plot is drawn
/// brightest, with the plant grown standing on it, pale and see-through
/// (a ghost), so it's plain what will grow where before it's planted. The
/// ghost glows in and out with the open plots, a little paler and more
/// solid at the top of each glow, so it reads as part of the guide, not a
/// plant already there.
class PlantingGuide extends Component with HasGameReference<TerrariumGame> {
  PlantingGuide(this.type, {this.from, String? ghost})
    : _ghostSprite = ghost ?? type.ghostSprite,
      super(priority: Depth.guide);

  final Placeable type;

  /// The plot of the plant being moved (`TerrariumGame.startMoving`), or
  /// null while planting: it counts as open, so it can be put back.
  final String? from;

  /// The image whose first [Placeable.size] the ghost is drawn from: the
  /// grown look while planting, the plant as it is while moving it.
  final String _ghostSprite;

  /// The plot picked to plant on, or null before one is.
  String? picked;

  /// Seconds for one glow in and out.
  static const pulse = 1.6;

  /// How opaque an open plot's oval and rim are, faintest to brightest.
  static const faint = 0.45, bright = 0.85;

  /// How opaque the rim of a plot too low for [type] is.
  static const tooTallRim = 0.3;

  /// How opaque the dashed rim of a plot on a closed terrace is: plain
  /// enough to see there's room coming, the dashes saying not yet.
  static const lockedRim = 0.55;

  /// How opaque the ghost of the grown plant on the [picked] plot is, and
  /// how far its colors are mixed toward [ghostTint], at the bottom of a
  /// glow and at its top (held there with Reduce Motion, like the plots).
  static const ghostFaint = (opacity: 0.55, mix: 0.45);
  static const ghostBright = (opacity: 0.8, mix: 0.62);
  static const ghostTint = Palette.cream3;

  double _time = 0;
  ui.Image? _ghost;

  @override
  Future<void> onLoad() async {
    if (_ghostSprite.isEmpty) return;
    _ghost = await game.images.load(_ghostSprite);
  }

  /// How each plot of the bed looks now, by id, in the bed's order.
  Map<String, PlotLook> get looks {
    final bed = game.map.bed;
    final own = switch (from) {
      final from? => bed.plotsFor(type, from),
      null => const <String>[],
    };
    final taken = {...game.takenPlots}..removeAll(own);
    final growing = {...game.growingPlots}
      ..removeWhere((id, _) => own.contains(id));
    final wall = _wide;
    final each = {
      for (final p in bed.plots)
        p.id: bed.plotsFor(type, p.id).any(taken.contains)
            ? PlotLook.taken
            : wall && p.wallNext == null
            ? PlotLook.offWall
            : bed.terraceNeeded(type, p) >= game.openTerraces && p.id != from
            ? PlotLook.locked
            : type.height > p.maxHeight ||
                  bed.crowding(type, p.id, growing) != null
            ? PlotLook.tooTall
            : p.id == picked
            ? PlotLook.picked
            : PlotLook.open,
    };
    if (!wall) return each;
    // A plot can be in two pairs: it shows the best it's good for.
    const best = [
      PlotLook.picked,
      PlotLook.open,
      PlotLook.tooTall,
      PlotLook.locked,
    ];
    return {
      for (final p in bed.plots)
        p.id: taken.contains(p.id)
            ? PlotLook.taken
            : best.firstWhere(
                (look) => bed.plots.any(
                  (q) =>
                      q.wallNext != null &&
                      each[q.id] == look &&
                      bed.plotsFor(type, q.id).contains(p.id),
                ),
                orElse: () => PlotLook.offWall,
              ),
    };
  }

  /// The top-left of the soil patch on the plot called [plot], on the
  /// coarse grid the guide is drawn on ([TerrariumArt.coarse]).
  ui.Offset patchAt(String plot) =>
      _snap(game.map.bed.siteOf(type, plot) - type.patchFoot);

  static ui.Offset _snap(ui.Offset f) {
    return ui.Offset(
      TerrariumArt.snapCoarse(f.dx),
      TerrariumArt.snapCoarse(f.dy),
    );
  }

  /// Where the grown plant stands on the plot called [plot]: its canvas.
  ui.Rect ghostRect(String plot) {
    final f = game.map.bed.siteOf(type, plot) - type.foot;
    return ui.Rect.fromLTWH(
      f.dx.roundToDouble(),
      f.dy.roundToDouble(),
      type.size.width,
      type.size.height,
    );
  }

  /// How far into a glow the guide is now, 0 at its faintest and 1 at its
  /// brightest; 1 with Reduce Motion.
  double get glow {
    if (game.reduceMotion) return 1;
    return (1 - math.cos(2 * math.pi * _time / pulse)) / 2;
  }

  /// How opaque the open plots are now.
  double get opacity => faint + (bright - faint) * glow;

  /// How opaque the ghost is now, and how far toward [ghostTint].
  ({double opacity, double mix}) get ghost {
    final k = glow;
    double at(double a, double b) => a + (b - a) * k;
    return (
      opacity: at(ghostFaint.opacity, ghostBright.opacity),
      mix: at(ghostFaint.mix, ghostBright.mix),
    );
  }

  /// The soil patch's oval, as the coarse pixels inside it and the rim of
  /// coarse pixels just outside them (as the guide was drawn before the art
  /// went fine), from its top-left, in coarse pixels.
  late final _oval = _ovalOf(type.patchSize);

  /// One plot's oval, for a [type] that takes two: each plot it could go
  /// on shows as its own, the picked two as one wide one ([_oval]).
  late final _plotOval = _ovalOf(_plotPatch);
  static const _plotPatch = ui.Size(MossBed.plotWidth, 14);

  static (List<ui.Offset>, List<ui.Offset>) _ovalOf(ui.Size size) {
    const c = TerrariumArt.coarse;
    final w = (size.width / c).round(), h = (size.height / c).round();
    bool inside(int x, int y) {
      if (x < 0 || y < 0 || x >= w || y >= h) return false;
      final dx = (x + 0.5 - w / 2) / (w / 2), dy = (y + 0.5 - h / 2) / (h / 2);
      return dx * dx + dy * dy <= 1;
    }

    final fill = <ui.Offset>[], rim = <ui.Offset>[];
    for (var y = -1; y <= h; y++) {
      for (var x = -1; x <= w; x++) {
        if (inside(x, y)) {
          fill.add(ui.Offset(x.toDouble(), y.toDouble()));
        } else if (inside(x - 1, y) ||
            inside(x + 1, y) ||
            inside(x, y - 1) ||
            inside(x, y + 1)) {
          rim.add(ui.Offset(x.toDouble(), y.toDouble()));
        }
      }
    }
    return (fill, rim);
  }

  /// Every other pixel of the oval's rim, a dashed outline.
  late final List<ui.Offset> _dashed = [
    for (final p in (_wide ? _plotOval : _oval).$2)
      if ((p.dx + p.dy).round().isEven) p,
  ];

  /// Whether [type] takes two plots (`MossBed.plotsFor`).
  bool get _wide => switch (type) {
    final WallBound w => w.againstWall,
    _ => false,
  };

  @override
  void update(double dt) => _time += dt;

  @override
  void render(ui.Canvas canvas) {
    final (fill, rim) = _wide ? _plotOval : _oval;
    void dots(ui.Offset at, List<ui.Offset> pixels, ui.Color color) {
      final paint = ui.Paint()
        ..isAntiAlias = false
        ..color = color;
      const c = TerrariumArt.coarse * 1.0;
      for (final p in pixels) {
        canvas.drawRect(
          ui.Rect.fromLTWH(at.dx + p.dx * c, at.dy + p.dy * c, c, c),
          paint,
        );
      }
    }

    final a = opacity;
    for (final MapEntry(key: id, value: look) in looks.entries) {
      final at = _wide
          ? _snap(game.map.bed.plot(id).patch.topLeft)
          : patchAt(id);
      switch (look) {
        case PlotLook.taken || PlotLook.offWall:
          break;
        case PlotLook.tooTall:
          dots(at, rim, Palette.cream2.withValues(alpha: tooTallRim));
        case PlotLook.locked:
          dots(at, _dashed, Palette.cream3.withValues(alpha: lockedRim));
        case PlotLook.open:
          dots(at, fill, Palette.cream2.withValues(alpha: a * 0.45));
          dots(at, rim, Palette.cream3.withValues(alpha: a));
        case PlotLook.picked:
          // The one oval over both plots, once, below.
          if (_wide) break;
          dots(at, fill, Palette.cream1.withValues(alpha: 0.6));
          dots(at, rim, Palette.cream3);
      }
    }
    if (picked case final pick? when _wide) {
      final (fill, rim) = _oval;
      final at = patchAt(pick);
      dots(at, fill, Palette.cream1.withValues(alpha: 0.6));
      dots(at, rim, Palette.cream3);
    }
    if (picked case final pick?) renderPick(canvas, pick);
  }

  /// Draws what goes on the [picked] plot: the plant's ghost.
  void renderPick(ui.Canvas canvas, String plot) {
    if (_ghost case final ghost?) _renderGhost(canvas, ghost, plot);
  }

  void _renderGhost(ui.Canvas canvas, ui.Image sprite, String plot) {
    final r = ghostRect(plot);
    final t = ghostTint;
    final (:opacity, mix: k) = ghost;
    final paint = ui.Paint()
      ..filterQuality = ui.FilterQuality.none
      ..colorFilter = ui.ColorFilter.matrix([
        1 - k, 0, 0, 0, k * t.r * 255, //
        0, 1 - k, 0, 0, k * t.g * 255,
        0, 0, 1 - k, 0, k * t.b * 255,
        0, 0, 0, opacity, 0,
      ]);
    canvas.drawImageRect(sprite, ui.Offset.zero & type.size, r, paint);
  }
}

/// How the planting guide draws a plot.
enum PlotLook {
  /// Open, and the plant fits.
  open,

  /// Open, but too low for the plant, or it would hide a neighbor or be
  /// hidden by one (`MossBed.crowding`).
  tooTall,

  /// Picked to plant on.
  picked,

  /// On a terrace that isn't open yet (`Terraces`): a faint dashed rim.
  locked,

  /// A plant grows on it.
  taken,

  /// Not one of two open plots against a wall, for a thing that goes only
  /// there (`WallBound`, the waterfall): not shown, so only those are.
  offWall,
}
