import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'art/palette.dart';
import 'world/milestones.dart';
import 'world/terraces.dart';

/// The caretaker level, always on show beside the bank: a gold rosette
/// medallion with the level in it, and under it a little exp bar, like a
/// plaque, filling toward the next level ([Caretaker.shareOf]); no numbers.
///
/// New exp sweeps the bar on ([fillTime]), a shine
/// running along it and the medallion giving a little bounce. A level up
/// fills it all the way, then bursts ([levelTime]): a gold sunburst turns
/// behind the medallion as it swells and glows, sparks fly, the old number
/// rolls up out of sight as the new one rises in, and the bar starts again
/// from empty to what's left over. Now and then ([shimmers], every
/// [shimmerEvery]) a glint sweeps the medallion and the bar and a star
/// twinkles on its rim. Tapped, it opens [LevelCard]. With Reduce Motion it
/// just changes and never shimmers.
class LevelBadge extends StatefulWidget {
  const LevelBadge({
    required this.exp,
    required this.onTap,
    this.bar = true,
    super.key,
  });

  /// The caretaker's exp so far ([Milestones.exp]).
  final int exp;

  final VoidCallback onTap;

  /// Whether the exp bar shows (the card shows the medallion alone, with a
  /// bar of its own).
  final bool bar;

  /// The medallion's width and height, a little over the bank's height.
  static const size = 34.0;

  /// The exp bar under the medallion: how wide and how tall.
  static const barLength = 40.0;
  static const barHeight = 9.0;

  /// How long new exp takes to sweep the bar on.
  static const fillTime = Duration(milliseconds: 900);

  /// How long a level up takes, filling, bursting and refilling.
  static const levelTime = Duration(milliseconds: 2200);

  /// How often it glints by itself, idle.
  static const shimmerEvery = Duration(seconds: 15);

  /// Whether it glints by itself (off in tests, which settle).
  static bool shimmers = true;

  @override
  State<LevelBadge> createState() => _LevelBadgeState();
}

class _LevelBadgeState extends State<LevelBadge> with TickerProviderStateMixin {
  late final _run = AnimationController(vsync: this, value: 1);
  late final _shimmer = AnimationController(
    vsync: this,
    duration: LevelBadge.shimmerEvery,
  );

  /// What the bar sweeps from and to, and the level before and after.
  late double _from = Caretaker.shareOf(widget.exp);
  late double _to = _from;
  late int _levelFrom = Caretaker.levelOf(widget.exp);
  late int _levelTo = _levelFrom;

  bool get _levelled => _levelTo > _levelFrom;

  bool get _still =>
      MediaQuery.reduceMotionOf(context) ||
      MediaQuery.disableAnimationsOf(context);

