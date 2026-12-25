import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame/components.dart';

import '../art/terrarium_art.dart';
import 'depth.dart';
import 'terrarium_game.dart';

/// One frame of Scout's visit ([ScoutTrack.frames]).
class ScoutFrame {
  const ScoutFrame({
    required this.cell,
    required this.at,
    required this.size,
    required this.tilt,
    required this.stretch,
    required this.moved,
    required this.ground,
    required this.egg,
  });

  /// Which picture of the sheet she is.
  final int cell;

  /// Her middle, in art pixels, before the game's move ([moved]).
  final ui.Offset at;

  /// Her size: 1 in the room, small far out past the window.
  final double size;

  /// Her tilt in degrees, nose up; 0 where it's drawn into her picture.
  final double tilt;

  /// Her stretch along her way (minus: squashed).
  final double stretch;

  /// How much of the game's move to the egg's free spot she takes: 0 on
  /// the sill, 1 on the moss.
  final double moved;

  /// The art row her shadow falls on, before the move.
  final double ground;

  /// The egg's foot while it's out of her basket and not yet at rest.
  final ui.Offset? egg;
}

/// Scout's visit as the art pipeline baked it (`assets/scout/visit.json`,
/// `art/pipeline/build_scout_visit.py`): where she is, how big and which
/// picture, frame by frame, and the seconds things happen at.
class ScoutTrack {
  ScoutTrack({
    required this.fps,
    required this.cell,
    required this.anchor,
    required this.columns,
    required this.feet,
    required this.rest,
    required this.events,
    required this.frames,
  });

  factory ScoutTrack.fromJson(String source) {
    final json = jsonDecode(source) as Map<String, dynamic>;
    double n(Object? v) => (v as num).toDouble();
    ui.Offset pair(Object? v) {
      final l = v as List;
      return ui.Offset(n(l[0]), n(l[1]));
    }

    return ScoutTrack(
      fps: n(json['fps']),
      cell: pair(json['cell']),
      anchor: pair(json['anchor']),
      columns: json['columns'] as int,
      feet: n(json['feet']),
      rest: pair(json['rest']),
      events: {
        for (final e in (json['events'] as Map<String, dynamic>).entries)
          e.key: n(e.value),
      },
      frames: [
        for (final f in (json['frames'] as List).cast<List>())
          ScoutFrame(
            cell: f[0] as int,
            at: ui.Offset(n(f[1]), n(f[2])),
            size: n(f[3]),
            tilt: n(f[4]),
            stretch: n(f[5]),
            moved: n(f[6]),
            ground: n(f[7]),
            egg: f[8] == null ? null : ui.Offset(n(f[8]), n(f[9])),
          ),
      ],
    );
  }

  static const file = 'assets/scout/visit.json';
  static const sheetFile = 'visitors/scout_visit.png';

  final double fps;

  /// A picture's size on the sheet, and her middle in it.
  final ui.Offset cell;
  final ui.Offset anchor;
  final int columns;

  /// How far under her middle her dragonfly's feet are.
  final double feet;

  /// Where the egg comes to rest, before the game's move.
  final ui.Offset rest;

  /// The seconds things happen at: `seen` (near enough to make out),
  /// `sill` (her feet touch it), `hop` (she springs off it), `moss` (she
  /// touches it), `pop` (the egg hops from her basket), `catch`, `rest`
  /// (the egg is down), `lift` (she springs up), `wave`, `gone`.
  final Map<String, double> events;
  final List<ScoutFrame> frames;

  double get length => frames.length / fps;
}

