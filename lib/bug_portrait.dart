import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'art/bug_closeups.dart';
import 'art/palette.dart';
import 'pixel_glyph.dart';
import 'pixel_sprite.dart';
import 'portrait_view.dart';
import 'world/critters.dart';

/// A bug up close, at the top of its card: standing on a rise of the jar's
/// own moss with the window's sea and lighthouse behind it, moving as they
/// do through the jar's window ([PortraitView]). It blinks, flicks an
/// antenna and beams now and then, specks drift in the sun, and
/// it gives a joy hop with hearts as the card opens and each time it's
/// tapped, all in its own many-framed sheet ([BugCloseup], posed by
/// `art/source/draw_ladybug_closeup.py`). Its breath isn't in the sheet:
/// the whole picture swells from its feet a physical pixel at a time
/// ([breathAt]), since a whole art pixel is a jerk this close. [asleep],
/// it breathes slow with its eyes shut and Zs float up. With Reduce Motion
/// it stands still, the view too, and just beams for a moment when tapped.
class BugPortrait extends StatefulWidget {
  const BugPortrait({
    required this.stage,
    this.asleep = false,
    this.zoom = 3,
    this.covered = 0,
    super.key,
  });

  final CritterStage stage;
  final bool asleep;

  /// About how many logical pixels each of the art's is.
  final double zoom;

  /// How much of its foot something else covers (the card's plaque), in
  /// logical pixels: the moss runs on under it.
  final double covered;

  /// The row [stage] stands on, in the art's pixels: room over it for a
  /// [hop], and never so near the top that the view's lost. The moss runs
  /// on [foreground] rows below.
  static int groundOf(CritterStage stage) =>
      math.max(62, stage.foot.dy.round() + hop + 1);
  static const foreground = 4;

  /// The light's loop, and its idle's: six breaths, or three asleep.
  static const loop = Duration(milliseconds: 14400);
  static const breaths = 6, napBreaths = 3;

  /// How much taller and wider a full breath makes it, as a share.
  static const breathTall = 0.035, breathWide = 0.018;

  /// How long a hop takes to let its breath out, in seconds.
  static const breathOut = 0.15;

  /// How full its breath is, 0 to 1, a [share] of the way through one: in
  /// a little quicker than out, with a rest between.
  static double breathAt(double share) {
    final u = share % 1;
    if (u < 0.42) return Curves.easeInOut.transform(u / 0.42);
    if (u < 0.5) return 1;
    if (u < 0.96) return 1 - Curves.easeInOut.transform((u - 0.5) / 0.46);
    return 0;
  }

  /// How long a joy hop takes, from standing to standing.
  static const cheer = Duration(milliseconds: 1300);

  /// How high a joy hop goes, in the art's pixels.
  static const hop = 5;

  /// When in its idle it beams, in seconds: how it answers a tap with
  /// Reduce Motion.
  static const beamAt = 11.6;

  /// The frame [move] shows [s] seconds in, round and round.
  static int frameAt(List<int> move, double s) =>
      move[(s * BugCloseup.fps + 1e-6).floor() % move.length];

  /// How high it is [s] seconds into a joy hop, in the art's pixels.
  static double liftAt(double s) {
    const from = BugCloseup.airFrom, to = BugCloseup.airTo;
    if (s <= from || s >= to) return 0;
    final t = (s - from) / (to - from);
    return hop * 4 * t * (1 - t);
  }

  @override
  State<BugPortrait> createState() => _BugPortraitState();
}