  // A level up's beats, as shares of [LevelBadge.levelTime].
  static const _fillEnd = 0.28;
  static const _burstEnd = 0.6;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final shimmer = LevelBadge.shimmers && !_still;
    if (shimmer && !_shimmer.isAnimating) {
      _shimmer.repeat();
    } else if (!shimmer && _shimmer.isAnimating) {
      _shimmer
        ..stop()
        ..value = 0;
    }
  }

  @override
  void didUpdateWidget(LevelBadge old) {
    super.didUpdateWidget(old);
    if (widget.exp == old.exp) return;
    _from = _shareNow;
    _levelFrom = _levelNow;
    _to = Caretaker.shareOf(widget.exp);
    _levelTo = Caretaker.levelOf(widget.exp);
    if (_still || widget.exp < old.exp) {
      _from = _to;
      _levelFrom = _levelTo;
      _run.value = 1;
      return;
    }
    _run.duration = _levelled ? LevelBadge.levelTime : LevelBadge.fillTime;
    _run.forward(from: 0);
  }

  @override
  void dispose() {
    _run.dispose();
    _shimmer.dispose();
    super.dispose();
  }

  static double _span(double t, double a, double b) =>
      ((t - a) / (b - a)).clamp(0.0, 1.0);

  /// How far along the bar is filled just now.
  double get _shareNow {
    final t = _run.value;
    if (!_levelled) {
      return _from + (_to - _from) * Curves.easeOutCubic.transform(t);
    }
    if (t < _fillEnd) {
      return _from +
          (1 - _from) * Curves.easeInCubic.transform(_span(t, 0, _fillEnd));
    }
    if (t < _burstEnd) {
      return 1 - Curves.easeIn.transform(_span(t, _fillEnd, _burstEnd));
    }
    return _to * Curves.easeOutCubic.transform(_span(t, _burstEnd, 1));
  }

  /// The level the number shows just now (it rolls over in the burst).
  int get _levelNow =>
      !_levelled || _run.value >= _rollAt ? _levelTo : _levelFrom;

  /// When in a level up the number rolls over.
  static const _rollAt = _fillEnd + 0.04;

  @override
  Widget build(BuildContext context) {
    final level = Caretaker.levelOf(widget.exp);
    final next = Caretaker.expFor(level + 1) - widget.exp;
    return Semantics(
      button: true,
      excludeSemantics: true,
      label: 'Caretaker level $level, $next exp to the next. Show more',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedBuilder(
          animation: Listenable.merge([_run, _shimmer]),
          builder: (context, _) {
            final t = _run.value;
            // The burst: 0 to 1 over its beat, glowing and swelling.
            final burst = _levelled
                ? _span(t, _fillEnd, _burstEnd + 0.15)
                : 0.0;
            final flare = _levelled
                ? math.sin(math.pi * _span(t, _fillEnd - 0.04, _burstEnd))
                : 0.0;
            // A plain gain: a bounce and a shine running along the bar.
            final gaining = !_levelled && t < 1;
            final pulse = gaining ? math.sin(math.pi * t) : 0.0;
            final scale = 1 + 0.15 * flare + 0.06 * pulse;
            // Idle: a glint over the medallion, then along the bar, then a
            // twinkle on its rim.
            final s = _shimmer.value;
            final idleShine = _span(s, 0, 0.1);
            final idleBarShine = _span(s, 0.06, 0.2);
            final twinkle = math.sin(math.pi * _span(s, 0.14, 0.3));
            final share = _shareNow;
            final shown = _levelNow;
            final glow = math.max(flare, 0.3 * pulse);

            final medallion = Transform.scale(
              scale: scale,
              child: CustomPaint(
                painter: _MedallionPainter(
                  glow: glow,
                  burst: burst,
                  shine: gaining
                      ? t
                      : (idleShine > 0 && idleShine < 1 ? idleShine : -1),
                  twinkle: twinkle,
                ),
                child: SizedBox.square(
                  dimension: LevelBadge.size,
                  child: Center(
                    child: _Number(
                      level: shown,
                      roll: _levelled && t >= _rollAt
                          ? _span(t, _rollAt, _rollAt + 0.16)
                          : 1,
                    ),
                  ),
                ),
              ),
            );
            if (!widget.bar) return medallion;
            // The bar hangs under the medallion like a plaque, over its
            // bottom edge.
            const barTop = LevelBadge.size - LevelBadge.barHeight / 2 - 2;
            return SizedBox(
              width: LevelBadge.barLength,
              height: barTop + LevelBadge.barHeight,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned(
                    left: (LevelBadge.barLength - LevelBadge.size) / 2,
                    top: 0,
                    child: medallion,
                  ),
                  Positioned(
                    left: 0,
                    right: 0,
                    top: barTop,
                    height: LevelBadge.barHeight,
                    child: CustomPaint(
                      key: const ValueKey('levelBar'),
                      painter: LevelBarPainter(
                        share: share,
                        glow: glow,
                        shine: gaining
                            ? t
                            : (idleBarShine > 0 && idleBarShine < 1
                                  ? idleBarShine
                                  : -1),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

/// The level number, alone and centered on the face. Rolling over ([roll]
/// 0 to 1), the new number rises in from below.
class _Number extends StatelessWidget {
  const _Number({required this.level, required this.roll});

  final int level;
  final double roll;

  static const _outline = [
    Shadow(color: Palette.wood0, offset: Offset(0, 1)),
    Shadow(color: Palette.wood0, offset: Offset(0, -0.5)),
    Shadow(color: Palette.wood0, offset: Offset(1, 0)),
    Shadow(color: Palette.wood0, offset: Offset(-1, 0)),
  ];

  @override
  Widget build(BuildContext context) {
    final rise = Curves.easeOutBack.transform(roll);
    // Sized to the face, so two digits shrink to fit and one sits big;
    // even leading keeps the digit's middle on the face's middle.
    return SizedBox(
      width: 20,
      height: 20,
      child: ClipRect(
        child: Transform.translate(
          offset: Offset(0, 12 * (1 - rise)),
          child: Opacity(
            opacity: roll.clamp(0.0, 1.0),
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  '$level',
                  key: const ValueKey('levelNumber'),
                  textHeightBehavior: const TextHeightBehavior(
                    leadingDistribution: TextLeadingDistribution.even,
                  ),
                  style: const TextStyle(
                    color: Palette.cream3,
                    fontSize: 18,
                    height: 1.0,
                    fontWeight: FontWeight.w900,
                    fontFeatures: [FontFeature.tabularFigures()],
                    shadows: _outline,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The medallion: a gold rosette with a scalloped edge round a walnut face.
class _MedallionPainter extends CustomPainter {
  _MedallionPainter({
    required this.glow,
    required this.burst,
    required this.shine,
    required this.twinkle,
  });

  /// How brightly it glows, 0 to 1.
  final double glow;

  /// How far through a level up's burst, 0 to 1 (0: none).
  final double burst;

  /// Where a glint sweeping its face is, 0 to 1 (below 0: none).
  final double shine;

  /// A star twinkling on its rim, 0 to 1.
  final double twinkle;

  static const _scallops = 14;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2;
    if (burst > 0 && burst < 1) _sunburst(canvas, c, r);
    if (glow > 0) {
      canvas.drawCircle(
        c,
        r + 3,
        Paint()
          ..color = Palette.glow3.withValues(alpha: 0.6 * glow)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, 4 + 8 * glow),
      );
    }
    // A soft drop shadow, so it sits on the jar.
    canvas.drawCircle(
      c + const Offset(0, 1.5),
      r - 1,
      Paint()
        ..color = Palette.wood0.withValues(alpha: 0.45)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2),
    );
    // The scalloped edge: dark outline, then gold.
    final bumpAt = r - 4.2;
    for (final (pad, color) in [(1.3, Palette.wood0), (0.0, Palette.bark13)]) {
      final paint = Paint()..color = color;
      for (var i = 0; i < _scallops; i++) {
        final a = 2 * math.pi * i / _scallops;
        canvas.drawCircle(
          c + Offset(math.cos(a), math.sin(a)) * bumpAt,
          3.4 + pad,
          paint,
        );
      }
      canvas.drawCircle(c, r - 4 + pad, paint);
    }
    // The gold rim, lit from the upper left.
    final rimR = r - 4.5;
    canvas.drawCircle(
      c,
      rimR,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Palette.cream3, Palette.bark15, Palette.bark13],
          stops: [0, 0.45, 1],
        ).createShader(Rect.fromCircle(center: c, radius: rimR)),
    );
    // The walnut face, a little domed.
    final faceR = rimR - 3;
    final face = Rect.fromCircle(center: c, radius: faceR);
    canvas.drawCircle(c, faceR + 1, Paint()..color = Palette.wood0);
    canvas.drawCircle(
      c,
      faceR,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(-0.3, -0.4),
          colors: [Palette.wood8, Palette.wood4, Palette.wood1],
          stops: [0, 0.55, 1],
        ).createShader(face),
    );
    // A highlight on the rim's top left.
    canvas.drawArc(
      Rect.fromCircle(center: c, radius: rimR - 1),
      -math.pi * 0.95,
      math.pi * 0.35,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.3
        ..strokeCap = StrokeCap.round
        ..color = Palette.cream3.withValues(alpha: 0.9),
    );
    if (shine >= 0 && shine < 1) {
      canvas.save();
      canvas.clipPath(
        Path()..addOval(Rect.fromCircle(center: c, radius: rimR)),
      );
      final x = c.dx - r * 1.4 + 2.8 * r * Curves.easeInOut.transform(shine);
      canvas.drawPath(
        Path()
          ..moveTo(x - 3, c.dy + r)
          ..lineTo(x + 2, c.dy + r)
          ..lineTo(x + 12, c.dy - r)
          ..lineTo(x + 7, c.dy - r)
          ..close(),
        Paint()..color = Palette.cream3.withValues(alpha: 0.35),
      );
      canvas.restore();
    }
    if (twinkle > 0) {
      _star(canvas, c + Offset(r * 0.62, -r * 0.62), 5 * twinkle);
    }
  }

  void _star(Canvas canvas, Offset at, double reach) {
    final thin = reach * 0.22;
    canvas.drawPath(
      Path()
        ..moveTo(at.dx, at.dy - reach)
        ..lineTo(at.dx + thin, at.dy - thin)
        ..lineTo(at.dx + reach, at.dy)
        ..lineTo(at.dx + thin, at.dy + thin)
        ..lineTo(at.dx, at.dy + reach)
        ..lineTo(at.dx - thin, at.dy + thin)
        ..lineTo(at.dx - reach, at.dy)
        ..lineTo(at.dx - thin, at.dy - thin)
        ..close(),
      Paint()..color = Palette.cream3,
    );
  }

  void _sunburst(Canvas canvas, Offset c, double r) {
    final out = Curves.easeOutCubic.transform(burst);
    final fade = math.sin(math.pi * burst);
    // Turning rays behind it.
    const rays = 12;
    final turn = burst * math.pi / 3;
    final reach = r + 6 + 14 * out;
    final ray = Paint()..color = Palette.glow3.withValues(alpha: 0.55 * fade);
    for (var i = 0; i < rays; i++) {
      final a = turn + 2 * math.pi * i / rays;
      final w = math.pi / rays * 0.45;
      canvas.drawPath(
        Path()
          ..moveTo(c.dx, c.dy)
          ..lineTo(
            c.dx + math.cos(a - w) * reach,
            c.dy + math.sin(a - w) * reach,
          )
          ..lineTo(
            c.dx + math.cos(a + w) * reach,
            c.dy + math.sin(a + w) * reach,
          )
          ..close(),
        ray,
      );
    }
    // A ring rushing out, and sparks flung off the rim.
    final gone = 1 - burst;
    canvas.drawCircle(
      c,
      r + 18 * out,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3 * gone
        ..color = Palette.cream3.withValues(alpha: 0.9 * gone),
    );
    const sparks = 12;
    for (var i = 0; i < sparks; i++) {
      final a = -math.pi / 2 + 2 * math.pi * (i + 0.5) / sparks;
      final d = r + 4 + 22 * out * (i.isEven ? 1 : 0.65);
      final at = c + Offset(math.cos(a), math.sin(a)) * d;
      if (i % 3 == 0) {
        _star(canvas, at, 4.5 * gone);
      } else {
        canvas.drawRect(
          Rect.fromCenter(center: at, width: 2.5 * gone, height: 2.5 * gone),
          Paint()
            ..color = (i.isEven ? Palette.cream3 : Palette.glow3).withValues(
              alpha: gone,
            ),
        );
      }
    }
  }

  @override
  bool shouldRepaint(_MedallionPainter old) =>
      old.glow != glow ||
      old.burst != burst ||
      old.shine != shine ||
      old.twinkle != twinkle;
}

/// The exp bar under the medallion: a walnut pill with a groove that a
/// gold fill runs along.
class LevelBarPainter extends CustomPainter {
  LevelBarPainter({
    required this.share,
    required this.glow,
    required this.shine,
  });

  /// How far along it's filled, 0 to 1.
  final double share;
  final double glow;

  /// Where a shine running along the fill is, 0 to 1 (below 0: none).
  final double shine;

  @override
  void paint(Canvas canvas, Size size) {
    final outer = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(size.height / 2),
    );
    if (glow > 0) {
      canvas.drawRRect(
        outer.inflate(1),
        Paint()
          ..color = Palette.glow3.withValues(alpha: 0.5 * glow)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, 3 + 5 * glow),
      );
    }
    // The bank's walnut and border.
    canvas.drawRRect(outer, Paint()..color = Palette.wood8);
    final groove = outer.deflate(1.5);
    canvas.drawRRect(groove, Paint()..color = Palette.wood0);
    final fillW = groove.width * share.clamp(0.0, 1.0);
    if (share <= 0.002) return;
    canvas.save();
    canvas.clipRRect(groove);
    final fill = Rect.fromLTWH(groove.left, groove.top, fillW, groove.height);
    canvas.drawRRect(
      RRect.fromRectAndRadius(fill, Radius.circular(groove.height / 2)),
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Palette.bark16, Palette.bark15, Palette.bark13],
          stops: [0, 0.4, 1],
        ).createShader(fill),
    );
    // A bright line along its top, like a glass tube's.
    canvas.drawLine(
      Offset(fill.left + 2.5, fill.top + 1.4),
      Offset(fill.right - 2.5, fill.top + 1.4),
      Paint()
        ..strokeWidth = 1.2
        ..strokeCap = StrokeCap.round
        ..color = Palette.cream3.withValues(alpha: 0.85),
    );
    if (shine >= 0 && shine < 1) {
      final x = fill.left + (fill.width + 16) * shine - 8;
      canvas.drawPath(
        Path()
          ..moveTo(x - 2, fill.bottom)
          ..lineTo(x + 2, fill.bottom)
          ..lineTo(x + 7, fill.top)
          ..lineTo(x + 3, fill.top)
          ..close(),
        Paint()..color = Palette.cream3.withValues(alpha: 0.6),
      );
    }
    canvas.restore();
    // A glint at its head.
    if (fillW > 3) {
      canvas.drawCircle(
        Offset(groove.left + fillW - 2, groove.center.dy - 0.5),
        1.6,
        Paint()..color = Palette.cream3,
      );
    }
  }

  @override
  bool shouldRepaint(LevelBarPainter old) =>
      old.share != share || old.glow != glow || old.shine != shine;
}

/// What the level badge opens: the caretaker level, how far to the next,
/// and how to get there. A tap anywhere, or Got it, closes it.
class LevelCard extends StatelessWidget {
  const LevelCard({required this.exp, super.key});

  final int exp;

  /// What closes it.
  static const gotIt = 'Got it';

  /// How exp is earned, for now.
  static const howTo = 'Finish milestones to earn exp.';

  /// What the next level brings, if anything ([Terraces]).
  static String? comingAt(int level) => switch (Terraces.nextAfter(level)) {
    final t? => Terraces.comingNote(t),
    null => null,
  };

  /// Opens it over the screen.
  static Future<void> show(BuildContext context, {required int exp}) {
    final still =
        MediaQuery.reduceMotionOf(context) ||
        MediaQuery.disableAnimationsOf(context);
    return showGeneralDialog(
      context: context,
      barrierDismissible: true,
      barrierLabel: gotIt,
      barrierColor: Palette.wood0.withValues(alpha: 0.4),
      transitionDuration: still
          ? Duration.zero
          : const Duration(milliseconds: 220),
      pageBuilder: (context, _, _) => LevelCard(exp: exp),
      transitionBuilder: (context, animation, _, child) => FadeTransition(
        opacity: animation,
        child: ScaleTransition(
          scale: Tween(begin: 0.9, end: 1.0).animate(
            CurvedAnimation(parent: animation, curve: Curves.easeOutBack),
          ),
          child: child,
        ),
      ),
    );
  }

  static const _ink = Palette.wood2;
  static const _soft = Palette.wood10;

  @override
  Widget build(BuildContext context) {
    final level = Caretaker.levelOf(exp);
    final into = exp - Caretaker.expFor(level);
    final gap = Caretaker.expFor(level + 1) - Caretaker.expFor(level);
    return SafeArea(
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 320),
            child: Material(
              color: Palette.cream3,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
                side: const BorderSide(color: Palette.wood8, width: 2),
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 10),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Transform.scale(
                          scale: 1.25,
                          child: LevelBadge(exp: exp, onTap: () {}, bar: false),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Caretaker',
                                style: TextStyle(
                                  color: _soft,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 0.6,
                                ),
                              ),
                              Text(
                                'Level $level',
                                style: const TextStyle(
                                  color: _ink,
                                  fontSize: 20,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: into / gap,
                        minHeight: 8,
                        color: Palette.glow3,
                        backgroundColor: Palette.cream1,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            '$into of $gap exp',
                            style: const TextStyle(
                              color: _ink,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 8),
                        const Spacer(),
                        Flexible(
                          child: Text(
                            '${gap - into} to level ${level + 1}',
                            style: const TextStyle(color: _soft, fontSize: 12),
                            textAlign: TextAlign.end,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                    if (comingAt(level) case final coming?) ...[
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          const Icon(
                            Icons.lock_open_rounded,
                            size: 16,
                            color: Palette.glow2,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              coming,
                              style: const TextStyle(
                                color: _ink,
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 8),
                    const Text(
                      howTo,
                      style: TextStyle(color: _ink, fontSize: 14, height: 1.3),
                    ),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        onPressed: () => Navigator.of(context).pop(),
                        style: TextButton.styleFrom(
                          foregroundColor: _ink,
                          textStyle: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        child: const Text(gotIt),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// One thing a level up brings, as a row on [LevelUpCard]: an [icon], what
/// it is ([title]) and what that means for the player ([detail]).
class LevelGain {
  const LevelGain({required this.icon, required this.title, this.detail});

  /// A terrace opening ([Terraces]) with [plots] plots on it.
  LevelGain.terrace(int terrace, {required int plots})
    : this(
        icon: Icons.grass_rounded,
        title: Terraces.gainTitle(terrace),
        detail: Terraces.gainDetail(plots),
      );

  final IconData icon;
  final String title;
  final String? detail;
}

/// What a level up that brings something shows: the new level and what it
/// gives ([gains], a row each), then what the next level brings
/// ([LevelCard.comingAt]), if anything. A tap anywhere, or
/// [LevelCard.gotIt], closes it.
class LevelUpCard extends StatelessWidget {
  const LevelUpCard({required this.level, required this.gains, super.key});

  final int level;
  final List<LevelGain> gains;

  /// What it says over the level.
  static const heading = 'Level up!';

  /// What it says over the gains.
  static const youGot = 'New for you';

  /// Opens it over the screen, till it's closed.
  static Future<void> show(
    BuildContext context, {
    required int level,
    required List<LevelGain> gains,
  }) {
    final still =
        MediaQuery.reduceMotionOf(context) ||
        MediaQuery.disableAnimationsOf(context);
    return showGeneralDialog(
      context: context,
      barrierDismissible: true,
      barrierLabel: LevelCard.gotIt,
      barrierColor: Palette.wood0.withValues(alpha: 0.4),
      transitionDuration: still
          ? Duration.zero
          : const Duration(milliseconds: 220),
      pageBuilder: (context, _, _) => LevelUpCard(level: level, gains: gains),
      transitionBuilder: (context, animation, _, child) => FadeTransition(
        opacity: animation,
        child: ScaleTransition(
          scale: Tween(begin: 0.9, end: 1.0).animate(
            CurvedAnimation(parent: animation, curve: Curves.easeOutBack),
          ),
          child: child,
        ),
      ),
    );
  }

  static const _ink = Palette.wood2;
  static const _soft = Palette.wood10;

  @override
  Widget build(BuildContext context) {
    final coming = LevelCard.comingAt(level);
    return SafeArea(
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 320),
            child: Material(
              color: Palette.cream3,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
                side: const BorderSide(color: Palette.wood8, width: 2),
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 10),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Transform.scale(
                          scale: 1.25,
                          child: LevelBadge(
                            exp: Caretaker.expFor(level),
                            onTap: () {},
                            bar: false,
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                heading,
                                style: TextStyle(
                                  color: _soft,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 0.6,
                                ),
                              ),
                              Text(
                                'Caretaker level $level',
                                style: const TextStyle(
                                  color: _ink,
                                  fontSize: 20,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      youGot,
                      style: TextStyle(
                        color: _soft,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.6,
                      ),
                    ),
                    for (final gain in gains) ...[
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Container(
                            width: 34,
                            height: 34,
                            decoration: BoxDecoration(
                              color: Palette.cream1,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Icon(gain.icon, size: 20, color: _ink),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  gain.title,
                                  style: const TextStyle(
                                    color: _ink,
                                    fontSize: 15,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                if (gain.detail case final detail?)
                                  Text(
                                    detail,
                                    style: const TextStyle(
                                      color: _ink,
                                      fontSize: 13,
                                      height: 1.25,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                    if (coming != null) ...[
                      const SizedBox(height: 14),
                      Text(
                        'Next: $coming',
                        style: const TextStyle(color: _soft, fontSize: 13),
                      ),
                    ],
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        onPressed: () => Navigator.of(context).pop(),
                        style: TextButton.styleFrom(
                          foregroundColor: _ink,
                          textStyle: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        child: const Text(LevelCard.gotIt),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
