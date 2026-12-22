import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'art/palette.dart';
import 'bank.dart';
import 'world/leaf_toss.dart';

/// "Bullseye!" bursting up over the window as the raked pile drops into
/// the basket (`docs/rope-basket-plan.md`), with the bonus
/// dew it pays under it, then the leaf toss level it cleared stamped on
/// below, a star for each ([LeafToss]): it springs in big and settles with a wobble,
/// gold stars twinkling round it, holds, then floats up and fades.
/// [onDone] once it's gone. Drawn over everything, ignoring touch.
class BullseyeBanner extends StatefulWidget {
  const BullseyeBanner({
    required this.at,
    required this.dew,
    required this.level,
    required this.onDone,
    super.key,
  });

  /// Where its middle is, on the screen.
  final Offset at;

  /// The bonus dew it says; null (a demo, which pays nothing) says none.
  final int? dew;

  /// The leaf toss level it cleared; null (a demo, which clears none) says
  /// none.
  final int? level;

  final VoidCallback onDone;

  /// How long it shows in all.
  static const duration = Duration(milliseconds: 3000);

  /// What it says.
  static const title = 'Bullseye!';
  static String bonusOf(int dew) => '+$dew bonus dew';

  /// How big it's drawn [t] (0 to 1) through: springing in past its size
  /// and settling.
  static double scaleAt(double t) {
    if (t < 0.22) return Curves.elasticOut.transform(t / 0.22) * 1.0;
    return 1.0;
  }

  /// How far it's faded [t] through: whole till the end, then out.
  static double alphaAt(double t) => t < 0.8 ? 1 : (1 - (t - 0.8) / 0.2);

  /// When the level's stamped on, and how long the stamp takes to land;
  /// its new star pops in just after.
  static const stampAt = 0.26, stampFor = 0.07;

  /// How big the level is [t] through: slammed down from well over its
  /// size, squashing a touch as it lands.
  static double stampAtScale(double t) {
    final k = ((t - stampAt) / stampFor).clamp(0.0, 1.0);
    if (k < 1) return 2.4 - 1.5 * k * k;
    final since = ((t - stampAt - stampFor) / 0.05).clamp(0.0, 1.0);
    return 0.9 + 0.1 * since;
  }

  @override
  State<BullseyeBanner> createState() => _BullseyeBannerState();
}