class _BugPortraitState extends State<BugPortrait>
    with TickerProviderStateMixin {
  late final _idle = AnimationController(
    vsync: this,
    duration: BugPortrait.loop,
  );
  late final _cheer = AnimationController(
    vsync: this,
    duration: BugPortrait.cheer,
    value: 1,
  );
  bool _still = false, _opened = false;

  /// The view behind it, once it's read, and how long it has been moving,
  /// in seconds: from anywhere in the hour, so each opening finds the
  /// clouds and the boat somewhere new.
  ViewArt? _view;
  bool _gone = false;
  final _viewFor = ValueNotifier(0.0);
  late final double _viewFrom =
      DateTime.now().millisecondsSinceEpoch % 3600000 / 1000;
  late final Ticker _viewClock = createTicker((elapsed) {
    _viewFor.value =
        _viewFrom + elapsed.inMicroseconds / Duration.microsecondsPerSecond;
  });

  /// Where in the light's loop its idle last began: a hop ends on the
  /// idle's first frame, so it carries on from there.
  double _idleFrom = 0;

  /// How full its breath was as its hop began: it lets it out as it
  /// crouches.
  double _held = 0;

  @override
  void initState() {
    super.initState();
    _cheer.addStatusListener((status) {
      if (status == AnimationStatus.completed) _idleFrom = _idle.value;
    });
    ViewArt.load().then((art) {
      if (_gone) {
        art?.dispose();
      } else if (art != null) {
        setState(() => _view = art);
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _still =
        MediaQuery.maybeReduceMotionOf(context) == true ||
        MediaQuery.maybeDisableAnimationsOf(context) == true;
    if (_still) {
      _idle
        ..stop()
        ..value = 0;
      _viewClock.stop();
    } else if (!_idle.isAnimating) {
      _idle.repeat();
      _viewClock.start();
    }
    if (!_opened) {
      _opened = true;
      if (!_still && !widget.asleep) _cheer.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _gone = true;
    _viewClock.dispose();
    _viewFor.dispose();
    _view?.dispose();
    _idle.dispose();
    _cheer.dispose();
    super.dispose();
  }

  void _tapped() {
    if (widget.asleep) return;
    HapticFeedback.lightImpact();
    // Up in the air it finishes its hop, rather than snapping down.
    if (!_still && _cheer.isAnimating && _cheerFor < BugCloseup.airTo) return;
    _held = _breath;
    _cheer.forward(from: 0);
  }

  /// How full its breath is, 0 to 1.
  double get _breath {
    if (_still) return 0;
    if (widget.asleep) {
      return BugPortrait.breathAt(_idle.value * BugPortrait.napBreaths);
    }
    if (_cheer.isAnimating) {
      return _held * math.max(0, 1 - _cheerFor / BugPortrait.breathOut);
    }
    return BugPortrait.breathAt(
      (_idle.value - _idleFrom) % 1 * BugPortrait.breaths,
    );
  }

  /// How far into a joy hop it is, in seconds.
  double get _cheerFor => _seconds(_cheer.value, BugPortrait.cheer);

  static double _seconds(double share, Duration of) =>
      share * of.inMicroseconds / Duration.microsecondsPerSecond;

  /// The frame it shows, and how high it is, in the art's pixels.
  (int, double) _pose(BugCloseup closeup) {
    if (widget.asleep) {
      final s = _seconds(_idle.value, BugPortrait.loop);
      return (BugPortrait.frameAt(closeup.nap, s), 0);
    }
    if (_cheer.isAnimating) {
      return _still
          ? (BugPortrait.frameAt(closeup.idle, BugPortrait.beamAt), 0)
          : (
              BugPortrait.frameAt(closeup.cheer, _cheerFor),
              BugPortrait.liftAt(_cheerFor),
            );
    }
    final s = _seconds((_idle.value - _idleFrom) % 1, BugPortrait.loop);
    return (BugPortrait.frameAt(closeup.idle, s), 0);
  }

  @override
  Widget build(BuildContext context) {
    final ratio = MediaQuery.devicePixelRatioOf(context);
    final ground = BugPortrait.groundOf(widget.stage);
    final p = math.max(1, (widget.zoom * ratio).round()) / ratio;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _tapped,
      excludeFromSemantics: true,
      child: SizedBox(
        height: (ground + BugPortrait.foreground) * p + widget.covered,
        child: ClipRect(
          child: LayoutBuilder(
            builder: (context, box) {
              final wide = box.maxWidth / p;
              return Stack(
                clipBehavior: Clip.none,
                children: [
                  ..._backdrop(wide, p, ground),
                  Positioned.fill(
                    child: RepaintBoundary(
                      child: AnimatedBuilder(
                        animation: Listenable.merge([_idle, _cheer]),
                        builder: (context, _) => _alive(wide, p),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  /// The jar's picture, its pixel ([x], [y]) at the corner.
  Widget _jar(double x, double y, double p) => Positioned(
    left: -x * p,
    top: -y * p,
    width: 352 * p,
    height: 734 * p,
    child: Image.asset(
      'assets/images/terrarium.png',
      fit: BoxFit.fill,
      filterQuality: FilterQuality.none,
      excludeFromSemantics: true,
    ),
  );

  /// The view through the window, its lighthouse to the right of the bug,
  /// what moves in it, and the rise of moss in
  /// front of it.
  List<Widget> _backdrop(double wide, double p, int ground) {
    final x = math.min(261 - wide * 0.82, 312 - wide).clamp(40.0, 312.0);
    final view = _view;
    return [
      _jar(x.floorToDouble(), 38, p),
      if (view != null)
        Positioned.fill(
          child: RepaintBoundary(
            child: CustomPaint(
              painter: PortraitView(
                art: view,
                seconds: () => _viewFor.value,
                origin: Offset(x.floorToDouble(), 38),
                pixel: p,
                ratio: MediaQuery.devicePixelRatioOf(context),
                // Down to where the moss's rise is lowest, at its sides.
                rows: ground - 7,
                still: _still,
                repaint: _viewFor,
              ),
            ),
          ),
        ),
      Positioned.fill(
        child: ClipPath(
          clipper: _Rise(p, ground),
          child: Stack(clipBehavior: Clip.none, children: [_jar(90, 470, p)]),
        ),
      ),
    ];
  }

  /// What moves: the light and its specks, the bug on its shadow, and the
  /// hearts or Zs over it.
  Widget _alive(double wide, double p) {
    final stage = widget.stage;
    final ground = BugPortrait.groundOf(stage);
    final sheet = stage.look.sprite.split('/').last.split('.').first;
    final closeup = BugCloseup.of[sheet]!;
    final (frame, up) = _pose(closeup);
    final left = ((wide - stage.size.width) / 2).roundToDouble();
    final top = ground - stage.foot.dy - up;
    final ratio = MediaQuery.devicePixelRatioOf(context);
    final mid = wide / 2;
    // About its face.
    final face = top + stage.size.height * 0.45;
    final breath = _breath;
    double swell(double side, double by) {
      final full = side * p * ratio;
      return (full * (1 + by * breath)).roundToDouble() / full;
    }

    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned.fill(
          child: CustomPaint(
            painter: _Air(
              t: _idle.value,
              pixel: p,
              shadowAt: Offset(
                left + stage.foot.dx + stage.shadow.offset.dx,
                ground - 1.0,
              ),
              shadowHalf: Size(
                stage.shadow.halfWidth * (1 - up * 0.04),
                stage.shadow.halfHeight.toDouble(),
              ),
            ),
          ),
        ),
        Positioned(
          left: left * p,
          top: (top * p * ratio).roundToDouble() / ratio,
          child: Transform(
            // Its breath: taller and a little wider from its feet, by
            // whole physical pixels so its edges stay crisp.
            transform: Matrix4.diagonal3Values(
              swell(stage.size.width, BugPortrait.breathWide),
              swell(stage.size.height, BugPortrait.breathTall),
              1,
            ),
            alignment: Alignment(
              stage.foot.dx / stage.size.width * 2 - 1,
              stage.foot.dy / stage.size.height * 2 - 1,
            ),
            child: PixelSprite(
              asset: 'assets/images/critters/${sheet}_closeup.png',
              size: stage.size,
              frames: closeup.frames,
              columns: BugCloseup.columns,
              frame: frame,
              zoom: widget.zoom,
            ),
          ),
        ),
        if (_cheer.isAnimating && !_still)
          for (final (i, dx) in const [-27.0, 27.0, -20.0].indexed)
            _floating(
              PixelGlyph.heart,
              t: _cheer.value * 1.3 - 0.15 * i,
              x: mid + dx,
              from: face,
              rise: 18,
              p: p,
            ),
        if (widget.asleep)
          for (var i = 0; i < 2; i++)
            _floating(
              PixelGlyph.zed,
              t: _still ? 0.3 + 0.3 * i : (_idle.value * 4 + i / 2) % 1,
              x: mid + 18 + 7 * i,
              from: face - 8,
              rise: 18,
              p: p,
            ),
      ],
    );
  }

  /// [art] floating up [rise] rows from row [from] over its share [t],
  /// fading in and out and swaying a little. Like the bug, it glides, to
  /// the nearest physical pixel, rather than hopping a big art pixel at a
  /// time.
  Widget _floating(
    PixelGlyphArt art, {
    required double t,
    required double x,
    required double from,
    required double rise,
    required double p,
  }) {
    if (t <= 0 || t >= 1) return const SizedBox.shrink();
    final ratio = MediaQuery.devicePixelRatioOf(context);
    double fit(double v) => (v * ratio).roundToDouble() / ratio;
    final sway = _still ? 0.0 : math.sin(t * math.pi * 2) * 1.5;
    return Positioned(
      left: fit((x + sway - art.pixels.first.length / 2) * p),
      top: fit((from - rise * Curves.easeOut.transform(t)) * p),
      child: Opacity(
        opacity: math.min(1, math.sin(t * math.pi) * 1.6),
        child: PixelGlyph(art, height: art.pixels.length * p),
      ),
    );
  }
}

/// The rise of moss the bug stands on: highest in the middle, its edge in
/// steps of the art's pixels.
class _Rise extends CustomClipper<Path> {
  const _Rise(this.pixel, this.ground);
  final double pixel;

  /// The row the bug stands on.
  final int ground;

  @override
  Path getClip(Size size) {
    final columns = (size.width / pixel).ceil();
    final path = Path();
    for (var x = 0; x < columns; x++) {
      final off = (x + 0.5) / columns * 2 - 1;
      final top = (ground - 14 + 7 * off * off).round() * pixel;
      path.addRect(Rect.fromLTRB(x * pixel, top, (x + 1) * pixel, size.height));
    }
    return path;
  }

  @override
  bool shouldReclip(_Rise old) => old.pixel != pixel || old.ground != ground;
}

/// The air round the bug: a soft slant of sun that swells and fades, specks
/// drifting up through it on whole art pixels, and the bug's shadow. [t] is
/// a share of the idle's loop, so everything turns a whole number of times.
class _Air extends CustomPainter {
  const _Air({
    required this.t,
    required this.pixel,
    required this.shadowAt,
    required this.shadowHalf,
  });
  final double t;
  final double pixel;

  /// The middle of its shadow, and how far it reaches, in the art's pixels.
  final Offset shadowAt;
  final Size shadowHalf;

  static const _specks = 9;

  @override
  void paint(Canvas canvas, Size size) {
    final sun = 0.24 + 0.07 * math.sin(t * math.pi * 4);
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..blendMode = BlendMode.screen
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Palette.cream3.withValues(alpha: sun),
            Palette.cream3.withValues(alpha: 0),
          ],
          stops: const [0, 0.7],
        ).createShader(Offset.zero & size),
    );
    final paint = Paint()
      ..isAntiAlias = false
      ..color = Palette.chitin0.withValues(alpha: 0.3);
    // Its shadow, a row at a time.
    final tall = shadowHalf.height.round();
    for (var y = -tall; y <= tall; y++) {
      final reach =
          (shadowHalf.width * math.sqrt(1 - math.pow(y / (tall + 1), 2)))
              .round();
      canvas.drawRect(
        Rect.fromLTRB(
          (shadowAt.dx - reach) * pixel,
          (shadowAt.dy + y) * pixel,
          (shadowAt.dx + reach) * pixel,
          (shadowAt.dy + y + 1) * pixel,
        ),
        paint,
      );
    }
    final wide = size.width / pixel, tallRows = size.height / pixel;
    for (var i = 0; i < _specks; i++) {
      final life = (t * (1 + i % 2) + i * 0.37) % 1;
      final sway = math.sin((life + i) * math.pi * 2) * 3;
      final x = ((i * 0.618) % 1 * wide + sway).round();
      final y = (tallRows * (0.95 - 0.85 * life)).round();
      paint.color = Palette.cream3.withValues(
        alpha: 0.75 * math.sin(life * math.pi),
      );
      canvas.drawRect(Rect.fromLTWH(x * pixel, y * pixel, pixel, pixel), paint);
    }
  }

  @override
  bool shouldRepaint(_Air old) =>
      old.t != t ||
      old.pixel != pixel ||
      old.shadowAt != shadowAt ||
      old.shadowHalf != shadowHalf;
}
