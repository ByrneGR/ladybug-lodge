import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'art/palette.dart';
import 'pixel_sprite.dart';
import 'scene/bug_note.dart';
import 'world/critters.dart';

/// How long a bug's grow-up intro runs.
const growUpIntroDuration = Duration(milliseconds: 4400);

/// What the intro says about a stage, by how it gets about: "Takes to
/// the sky!", "Trying its wings!", "Ready to explore!".
String growUpTagline(CritterStage stage) => switch (stage.flight) {
  CritterFlight.fly => 'Takes to the sky!',
  CritterFlight.flutter => 'Trying its wings!',
  CritterFlight.none => 'Ready to explore!',
};

/// When a bug grows up a stage, its growth chart, as a doorframe's: the
/// jar dims and a walnut height chart rises, a pencil line for each stage
/// it's been; it stands against it in color by its old line, looks up,
/// wiggles harder and harder, and molts as a real ladybug does: its old
/// skin splits down its back and the two halves pop off and tumble away
/// in a puff of moss, and it shakes itself out and stretches up to its
/// new size. A pencil draws its new line and writes its stage by it; a
/// paper tag drops in and its name is rubber-stamped on it with its stage
/// and kind, then a tagline by how it gets about ([growUpTagline]); it
/// winks and the chart sinks away. Never a silhouette, a glow, a flash or
/// a flicker between its old and new looks. A tap skips ahead; [onDone]
/// runs as it ends. Not played with Reduce Motion.
class GrowUpIntro extends StatefulWidget {
  const GrowUpIntro({
    required this.name,
    required this.type,
    required this.from,
    required this.to,
    required this.onDone,
    super.key,
  });

  /// The bug's own name ("Dotty").
  final String name;
  final CritterType type;

  /// The stage it grew out of, and into.
  final CritterStage from, to;
  final VoidCallback onDone;

  /// When its old skin splits and pops off, as a share of the intro.
  static const splitAt = 0.3;

  /// When the pencil draws its new line, and finishes.
  static const markFrom = 0.46, markTo = 0.54;

  /// When its name is stamped on the tag.
  static const stampAt = 0.62;

  /// When the chart sinks away.
  static const outFrom = 0.9;

  /// Which pose its old self shows at [t]: standing, looking up at the
  /// chart, then crouched as it wiggles.
  static CritterPose oldPoseAt(double t) {
    if (t < 0.17) return CritterPose.rest;
    if (t < 0.23) return CritterPose.curious;
    return CritterPose.crouch;
  }

  /// Which pose its new self shows at [t]: surprised out of its old skin,
  /// stretching up as it grows, beaming, a wink near the end.
  static CritterPose poseAt(double t) {
    if (t < splitAt + 0.05) return CritterPose.surprised;
    if (t < splitAt + 0.13) return CritterPose.stretch;
    if (t < splitAt + 0.15) return CritterPose.squash;
    if (t >= 0.76 && t < 0.84) return CritterPose.wink;
    return CritterPose.happy;
  }

  @override
  State<GrowUpIntro> createState() => _GrowUpIntroState();
}

