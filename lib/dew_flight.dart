import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'art/palette.dart';
import 'bank.dart';

/// A milestone's dewdrops flying into the bank as it's collected: they
/// burst up out of the pill's dewdrop ([from]) in a little fan, hang a
/// beat, then are pulled in along an arc to the bank's ([to]), one just
/// after another ([stagger]), speeding up, swelling and then shrinking as
/// they arrive, a short trail of cream pixels behind each. Each landing
/// calls [onLand] (the bank counts it in and bumps), and the last
/// [onDone]. Drawn over everything, in global coordinates, ignoring touch.
class DewFlight extends StatefulWidget {
  const DewFlight({
    required this.from,
    required this.to,
    required this.drops,
    required this.onLand,
    required this.onDone,
    super.key,
  });

  /// Where they burst from and fly to, on the screen.
  final Offset from;
  final Offset to;

  /// How many fly ([dropsFor]).
  final int drops;

  /// A drop has reached the bank (which, from 0).
  final ValueChanged<int> onLand;

  /// The last has landed.
  final VoidCallback onDone;

  /// How long each takes, burst and flight.
  static const travel = Duration(milliseconds: 720);

  /// Between one setting off and the next.
  static const stagger = Duration(milliseconds: 65);

  /// The share of [travel] spent bursting out and hanging.
  static const burstShare = 0.3;

  /// How far they burst out of the pill.
  static const burstReach = 26.0;

  /// The most that fly, however much it pays.
  static const most = 8;

  /// How many fly for [dew]: one a dewdrop, up to [most].
  static int dropsFor(int dew) => dew.clamp(1, most);

  /// How long they all take.
  static Duration timeFor(int drops) => travel + stagger * (drops - 1);

  /// Which way drop [i] of [n] bursts: fanned out over the top, the
  /// middle one straight up.
  static double angleOf(int i, int n) {
    if (n == 1) return -math.pi / 2;
    return -math.pi / 2 + (i / (n - 1) - 0.5) * math.pi * 0.85;
  }

  /// Where drop [i] of [n] is [p] (0 to 1) along its way from [from] to
  /// [to], and how big it's drawn.
  static (Offset, double) at(Offset from, Offset to, int i, int n, double p) {
    final angle = angleOf(i, n);
    final reach = burstReach * (i.isEven ? 1.0 : 0.75);
    final burst = from + Offset(math.cos(angle), math.sin(angle)) * reach;
    if (p < burstShare) {
      final t = Curves.easeOutCubic.transform(p / burstShare);
      return (Offset.lerp(from, burst, t)!, 0.5 + 0.8 * t);
    }
    final t = Curves.easeInCubic.transform((p - burstShare) / (1 - burstShare));
    // An arc up and over: its bend above the higher end.
    final bend = Offset(
      burst.dx + (to.dx - burst.dx) * 0.25,
      math.min(burst.dy, to.dy) - 34,
    );
    final u = 1 - t;
    final point = burst * (u * u) + bend * (2 * u * t) + to * (t * t);
    return (point, 1.3 - 0.6 * t);
  }

  @override
  State<DewFlight> createState() => _DewFlightState();
}

class _DewFlightState extends State<DewFlight>
    with SingleTickerProviderStateMixin {
  late final _clock = AnimationController(
    vsync: this,
    duration: DewFlight.timeFor(widget.drops),
  );
  var _landed = 0;

  @override
  void initState() {
    super.initState();
    _clock
      ..addListener(_land)
      ..forward().whenComplete(() {
        _land(all: true);
        widget.onDone();
      });
  }

  /// Calls [DewFlight.onLand] for each drop that's arrived.
  void _land({bool all = false}) {
    while (_landed < widget.drops && (all || _progress(_landed) >= 1)) {
      widget.onLand(_landed++);
    }
  }

  /// How far along drop [i] is, 0 to 1.
  double _progress(int i) {
    final ms = _clock.value * DewFlight.timeFor(widget.drops).inMilliseconds;
    final start = i * DewFlight.stagger.inMilliseconds;
    return ((ms - start) / DewFlight.travel.inMilliseconds).clamp(0.0, 1.0);
  }

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: AnimatedBuilder(
      animation: _clock,
      builder: (context, _) {
        final n = widget.drops;
        final drops = <Widget>[];
        final trail = <(Offset, double)>[];
        for (var i = 0; i < n; i++) {
          final p = _progress(i);
          if (p >= 1) continue;
          final (at, scale) = DewFlight.at(widget.from, widget.to, i, n, p);
          if (p > DewFlight.burstShare) {
            for (final (k, back) in const [0.035, 0.07, 0.105].indexed) {
              final (behind, _) = DewFlight.at(
                widget.from,
                widget.to,
                i,
                n,
                math.max(DewFlight.burstShare, p - back),
              );
              trail.add((behind, 0.7 - 0.2 * k));
            }
          }
          drops.add(
            Positioned(
              left: at.dx,
              top: at.dy,
              child: FractionalTranslation(
                translation: const Offset(-0.5, -0.5),
                child: Transform.scale(
                  scale: scale,
                  child: const DewIcon(size: 15),
                ),
              ),
            ),
          );
        }
        return Stack(
          children: [
            Positioned.fill(child: CustomPaint(painter: _Trail(trail))),
            ...drops,
          ],
        );
      },
    ),
  );
}

/// The cream pixels trailing each drop.
class _Trail extends CustomPainter {
  _Trail(this.specks);
  final List<(Offset, double)> specks;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..isAntiAlias = false;
    for (final (at, alpha) in specks) {
      paint.color = Palette.cream3.withValues(alpha: alpha);
      final s = 2 + 1.5 * alpha;
      canvas.drawRect(Rect.fromCenter(center: at, width: s, height: s), paint);
    }
  }

  @override
  bool shouldRepaint(_Trail old) => true;
}
