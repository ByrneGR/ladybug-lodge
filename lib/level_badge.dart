import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'art/palette.dart';
import 'world/milestones.dart';

/// The caretaker level, always on show beside the bank: a round walnut
/// token with the level in it and a gold ring round it filling with the
/// exp toward the next ([Caretaker.shareOf]).
///
/// New exp sweeps the ring on ([fillTime]). A level up fills it all the
/// way, then bursts ([levelTime]): the token swells and glows, sparks fly
/// off the ring, the old number rolls up out of sight as the new one rises
/// in, and the ring starts again from empty to what's left over. Tapped,
/// it opens [LevelCard]. With Reduce Motion it just changes.
class LevelBadge extends StatefulWidget {
  const LevelBadge({required this.exp, required this.onTap, super.key});

  /// The caretaker's exp so far ([Milestones.exp]).
  final int exp;

  final VoidCallback onTap;

  /// Its width and height, the bank's height.
  static const size = 36.0;

  /// How long new exp takes to sweep the ring on.
  static const fillTime = Duration(milliseconds: 900);

  /// How long a level up takes, filling, bursting and refilling.
  static const levelTime = Duration(milliseconds: 1900);

  @override
  State<LevelBadge> createState() => _LevelBadgeState();
}

class _LevelBadgeState extends State<LevelBadge>
    with SingleTickerProviderStateMixin {
  late final _run = AnimationController(vsync: this, value: 1);

  /// What the ring sweeps from and to, and the level before and after.
  late double _from = Caretaker.shareOf(widget.exp);
  late double _to = _from;
  late int _levelFrom = Caretaker.levelOf(widget.exp);
  late int _levelTo = _levelFrom;

  bool get _levelled => _levelTo > _levelFrom;

  // A level up's beats, as shares of [LevelBadge.levelTime].
  static const _fillEnd = 0.3;
  static const _burstEnd = 0.62;

  @override
  void didUpdateWidget(LevelBadge old) {
    super.didUpdateWidget(old);
    if (widget.exp == old.exp) return;
    final still =
        MediaQuery.reduceMotionOf(context) ||
        MediaQuery.disableAnimationsOf(context);
    _from = _shareNow;
    _levelFrom = _levelNow;
    _to = Caretaker.shareOf(widget.exp);
    _levelTo = Caretaker.levelOf(widget.exp);
    if (still || widget.exp < old.exp) {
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
    super.dispose();
  }

  double _span(double t, double a, double b) =>
      ((t - a) / (b - a)).clamp(0.0, 1.0);

  /// How far round the ring is filled just now.
  double get _shareNow {
    final t = _run.value;
    if (!_levelled) {
      return _from + (_to - _from) * Curves.easeOutCubic.transform(t);
    }
    if (t < _fillEnd) {
      return _from +
          (1 - _from) * Curves.easeInCubic.transform(_span(t, 0, _fillEnd));
    }
    if (t < _burstEnd) return 1 - _span(t, _fillEnd, _burstEnd);
    return _to * Curves.easeOutCubic.transform(_span(t, _burstEnd, 1));
  }

  /// The level the number shows just now (it rolls over in the burst).
  int get _levelNow =>
      !_levelled || _run.value >= _fillEnd + 0.08 ? _levelTo : _levelFrom;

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
          animation: _run,
          builder: (context, _) {
            final t = _run.value;
            // The burst: 0 to 1 over its beat, glowing and swelling.
            final burst = _levelled ? _span(t, _fillEnd, _burstEnd) : 0.0;
            final flare = _levelled
                ? math.sin(math.pi * _span(t, _fillEnd - 0.04, _burstEnd))
                : 0.0;
            // A plain gain: a soft pulse as the exp sweeps on.
            final pulse = !_levelled && t < 1 ? math.sin(math.pi * t) : 0.0;
            final scale = 1 + 0.16 * flare + 0.05 * pulse;
            return SizedBox.square(
              dimension: LevelBadge.size,
              child: Transform.scale(
                scale: scale,
                child: CustomPaint(
                  painter: _BadgePainter(
                    share: _shareNow,
                    glow: math.max(flare, 0.35 * pulse),
                    burst: burst,
                  ),
                  child: Center(
                    child: _Number(
                      level: _levelNow,
                      roll: _levelled ? _span(t, _fillEnd, _fillEnd + 0.16) : 1,
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// The level number with a tiny "LV" over it. Rolling over ([roll] 0 to
/// 1), the new number rises in from below.
class _Number extends StatelessWidget {
  const _Number({required this.level, required this.roll});

  final int level;
  final double roll;

  @override
  Widget build(BuildContext context) {
    final rise = Curves.easeOutBack.transform(roll);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Text(
          'LV',
          style: TextStyle(
            color: Palette.glow3,
            fontSize: 7,
            height: 1,
            fontWeight: FontWeight.w800,
            letterSpacing: 1,
          ),
        ),
        ClipRect(
          child: Transform.translate(
            offset: Offset(0, 10 * (1 - rise)),
            child: Opacity(
              opacity: roll.clamp(0.0, 1.0),
              child: Text(
                '$level',
                key: const ValueKey('levelNumber'),
                style: const TextStyle(
                  color: Palette.cream3,
                  fontSize: 15,
                  height: 1.05,
                  fontWeight: FontWeight.w800,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _BadgePainter extends CustomPainter {
  _BadgePainter({required this.share, required this.glow, required this.burst});

  /// How far round the ring is filled, 0 to 1.
  final double share;

  /// How brightly it glows, 0 to 1.
  final double glow;

  /// How far through a level up's burst, 0 to 1 (0: none).
  final double burst;

  /// The ring's width.
  static const ring = 3.0;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2;
    if (glow > 0) {
      canvas.drawCircle(
        c,
        r + 2,
        Paint()
          ..color = Palette.glow3.withValues(alpha: 0.55 * glow)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, 3 + 6 * glow),
      );
    }
    // The token: walnut like the bank, its rim the bank's border.
    canvas.drawCircle(c, r, Paint()..color = Palette.wood8);
    canvas.drawCircle(
      c,
      r - 2,
      Paint()..color = Palette.wood2.withValues(alpha: 0.96),
    );
    // The ring's track, then its fill from the top, clockwise.
    final ringR = r - 2 - ring / 2 - 1;
    final rect = Rect.fromCircle(center: c, radius: ringR);
    // A dark groove for it, so the gold reads against the rim.
    canvas.drawCircle(
      c,
      ringR,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = ring + 1
        ..color = Palette.wood0,
    );
    if (share > 0.005) {
      final sweep = 2 * math.pi * share.clamp(0.0, 1.0);
      canvas.drawArc(
        rect,
        -math.pi / 2,
        sweep,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = ring
          ..strokeCap = StrokeCap.round
          ..shader = SweepGradient(
            colors: const [Palette.glow3, Palette.cream2, Palette.cream3],
            stops: const [0, 0.8, 1],
            endAngle: math.max(sweep, 0.01),
            transform: const GradientRotation(-math.pi / 2),
          ).createShader(rect),
      );
      // A glint at its head.
      final head = -math.pi / 2 + sweep;
      canvas.drawCircle(
        c + Offset(math.cos(head), math.sin(head)) * ringR,
        ring / 2 + 0.3,
        Paint()..color = Palette.cream3,
      );
    }
    if (burst > 0 && burst < 1) {
      final out = Curves.easeOutCubic.transform(burst);
      final fade = 1 - burst;
      // A ring rushing out, and sparks flung off the rim.
      canvas.drawCircle(
        c,
        r + 14 * out,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5 * fade
          ..color = Palette.glow3.withValues(alpha: 0.9 * fade),
      );
      const sparks = 10;
      final spark = Paint()..color = Palette.cream3.withValues(alpha: fade);
      for (var i = 0; i < sparks; i++) {
        final a = -math.pi / 2 + 2 * math.pi * i / sparks;
        final d = r + 3 + 16 * out * (i.isEven ? 1 : 0.7);
        final at = c + Offset(math.cos(a), math.sin(a)) * d;
        canvas.drawRect(
          Rect.fromCenter(center: at, width: 2.5 * fade, height: 2.5 * fade),
          spark,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_BadgePainter old) =>
      old.share != share || old.glow != glow || old.burst != burst;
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
                          child: LevelBadge(exp: exp, onTap: () {}),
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
                    const SizedBox(height: 12),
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