class _GrowUpIntroState extends State<GrowUpIntro>
    with SingleTickerProviderStateMixin {
  late final _time = AnimationController(
    vsync: this,
    duration: growUpIntroDuration,
  )..addListener(_beats);
  bool _done = false;
  double _last = 0;

  @override
  void initState() {
    super.initState();
    _time.forward().whenComplete(_finish);
  }

  /// Haptics on the beats: the chart, the molt, the pencil, the stamp.
  void _beats() {
    final t = _time.value;
    bool crossed(double at) => _last < at && t >= at;
    if (crossed(0.06)) HapticFeedback.lightImpact();
    if (crossed(GrowUpIntro.splitAt)) HapticFeedback.heavyImpact();
    if (crossed(GrowUpIntro.markFrom)) HapticFeedback.selectionClick();
    if (crossed(GrowUpIntro.stampAt)) HapticFeedback.mediumImpact();
    _last = t;
  }

  void _finish() {
    if (_done || !mounted) return;
    _done = true;
    widget.onDone();
  }

  @override
  void dispose() {
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final stage = stageLabel(widget.to);
    final ratio = MediaQuery.devicePixelRatioOf(context);
    return Semantics(
      liveRegion: true,
      label: '${widget.name} grew up into a $stage ${widget.type.name}!',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _finish,
        child: LayoutBuilder(
          builder: (context, box) {
            final chart = _Chart(box.biggest, ratio, widget.type);
            return AnimatedBuilder(
              animation: _time,
              builder: (context, _) => _scene(chart, _time.value),
            );
          },
        ),
      ),
    );
  }

  Widget _scene(_Chart chart, double t) {
    double phase(double from, double to) =>
        ((t - from) / (to - from)).clamp(0.0, 1.0);
    const split = GrowUpIntro.splitAt;
    const stamp = GrowUpIntro.stampAt;
    final size = chart.screen;
    final from = widget.from, to = widget.to;
    final dim = phase(0, 0.08) * (1 - phase(0.94, 1));
    // The chart rises from below and sinks away at the end.
    final rise = Curves.easeOutBack.transform(phase(0.02, 0.14));
    final sink = Curves.easeInCubic.transform(phase(GrowUpIntro.outFrom, 0.99));
    final drop = (1 - rise) * size.height * 0.8 + sink * size.height;
    // The stamp's thud nudges everything down a little.
    final thud = t < stamp ? 0.0 : math.exp(-(t - stamp) * 40) * 5;
    final shift = Offset(0, drop + thud);
    // Its old self wiggles harder and harder till its skin splits.
    final wiggle = phase(0.23, split);
    final wiggleX = math.sin(t * 180) * 4 * wiggle * wiggle;
    // Its old skin's halves pop apart and tumble down off the screen.
    final fly = phase(split, split + 0.2);
    // Its new self grows from its old size to its new, shaking itself out.
    final grow = Curves.easeOutBack.transform(
      phase(split + 0.04, split + 0.13),
    );
    final shakeOut = phase(split + 0.15, split + 0.21);
    final shakeX = shakeOut > 0 && shakeOut < 1
        ? math.sin(shakeOut * math.pi * 6) * 5 * (1 - shakeOut)
        : 0.0;
    final oldScale = chart.pixel(from) / chart.pixel(to);
    final mark = phase(GrowUpIntro.markFrom, GrowUpIntro.markTo);
    final label = phase(GrowUpIntro.markTo, GrowUpIntro.markTo + 0.04);
    final tagIn = Curves.easeOutBack.transform(phase(0.55, 0.6));
    final stampIn = phase(stamp - 0.03, stamp);
    final tagline = Curves.elasticOut.transform(phase(0.68, 0.8));
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned.fill(
          child: ColoredBox(
            color: Palette.chitin0.withValues(alpha: 0.72 * dim),
          ),
        ),
        Positioned.fill(
          child: Transform.translate(
            offset: shift,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned.fill(
                  child: CustomPaint(
                    painter: _ChartPainter(
                      chart: chart,
                      from: from,
                      to: to,
                      mark: mark,
                      label: label,
                    ),
                  ),
                ),
                if (t < split)
                  chart.place(
                    from,
                    Transform.translate(
                      offset: Offset(wiggleX, 0),
                      child: _portrait(from, GrowUpIntro.oldPoseAt(t), chart),
                    ),
                  )
                else ...[
                  chart.place(
                    to,
                    Transform.translate(
                      offset: Offset(shakeX, 0),
                      child: Transform.scale(
                        scale: oldScale + (1 - oldScale) * grow,
                        alignment: chart.footAlignment(to),
                        child: _portrait(to, GrowUpIntro.poseAt(t), chart),
                      ),
                    ),
                  ),
                  if (fly < 1) ...[
                    for (final side in const [-1.0, 1.0])
                      chart.place(
                        from,
                        Transform.translate(
                          offset: Offset(
                            side * fly * size.width * 0.45,
                            -160 * fly + 900 * fly * fly,
                          ),
                          child: Transform.rotate(
                            angle: side * fly * math.pi * 1.4,
                            child: Opacity(
                              opacity: 1 - phase(split + 0.12, split + 0.2),
                              child: ClipPath(
                                clipper: _SplitHalf(left: side < 0),
                                child: ColorFiltered(
                                  colorFilter: ColorFilter.mode(
                                    Palette.cream3.withValues(alpha: 0.5),
                                    BlendMode.srcATop,
                                  ),
                                  child: _portrait(
                                    from,
                                    CritterPose.crouch,
                                    chart,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    Positioned.fill(
                      child: IgnorePointer(
                        child: CustomPaint(
                          painter: _Specks(
                            from: Offset(size.width / 2, chart.footY),
                            share: fly,
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
                Positioned.fill(
                  child: IgnorePointer(
                    child: CustomPaint(
                      painter: _ChartPainter(
                        chart: chart,
                        from: from,
                        to: to,
                        mark: mark,
                        label: label,
                        pencil: true,
                      ),
                    ),
                  ),
                ),
                // The paper tag, then the stamp on it.
                Positioned(
                  left: 0,
                  right: 0,
                  top: chart.footY + 14 + (1 - tagIn) * 60,
                  child: Opacity(
                    opacity: phase(0.55, 0.57),
                    child: Center(
                      child: Transform.rotate(
                        angle: -0.06,
                        child: _Tag(
                          stamped: stampIn,
                          name: widget.name.toUpperCase(),
                          stage: '${stageLabel(to)} ${widget.type.name}'
                              .toUpperCase(),
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  top: chart.footY + 150,
                  child: Center(
                    child: Transform.scale(
                      scale: tagline,
                      child: _Chip(growUpTagline(to)),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _portrait(CritterStage stage, CritterPose pose, _Chart chart) {
    final shown = stage.shown(pose);
    return PixelSprite(
      asset: 'assets/images/${stage.look.sprite}',
      size: stage.size,
      frames: stage.poses.length,
      frame: math.max(0, stage.poses.indexOf(shown)),
      zoom: chart.zoomOf(stage),
    );
  }
}

/// Where the chart and the bug go on the screen, and how big each stage
/// is drawn: each stage a size up, so its line is higher than the last.
class _Chart {
  _Chart(this.screen, this.ratio, this.type);

  final Size screen;
  final double ratio;
  final CritterType type;

  /// The row the bug stands on.
  double get footY => screen.height * 0.6;

  /// The board's top, and its sides.
  double get top => screen.height * 0.08;
  double get width => math.min(screen.width * 0.84, 360);
  double get left => (screen.width - width) / 2;

  /// About how many logical pixels one of [stage]'s pixels is drawn.
  double zoomOf(CritterStage stage) {
    final k = math.max(0, type.stages.indexOf(stage) - type.firstAfterEgg);
    final wide = screen.width * 0.95 / stage.size.width;
    final tall = (footY - top - 40) / headHeight(stage);
    return math.min(3.0 + 0.9 * k, math.min(wide, tall));
  }

  /// One of [stage]'s pixels, as drawn: whole physical pixels.
  double pixel(CritterStage stage) =>
      math.max(1, (zoomOf(stage) * ratio).round()) / ratio;

  /// How far the top of [stage]'s head is above its feet, in its pixels.
  double headHeight(CritterStage stage) =>
      stage.foot.dy - (stage.head?.dy ?? stage.size.height * 0.2);

  /// The row of [stage]'s line: the top of its head, drawn.
  double markY(CritterStage stage) => footY - headHeight(stage) * pixel(stage);

  /// [child], [stage]'s sprite, placed with its feet on the chart's foot.
  Widget place(CritterStage stage, Widget child) {
    final p = pixel(stage);
    return Positioned(
      left: screen.width / 2 - stage.foot.dx * p,
      top: footY - stage.foot.dy * p,
      child: child,
    );
  }

  /// [stage]'s feet, as an alignment in its sprite, to grow from.
  Alignment footAlignment(CritterStage stage) => Alignment(
    stage.foot.dx / stage.size.width * 2 - 1,
    stage.foot.dy / stage.size.height * 2 - 1,
  );
}

/// The walnut height chart: a board with a ruler's ticks, a pencil line
/// and its stage's name for each stage the bug has been, a faint dashed
/// one with a "?" for each to come, and the new one being drawn ([mark],
/// the pencil going along it) and labelled ([label]).
class _ChartPainter extends CustomPainter {
  const _ChartPainter({
    required this.chart,
    required this.from,
    required this.to,
    required this.mark,
    required this.label,
    this.pencil = false,
  });

  final _Chart chart;
  final CritterStage from, to;
  final double mark, label;

  /// Whether this paints only the pencil, over the bug.
  final bool pencil;

  static const _pencil = Palette.chitin2;

  @override
  void paint(Canvas canvas, Size size) {
    if (pencil) {
      final at = chart.type.stages.indexOf(to);
      if (mark > 0 && mark < 1) {
        _drawPencil(canvas, _along(mark), chart.markY(chart.type.stages[at]));
      }
      return;
    }
    final left = chart.left, right = chart.left + chart.width;
    final bottom = chart.footY + 6;
    final board = RRect.fromLTRBR(
      left,
      chart.top,
      right,
      bottom,
      const Radius.circular(6),
    );
    canvas.drawRRect(board.inflate(4), Paint()..color = Palette.wood1);
    canvas.drawRRect(board, Paint()..color = Palette.wood10);
    // Grain.
    final grain = Paint()
      ..color = Palette.wood8
      ..strokeWidth = 1.5
      ..style = PaintingStyle.stroke;
    for (var i = 1; i < 7; i++) {
      final x = left + chart.width * i / 7;
      final path = Path()..moveTo(x, chart.top);
      for (var y = chart.top; y <= bottom; y += 20) {
        path.lineTo(x + math.sin(y / 37 + i) * 3, y);
      }
      canvas.drawPath(path, grain);
    }
    // A ruler's ticks down its left side.
    final tick = Paint()
      ..color = Palette.cream2
      ..strokeWidth = 2;
    var n = 0;
    for (var y = bottom - 6; y > chart.top + 8; y -= 12, n++) {
      final long = n % 5 == 0;
      canvas.drawLine(
        Offset(left + 6, y),
        Offset(left + (long ? 26 : 16), y),
        tick,
      );
    }
    // A nail it hangs from.
    canvas.drawCircle(
      Offset(left + chart.width / 2, chart.top + 12),
      4,
      Paint()..color = Palette.wood1,
    );
    // The stages' lines.
    final stages = chart.type.stages;
    final at = stages.indexOf(to);
    for (var i = chart.type.firstAfterEgg; i < stages.length; i++) {
      final stage = stages[i];
      final y = chart.markY(stage);
      if (i < at) {
        _line(canvas, y, 1, solid: true);
        _write(canvas, stageLabel(stage), y, 1);
      } else if (i == at) {
        _line(canvas, y, mark, solid: true);
        _write(canvas, stageLabel(stage), y, label);
      } else {
        _line(canvas, y, 1, solid: false);
        _write(canvas, '?', y, 0.5);
      }
    }
  }

  double _along(double share) => chart.left + 30 + (chart.width - 44) * share;

  void _line(Canvas canvas, double y, double share, {required bool solid}) {
    if (share <= 0) return;
    final paint = Paint()
      ..color = _pencil.withValues(alpha: solid ? 0.9 : 0.35)
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    final start = chart.left + 30, end = _along(share);
    if (solid) {
      // A hand-drawn wobble.
      final path = Path()..moveTo(start, y);
      for (var x = start; x <= end; x += 8) {
        path.lineTo(x, y + math.sin(x / 13) * 0.8);
      }
      canvas.drawPath(path, paint..style = PaintingStyle.stroke);
      return;
    }
    for (var x = start; x < end; x += 14) {
      canvas.drawLine(Offset(x, y), Offset(math.min(x + 7, end), y), paint);
    }
  }

  void _write(Canvas canvas, String text, double y, double opacity) {
    if (opacity <= 0) return;
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: _pencil.withValues(alpha: opacity),
          fontSize: 15,
          fontStyle: FontStyle.italic,
          fontWeight: FontWeight.w700,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    painter.paint(
      canvas,
      Offset(chart.left + chart.width - 12 - painter.width, y - 21),
    );
  }

  /// A pencil writing at ([x], [y]), leaning back over its line.
  void _drawPencil(Canvas canvas, double x, double y) {
    canvas.save();
    canvas.translate(x, y);
    canvas.rotate(-math.pi / 5);
    canvas.scale(1.4);
    final w = 10.0;
    canvas.drawPath(
      Path()
        ..moveTo(0, 0)
        ..lineTo(-w / 2, -14)
        ..lineTo(w / 2, -14)
        ..close(),
      Paint()..color = Palette.cream2,
    );
    canvas.drawPath(
      Path()
        ..moveTo(0, 0)
        ..lineTo(-2, -5)
        ..lineTo(2, -5)
        ..close(),
      Paint()..color = Palette.chitin0,
    );
    canvas.drawRect(
      Rect.fromLTRB(-w / 2, -60, w / 2, -14),
      Paint()..color = Palette.glow3,
    );
    canvas.drawRect(
      Rect.fromLTRB(-w / 2, -66, w / 2, -60),
      Paint()..color = Palette.cream0,
    );
    canvas.drawRRect(
      RRect.fromLTRBR(-w / 2, -76, w / 2, -66, const Radius.circular(3)),
      Paint()..color = Palette.blush1,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_ChartPainter old) =>
      old.mark != mark ||
      old.label != label ||
      old.pencil != pencil ||
      old.chart != chart;
}

/// One half of a sprite split down its middle along a zigzag: the old
/// skin splitting down its back.
class _SplitHalf extends CustomClipper<Path> {
  const _SplitHalf({required this.left});

  final bool left;

  @override
  Path getClip(Size size) {
    final mid = size.width / 2;
    final path = Path()..moveTo(left ? 0 : size.width, 0);
    path.lineTo(mid, 0);
    const teeth = 8;
    for (var i = 1; i <= teeth; i++) {
      final x = mid + (i.isOdd ? 4.0 : -4.0);
      path.lineTo(x, size.height * i / teeth);
    }
    path
      ..lineTo(left ? 0 : size.width, size.height)
      ..close();
    return path;
  }

  @override
  bool shouldReclip(_SplitHalf old) => old.left != left;
}

/// Specks of moss puffed out from its feet as its old skin pops off.
class _Specks extends CustomPainter {
  const _Specks({required this.from, required this.share});

  final Offset from;
  final double share;

  static const _colors = [
    Palette.turf2,
    Palette.turf4,
    Palette.turf5,
    Palette.moss9,
  ];

  @override
  void paint(Canvas canvas, Size size) {
    if (share <= 0 || share >= 1) return;
    final random = math.Random(11);
    final paint = Paint()..isAntiAlias = false;
    for (var i = 0; i < 22; i++) {
      final angle = math.pi + random.nextDouble() * math.pi;
      final speed = 120 + random.nextDouble() * 200;
      final x = from.dx + math.cos(angle) * speed * share;
      final y = from.dy + math.sin(angle) * speed * share + 260 * share * share;
      final side = 4.0 + random.nextInt(3) * 2;
      paint.color = _colors[i % _colors.length].withValues(alpha: 1 - share);
      canvas.drawRect(Rect.fromLTWH(x, y, side, side), paint);
    }
  }

  @override
  bool shouldRepaint(_Specks old) => old.share != share || old.from != from;
}

/// The paper tag its name is stamped on: cream paper with a string hole,
/// and once [stamped] (a share: the stamp coming down), its name and its
/// stage and kind in red ink in a double box.
class _Tag extends StatelessWidget {
  const _Tag({required this.stamped, required this.name, required this.stage});

  final double stamped;
  final String name, stage;

  @override
  Widget build(BuildContext context) {
    final ink = Palette.shell2;
    final down = Curves.easeIn.transform(stamped);
    return Container(
      padding: const EdgeInsets.fromLTRB(26, 12, 18, 12),
      decoration: BoxDecoration(
        color: Palette.cream3,
        borderRadius: BorderRadius.circular(6),
        boxShadow: const [
          BoxShadow(
            color: Color(0x66000000),
            blurRadius: 8,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 10,
            height: 10,
            margin: const EdgeInsets.only(right: 14),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: Palette.cream0, width: 2),
            ),
          ),
          Opacity(
            opacity: stamped <= 0 ? 0 : (stamped < 1 ? 0.25 : 0.95),
            child: Transform.scale(
              scale: 1.7 - 0.7 * down,
              child: Transform.rotate(
                angle: 0.04,
                child: Container(
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    border: Border.all(color: ink, width: 3),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      border: Border.all(color: ink, width: 1.5),
                      borderRadius: BorderRadius.circular(2),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          name,
                          style: TextStyle(
                            color: ink,
                            fontSize: 34,
                            height: 1.1,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 3,
                          ),
                        ),
                        Text(
                          stage,
                          style: TextStyle(
                            color: ink,
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 2.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A little tag: dark on gold.
class _Chip extends StatelessWidget {
  const _Chip(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
    decoration: BoxDecoration(
      color: Palette.glow3,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: Palette.chitin0, width: 2.5),
    ),
    child: Text(
      text,
      style: const TextStyle(
        color: Palette.chitin0,
        fontWeight: FontWeight.w800,
        fontSize: 15,
        letterSpacing: 0.5,
      ),
    ),
  );
}