/// Scout bringing an egg, played in the jar (`docs/features/critters.md`,
/// **Scout's visit**): she comes in over the hills through the window,
/// lands on the sill, flutters down to the moss, her dragonfly bumps the
/// egg out of the basket and she catches it, shows it and sets it down,
/// waves, and flies off. Her pictures and where she is are baked
/// ([ScoutTrack]); this plays them: her place eased between the track's
/// frames so she glides, her picture stepping at the track's own pace.
///
/// Out past the window (smaller than [inside]) she's drawn only in its
/// opening, behind its frame, hazed toward the sky; in the room she's
/// sorted by her feet with what stands on the ground. [move] is added to
/// the part of her visit that's on the moss, so the egg comes to rest on
/// the free spot the game picked. [onEvent] is called with each of
/// [ScoutTrack.events] as its second passes. The egg in the air and in
/// her hand is [egg] (the kind's own first picture, [eggSize] big, its
/// foot at [eggFoot]); once it's down it stays drawn until the game has
/// put the real one there ([eggArrived]).
class ScoutVisit extends Component with HasGameReference<TerrariumGame> {
  ScoutVisit({
    required this.track,
    required this.sheet,
    required this.egg,
    required this.eggSize,
    required this.eggFoot,
    required this.move,
    this.onEvent,
  });

  final ScoutTrack track;
  final ui.Image sheet;
  final ui.Image egg;
  final ui.Size eggSize;
  final ui.Offset eggFoot;
  final ui.Offset move;
  final void Function(String event)? onEvent;

  /// The size she's in the room from: smaller, she's out past the glass.
  static const inside = 0.9;

  /// Dust under her as her feet touch or push off: its seconds, and the
  /// events it's kicked up at.
  static const dustFor = 0.5;
  static const dustAt = ['sill', 'moss', 'lift'];

  /// Seconds into the visit.
  double time = 0;

  /// Set once the real egg is in the jar where this one came to rest.
  bool eggArrived = false;

  final _fired = <String>{};

  ScoutFrame get _frame =>
      track.frames[(time * track.fps).floor().clamp(
        0,
        track.frames.length - 1,
      )];

  /// Her middle now, in art pixels, eased between the track's frames.
  ({ui.Offset at, double size, double raw, double tilt, double stretch})
  get _placed {
    final exact = time * track.fps;
    final i = exact.floor().clamp(0, track.frames.length - 1);
    final a = track.frames[i];
    final b = track.frames[math.min(i + 1, track.frames.length - 1)];
    final k = (exact - i).clamp(0.0, 1.0);
    ui.Offset where(ScoutFrame f) => f.at + move * f.moved;
    final size = a.size + (b.size - a.size) * k;
    return (
      at: ui.Offset.lerp(where(a), where(b), k)!,
      size: size,
      raw: size,
      // A tilt drawn into one picture and not the next can't be eased.
      tilt: a.tilt == 0 || b.tilt == 0
          ? a.tilt
          : a.tilt + (b.tilt - a.tilt) * k,
      stretch: a.stretch + (b.stretch - a.stretch) * k,
    );
  }

  /// Where she is now (her middle), for a bug to look at.
  ui.Offset get at => _placed.at;

  /// Whether she's in the room (not still out past the window).
  bool get inRoom => _placed.raw >= inside;

  /// Where the egg comes to rest: the track's spot, moved.
  ui.Offset get restAt => track.rest + move;

  bool get done => time >= track.length;

  @override
  void update(double dt) {
    time += dt;
    for (final e in track.events.entries) {
      if (time >= e.value && _fired.add(e.key)) onEvent?.call(e.key);
    }
    final p = _placed;
    priority = p.raw < inside
        ? Depth.outside
        : Depth.of(p.at.dy + track.feet * p.size);
    if (done) removeFromParent();
  }

  static final _smooth = ui.Paint()..filterQuality = ui.FilterQuality.medium;