class _BullseyeBannerState extends State<BullseyeBanner>
    with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: BullseyeBanner.duration,
  )..forward().whenComplete(widget.onDone);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  static const _outline = [
    Shadow(color: Palette.wood0, offset: Offset(2, 2)),
    Shadow(color: Palette.wood0, offset: Offset(-2, 2)),
    Shadow(color: Palette.wood0, offset: Offset(2, -2)),
    Shadow(color: Palette.wood0, offset: Offset(-2, -2)),
    Shadow(color: Palette.wood0, offset: Offset(0, 4)),
  ];

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          final t = _c.value;
          final scale = BullseyeBanner.scaleAt(t);
          final wobble = t < 0.4
              ? math.sin(t * 40) * 0.06 * (1 - t / 0.4)
              : 0.0;
          final rise = t < 0.8 ? 0.0 : (t - 0.8) / 0.2 * 30;
          return Stack(
            children: [
              Positioned(
                left: widget.at.dx - 160,
                top: widget.at.dy - 80 - rise,
                width: 320,
                height: 160,
                child: Opacity(
                  opacity: BullseyeBanner.alphaAt(t).clamp(0.0, 1.0),
                  child: CustomPaint(
                    painter: _Stars(t),
                    child: Transform.rotate(
                      angle: wobble,
                      child: Transform.scale(
                        scale: scale,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Text(
                                BullseyeBanner.title,
                                style: TextStyle(
                                  color: Palette.bark15,
                                  fontSize: 40,
                                  fontWeight: FontWeight.w900,
                                  shadows: _outline,
                                ),
                              ),
                              if (widget.dew case final dew?)
                                Opacity(
                                  opacity: t < 0.15
                                      ? 0
                                      : ((t - 0.15) / 0.1).clamp(0.0, 1.0),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const DewIcon(size: 20),
                                      const SizedBox(width: 6),
                                      Text(
                                        BullseyeBanner.bonusOf(dew),
                                        style: const TextStyle(
                                          color: Palette.cream3,
                                          fontSize: 18,
                                          fontWeight: FontWeight.w800,
                                          shadows: _outline,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              if (widget.level case final level?) ...[
                                const SizedBox(height: 6),
                                Opacity(
                                  opacity: t < BullseyeBanner.stampAt ? 0 : 1,
                                  child: Transform.scale(
                                    scale: BullseyeBanner.stampAtScale(t),
                                    child: Text(
                                      LeafToss.clearedNote(level),
                                      style: const TextStyle(
                                        color: Palette.cream3,
                                        fontSize: 20,
                                        fontWeight: FontWeight.w900,
                                        shadows: _outline,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 6),
                                CustomPaint(
                                  size: _LevelStars.size,
                                  painter: _LevelStars(t, level),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// A pixel star for each leaf toss level the basket shrinks through: gold
/// for those cleared, dark for those to come, the new one popping in big
/// once the level's stamped on. Past the smallest basket they're all gold.
class _LevelStars extends CustomPainter {
  _LevelStars(this.t, this.level);

  final double t;
  final int level;

  /// A star's pixels across, a pixel's size, and how far apart they are.
  static const _p = 3.0, _step = 27.0;
  static final size = Size(_step * LeafToss.levels.length, 21);

  static const _star = [
    '...#...',
    '..###..',
    '#######',
    '.#####.',
    '.#####.',
    '.##.##.',
    '.#...#.',
  ];

  static const _popAt = BullseyeBanner.stampAt + BullseyeBanner.stampFor;

  @override
  void paint(Canvas canvas, Size size) {
    if (t < BullseyeBanner.stampAt) return;
    final since = t - _popAt;
    // The new one last, over those beside it as it pops in big.
    final n = LeafToss.levels.length;
    for (final i in [
      for (var i = 0; i < n; i++)
        if (i != level - 1) i,
      if (level <= n) level - 1,
    ]) {
      final fresh = i == level - 1;
      final gold = i < level - 1 || (fresh && since >= 0);
      // The new one comes in twice its size, a pixel size at a time.
      final p = fresh && gold && since < 0.03
          ? _p * 2
          : fresh && gold && since < 0.06
          ? _p + 1
          : _p;
      final middle = Offset((i + 0.5) * _step, size.height / 2);
      final from = middle - Offset(3.5 * p, 3.5 * p);
      void star(Offset by, Color color) {
        final paint = Paint()
          ..isAntiAlias = false
          ..color = color;
        for (final (y, row) in _star.indexed) {
          for (var x = 0; x < row.length; x++) {
            if (row[x] != '#') continue;
            canvas.drawRect(
              Rect.fromLTWH(
                from.dx + by.dx + x * p,
                from.dy + by.dy + y * p,
                p,
                p,
              ),
              paint,
            );
          }
        }
      }

      for (final by in const [
        Offset(2, 0),
        Offset(-2, 0),
        Offset(0, -2),
        Offset(0, 3),
      ]) {
        star(by, Palette.wood0);
      }
      star(
        Offset.zero,
        !gold
            ? Palette.wood4
            : fresh && since < 0.06
            ? Palette.cream3
            : Palette.bark15,
      );
    }
  }

  @override
  bool shouldRepaint(_LevelStars old) => old.t != t || old.level != level;
}

/// Gold stars twinkling round the banner in turn, on whole logical pixels.
class _Stars extends CustomPainter {
  _Stars(this.t);

  final double t;

  static const _spots = [
    Offset(0.08, 0.3),
    Offset(0.92, 0.25),
    Offset(0.16, 0.85),
    Offset(0.86, 0.8),
    Offset(0.5, 0.02),
    Offset(0.3, 0.05),
    Offset(0.72, 0.95),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    if (t < 0.1) return;
    final paint = Paint()..isAntiAlias = false;
    const p = 4.0;
    for (final (i, s) in _spots.indexed) {
      final k = math.sin((t * 5 - i * 0.45) * math.pi);
      if (k <= 0.1) continue;
      final c = Offset(
        (s.dx * size.width / p).roundToDouble() * p,
        (s.dy * size.height / p).roundToDouble() * p,
      );
      paint.color = Palette.cream3;
      canvas.drawRect(Rect.fromLTWH(c.dx, c.dy, p, p), paint);
      if (k > 0.55) {
        paint.color = Palette.bark15;
        for (final d in const [
          Offset(-p, 0),
          Offset(p, 0),
          Offset(0, -p),
          Offset(0, p),
        ]) {
          canvas.drawRect(Rect.fromLTWH(c.dx + d.dx, c.dy + d.dy, p, p), paint);
        }
      }
    }
  }

  @override
  bool shouldRepaint(_Stars old) => old.t != t;
}
