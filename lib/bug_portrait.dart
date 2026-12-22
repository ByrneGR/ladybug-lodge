import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'art/palette.dart';
import 'pixel_glyph.dart';
import 'pixel_sprite.dart';
import 'world/critters.dart';

/// A bug up close, at the top of its card: standing on a rise of the jar's
/// own moss with the window's sea and lighthouse behind it. It breathes,
/// blinks, flicks an antenna and beams now and then ([poseAt]), specks
/// drift in the sun, and it gives a joy hop with hearts as the card opens
/// and each time it's tapped ([cheerAt]). [asleep], its eyes stay shut and
/// Zs float up. With Reduce Motion it stands still, and just beams for a
/// moment when tapped.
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

  /// Its idle's loop: six breaths.
  static const loop = Duration(milliseconds: 14400);
  static const _breath = 2.4;

  /// How long a joy hop takes.
  static const cheer = Duration(milliseconds: 1100);

  /// How high a joy hop goes, in the art's pixels.
  static const hop = 5;

  /// Its idle pose [s] seconds into the [loop].
  static CritterPose poseAt(double s) {
    // Blinks: once, then later a quick pair.
    for (final at in const [3.0, 8.2, 8.5]) {
      final t = s - at;
      if (t >= 0 && t < 0.24) {
        return t < 0.06 || t >= 0.18
            ? CritterPose.blinkHalf
            : CritterPose.blink;
      }
    }
    // Two flicks of an antenna.
    final flick = s - 5.4;
    if (flick >= 0 && flick < 0.64) {
      return flick % 0.32 < 0.1 || flick % 0.32 >= 0.22
          ? CritterPose.twitchHalf
          : CritterPose.twitch;
    }
    if (s >= 11 && s < 12.4) return CritterPose.happy;
    final b = s % _breath;
    if (b < 0.9) return CritterPose.rest;
    if (b < 1.1) return CritterPose.breatheHalf;
    if (b < 1.9) return CritterPose.breathe;
    if (b < 2.1) return CritterPose.breatheHalf;
    return CritterPose.rest;
  }

  /// Its pose a share [t] into a joy hop, and how high it is, in the art's
  /// pixels.
  static (CritterPose, double) cheerAt(double t) {
    if (t < 0.14) return (CritterPose.crouch, 0);
    if (t < 0.46) {
      final up = math.sin((t - 0.14) / 0.32 * math.pi) * hop;
      return (CritterPose.stretch, up);
    }
    if (t < 0.58) return (CritterPose.squash, 0);
    return (CritterPose.happy, 0);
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
    } else if (!_idle.isAnimating) {
      _idle.repeat();
    }
    if (!_opened) {
      _opened = true;
      if (!_still && !widget.asleep) _cheer.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _idle.dispose();
    _cheer.dispose();
    super.dispose();
  }

  void _tapped() {
    if (widget.asleep) return;
    HapticFeedback.lightImpact();
    _cheer.forward(from: 0);
  }

  (CritterPose, double) _pose() {
    if (widget.asleep) return (CritterPose.blink, 0);
    if (_cheer.isAnimating) {
      return _still
          ? (CritterPose.happy, 0)
          : BugPortrait.cheerAt(_cheer.value);
    }
    final s = _idle.value * BugPortrait.loop.inMilliseconds / 1000;
    return (BugPortrait.poseAt(s), 0);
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
  /// and the rise of moss in front of it.
  List<Widget> _backdrop(double wide, double p, int ground) {
    final x = math.min(261 - wide * 0.82, 312 - wide).clamp(40.0, 312.0);
    return [
      _jar(x.floorToDouble(), 38, p),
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
    final (pose, up) = _pose();
    final shown = stage.shown(pose);
    final frame = stage.has(shown) ? shown : CritterPose.happy;
    final left = ((wide - stage.size.width) / 2).roundToDouble();
    final top = ground - stage.foot.dy - up;
    final mid = wide / 2;
    // About its face.
    final face = top + stage.size.height * 0.45;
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
          top: top * p,
          child: PixelSprite(
            asset: 'assets/images/${stage.look.sprite}',
            size: stage.size,
            frames: stage.poses.length,
            frame: math.max(0, stage.poses.indexOf(frame)),
            zoom: widget.zoom,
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
  /// fading in and out.
  Widget _floating(
    PixelGlyphArt art, {
    required double t,
    required double x,
    required double from,
    required double rise,
    required double p,
  }) {
    if (t <= 0 || t >= 1) return const SizedBox.shrink();
    return Positioned(
      left: x.roundToDouble() * p - art.pixels.first.length * p / 2,
      top: (from - rise * Curves.easeOut.transform(t)).roundToDouble() * p,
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