  @override
  void render(ui.Canvas canvas) {
    final f = _frame;
    final p = _placed;
    final out = p.raw < inside;
    final ground = f.ground + (f.moved > 0 ? move.dy : 0);
    if (!out) _renderShadow(canvas, p, ground);

    canvas.save();
    if (out) canvas.clipRect(TerrariumArt.windowPanes.first);
    canvas.translate(p.at.dx, p.at.dy);
    if (p.tilt != 0) canvas.rotate(-p.tilt * math.pi / 180);
    canvas.scale(p.size * (1 + p.stretch), p.size * (1 - p.stretch));
    final src = ui.Rect.fromLTWH(
      (f.cell % track.columns) * track.cell.dx,
      (f.cell ~/ track.columns) * track.cell.dy,
      track.cell.dx,
      track.cell.dy,
    );
    final dst = ui.Rect.fromLTWH(
      -track.anchor.dx,
      -track.anchor.dy,
      track.cell.dx,
      track.cell.dy,
    );
    // Full size she's crisp pixels; shrunk, far off, she's scaled
    // smoothly so she stays readable, and hazed toward the sky.
    final near = ((p.raw - 0.05) / 0.4).clamp(0.0, 1.0);
    final haze = 0.59 * (1 - near * near * (3 - 2 * near));
    final paint = p.size >= 0.995 ? TerrariumGame.crisp : _smooth;

    if (haze > 0.004) {
      canvas.saveLayer(dst, ui.Paint());
      canvas.drawImageRect(sheet, src, dst, paint);
      canvas.drawRect(
        dst,
        ui.Paint()
          ..color = ui.Color.fromRGBO(150, 200, 235, haze)
          ..blendMode = ui.BlendMode.srcATop,
      );
      canvas.restore();
    } else {
      canvas.drawImageRect(sheet, src, dst, paint);
    }
    canvas.restore();

    _renderEgg(canvas, f);
    _renderDust(canvas, p.at.translate(0, track.feet * p.size));
  }

  void _renderShadow(
    ui.Canvas canvas,
    ({ui.Offset at, double size, double raw, double tilt, double stretch}) p,
    double ground,
  ) {
    if (p.raw < 0.85) return;
    final at = p.at;
    final height = math.max(0.0, ground - track.feet * p.size - at.dy);
    final k = 1 - math.min(1.0, height / 70);
    if (k <= 0) return;
    final half = 25 + 11 * (1 - k);
    const thick = 3.0;
    canvas.drawOval(
      ui.Rect.fromLTRB(
        at.dx - half - 4,
        ground - thick,
        at.dx + half - 4,
        ground + thick,
      ),
      ui.Paint()..color = ui.Color.fromRGBO(30, 40, 20, 0.43 * k),
    );
  }

  void _renderEgg(ui.Canvas canvas, ScoutFrame f) {
    final rested = time >= (track.events['rest'] ?? double.infinity);
    final foot = f.egg != null
        ? f.egg! + move * f.moved
        : rested && !eggArrived
        ? restAt
        : null;
    if (foot == null) return;
    canvas.drawImageRect(
      egg,
      ui.Rect.fromLTWH(0, 0, eggSize.width, eggSize.height),
      ui.Rect.fromLTWH(
        (foot.dx - eggFoot.dx).roundToDouble(),
        (foot.dy - eggFoot.dy).roundToDouble(),
        eggSize.width,
        eggSize.height,
      ),
      TerrariumGame.crisp,
    );
  }

  /// Dust about her feet, at [at].
  void _renderDust(ui.Canvas canvas, ui.Offset at) {
    for (final name in dustAt) {
      final since = time - (track.events[name] ?? double.infinity);
      if (since < 0 || since >= dustFor) continue;
      final k = since / dustFor;
      final floor = at.dy;
      final paint = ui.Paint()..color = const ui.Color(0xFFFAF0D2);
      for (var i = 0; i < 8; i++) {
        final dx = (i - 3.5) * (4 + 10 * k) - 4;
        final dy = -6 * math.sin(math.pi * k) * (1 - (i - 3.5).abs() / 5);
        canvas.drawRect(
          ui.Rect.fromLTWH(
            TerrariumArt.snapCoarse(at.dx + dx),
            TerrariumArt.snapCoarse(floor + dy),
            TerrariumArt.coarse.toDouble(),
            TerrariumArt.coarse.toDouble(),
          ),
          paint,
        );
      }
    }
  }
}
