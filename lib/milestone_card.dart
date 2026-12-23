import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'art/palette.dart';
import 'bank.dart';
import 'dust_away.dart';
import 'field_book_view.dart';
import 'world/long_wait.dart';
import 'world/milestones.dart';
import 'world/stats.dart';

/// The milestone on show (`docs/milestones-plan.md`): a box, what to do
/// and a hint how, with its rewards (the caretaker level is `LevelBadge`'s).
///
/// Done, it plays its moment in place ([doneTime], `_Pill`): the pill
/// bounces and glows gold, its box pops and a tick draws itself in with a
/// burst of sparkles, its title is struck through in pen, it says "Done!"
/// and a shine sweeps across it. Then [collectAfter] later it collects
/// itself ([onCollect], given where its dewdrop is, so the screen can fly
/// the drops from there into the bank), so the player sees the reward land
/// without stopping to tap; a tap collects it at once. It only counts down
/// while it's built, so a pill hidden behind a card or the shop waits to
/// be seen, and plays its moment as it shows. Collected, it shrinks off
/// toward the bank as the next drops in ([swapTime]). Tapped before it's done, it opens
/// its help ([MilestoneHelp]): how to do it, step by step. With Reduce
/// Motion it just changes.
class MilestoneCard extends StatefulWidget {
  const MilestoneCard({
    required this.milestones,
    required this.bug,
    this.food = 'food',
    this.short,
    this.wait,
    this.rests = false,
    this.dusted = false,
    this.onDusted,
    required this.onCollect,
    this.onDemo,
    super.key,
  });

  /// Shows the one on show's demo (`lib/demo/`), from its help; null if it
  /// has none.
  final VoidCallback? onDemo;

  /// How long the one on show waits on time, if it's a long wait
  /// ([LongWait.of]): it steps aside for an "all caught up for now" pill,
  /// and a tap says the jar keeps going while the player's away, so come
  /// back later (no clock: [LongWait.later]).
  final Duration? wait;

  /// The stat the bug is short of to grow up, for the one on show to be
  /// about filling it (`QuestQueue.showing`); null for none.
  final Stat? short;

  /// Whether the one on show can't be done yet, and nothing shows in its
  /// place (`QuestQueue.showing`).
  final bool rests;

  /// Whether the caught-up pill has had its say and blown away, so nothing
  /// shows till there's a quest again. The screen keeps it ([onDusted]), as
  /// this is taken down whenever a card or the shop opens.
  final bool dusted;

  /// The caught-up pill has just blown away ([DustAway]).
  final VoidCallback? onDusted;

  final Milestones milestones;

  /// The name of the bug it's about (the first), once it has one.
  final String? bug;

  /// The food the first bug's kind loves (a plant's name).
  final String food;

  /// Collects the one on show; `from` is where its dewdrop is on the
  /// screen (global), for the drops to fly from, or null.
  final void Function(Rect? from) onCollect;

  /// What a crossed-off one says while it waits to collect itself.
  static const doneHint = 'Done!';

  /// How long a done one shows before it collects itself: a beat
  /// ([doneDelay]), its moment ([doneTime]) and a breath to take it in.
  static const collectAfter = Duration(milliseconds: 1750);

  /// How long after it's done its moment starts, so a sheet closing over
  /// it (Scout's letter, say) is gone and the eye's on it.
  static const doneDelay = Duration(milliseconds: 350);

  /// How long its moment plays as it's done.
  static const doneTime = Duration(milliseconds: 1150);

  /// How long one collected takes to leave and the next to drop in.
  static const swapTime = Duration(milliseconds: 750);

  /// How long the caught-up pill shows, its drop in ([swapTime]) and a
  /// moment to read it, before it crumbles into dust.
  static const caughtUpFor = Duration(seconds: 3);

  /// How solid the pill is while its milestone isn't done: a little
  /// see-through, so the window's view shows behind it. Done, it's solid.
  static const pendingAlpha = 0.83;

  /// What a screen reader adds to one not done yet.
  static const helpHint = 'Tap for how to do it';

  /// How wide it is, always: a small pill, not a panel, the same width
  /// whatever it says, so nothing shifts as it's done or the next comes.
  static const width = 260.0;

  static const _ink = Palette.wood2;
  static const _soft = Palette.wood10;

  @override
  State<MilestoneCard> createState() => _MilestoneCardState();
}

class _MilestoneCardState extends State<MilestoneCard> {
  /// The done milestone counting down to collect itself, if any.
  Milestone? _waitingOn;
  Timer? _collect;

  /// Each pill's dewdrop, to fly the drops from.
  final _dewKeys = <Milestone, GlobalKey>{};

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(MilestoneCard old) {
    super.didUpdateWidget(old);
    final was = old.milestones.current;
    if (was != widget.milestones.current) {
      _dewKeys.removeWhere((m, _) => m != was);
    }
    _sync();
  }

  /// Starts the countdown once the one on show is done; a new one (done
  /// before it showed, say) starts its own.
  void _sync() {
    final m = widget.milestones;
    final due = m.ready ? m.current : null;
    if (due == _waitingOn) return;
    _collect?.cancel();
    _collect = null;
    _waitingOn = due;
    if (due == null) return;
    _collect = Timer(MilestoneCard.collectAfter, () {
      _collect = null;
      if (mounted) widget.onCollect(_dewRect());
    });
  }

  /// The caught-up pill's blown away, unless a quest has since come back.
  void _dusted() {
    final m = widget.milestones;
    if (m.current == null || (!m.ready && widget.wait != null)) {
      widget.onDusted?.call();
    }
  }

  void _collectNow() {
    _collect?.cancel();
    _collect = null;
    widget.onCollect(_dewRect());
  }

  /// Where the pill's dewdrop is on the screen, or null.
  Rect? _dewRect() {
    final m = widget.milestones.current;
    final box = m == null ? null : _dewKeys[m]?.currentContext;
    final r = box?.findRenderObject();
    if (r is! RenderBox || !r.attached || !r.hasSize) return null;
    return r.localToGlobal(Offset.zero) & r.size;
  }

  @override
  void dispose() {
    _collect?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final milestones = widget.milestones;
    final bug = widget.bug;
    final food = widget.food;
    final m = milestones.current;
    final still =
        MediaQuery.reduceMotionOf(context) ||
        MediaQuery.disableAnimationsOf(context);
    final ready = milestones.ready;
    final short = ready ? null : widget.short;
    final wait = ready ? null : widget.wait;
    final caughtUp = m == null || wait != null;
    final gone =
        (caughtUp && widget.dusted) || (m != null && !ready && widget.rests);
    final Key key = gone
        ? const ValueKey('dusted')
        : m == null
        ? const ValueKey('caughtUp')
        : wait != null
        ? const ValueKey('waiting')
        : ValueKey(m);
    final shown = ConstrainedBox(
      key: key,
      constraints: const BoxConstraints.tightFor(width: MilestoneCard.width),
      child: gone
          ? const SizedBox.shrink()
          : m == null
          ? _CaughtUpPill(
              still: still,
              onGone: _dusted,
              onTap: () => CaughtUpHelp.show(context),
            )
          : wait != null
          ? _CaughtUpPill(
              still: still,
              onGone: _dusted,
              title: LongWait.title,
              hint: LongWait.hint,
              onTap: () => CaughtUpHelp.show(
                context,
                title: LongWait.title,
                lines: LongWait.lines(m, wait, bug),
              ),
            )
          : _Pill(
              milestone: m,
              ready: ready,
              bug: bug,
              food: food,
              short: short,
              dewKey: _dewKeys.putIfAbsent(m, GlobalKey.new),
              still: still,
              onTap: ready
                  ? _collectNow
                  : () => MilestoneHelp.show(
                      context,
                      milestone: m,
                      bug: bug,
                      food: food,
                      short: short,
                      onDemo: widget.onDemo,
                    ),
            ),
    );
    return Semantics(
      liveRegion: !gone,
      button: !gone,
      label: gone
          ? null
          : m == null
          ? '${CaughtUpHelp.title}. ${CaughtUpHelp.hint}. '
                '${MilestoneCard.helpHint}'
          : wait != null
          ? '${LongWait.title}. ${LongWait.hint}. ${MilestoneCard.helpHint}'
          : ready
          ? '${m.titleFor(bug, food: food, short: short)}, done'
          : '${m.titleFor(bug, food: food, short: short)}. ${m.hintFor(bug, food: food, short: short)}. '
                '${MilestoneCard.helpHint}',
      excludeSemantics: true,
      child: still
          ? shown
          : AnimatedSwitcher(
              duration: MilestoneCard.swapTime,
              transitionBuilder: (child, animation) => AnimatedBuilder(
                animation: animation,
                child: child,
                builder: (context, child) => child!.key == key
                    ? _arriving(animation.value, child)
                    : _leaving(animation.value, child),
              ),
              child: shown,
            ),
    );
  }

  /// The next one dropping in from above with a little overshoot, once
  /// the last has mostly gone.
  static Widget _arriving(double v, Widget child) {
    final t = const Interval(0.4, 1).transform(v);
    final pop = Curves.easeOutBack.transform(t);
    return Opacity(
      opacity: const Interval(0.4, 0.62).transform(v),
      child: Transform.translate(
        offset: Offset(0, -18 * (1 - pop)),
        child: Transform.scale(scale: 0.7 + 0.3 * pop, child: child),
      ),
    );
  }

  /// One collected shrinking off up toward the bank (its value runs from
  /// 1 down): a little swell, then gone in the first half.
  static Widget _leaving(double v, Widget child) {
    final t = 1 - const Interval(0.5, 1).transform(v);
    final swell = math.sin(math.pi * (t / 0.35).clamp(0.0, 1.0)) * 0.05;
    final shrink = Curves.easeInCubic.transform(t);
    return Opacity(
      opacity: 1 - Curves.easeIn.transform(t),
      child: Transform.translate(
        offset: Offset(-26 * shrink, -14 * shrink),
        child: Transform.scale(scale: 1 + swell - 0.45 * shrink, child: child),
      ),
    );
  }
}

/// [a] to [b] of [d] as 0 to 1, through [curve].
double _span(double d, double a, double b, [Curve curve = Curves.linear]) =>
    curve.transform(((d - a) / (b - a)).clamp(0.0, 1.0));

/// Up and back down over 0 to 1.
double _bell(double t) => math.sin(math.pi * t.clamp(0.0, 1.0));

/// One milestone's pill, which plays its done moment in place.
class _Pill extends StatefulWidget {
  const _Pill({
    required this.milestone,
    required this.ready,
    required this.bug,
    required this.food,
    required this.short,
    required this.dewKey,
    required this.still,
    required this.onTap,
  });

  final Milestone milestone;

  final bool ready;
  final String? bug;
  final String food;
  final Stat? short;
  final GlobalKey dewKey;
  final bool still;
  final VoidCallback onTap;

  @override
  State<_Pill> createState() => _PillState();
}

class _PillState extends State<_Pill> with SingleTickerProviderStateMixin {
  late final _done = AnimationController(
    vsync: this,
    duration: MilestoneCard.doneDelay + MilestoneCard.doneTime,
  );

  /// How far through its moment it is, 0 to 1, after its delay.
  double get _shareDone {
    final ms =
        _done.value *
        (MilestoneCard.doneDelay + MilestoneCard.doneTime).inMilliseconds;
    return ((ms - MilestoneCard.doneDelay.inMilliseconds) /
            MilestoneCard.doneTime.inMilliseconds)
        .clamp(0.0, 1.0);
  }

  @override
  void initState() {
    super.initState();
    if (widget.ready) _play();
  }

  @override
  void didUpdateWidget(_Pill old) {
    super.didUpdateWidget(old);
    if (widget.ready && !old.ready) _play();
    if (!widget.ready) _done.value = 0;
  }

  void _play() {
    if (widget.still) {
      _done.value = 1;
    } else {
      _done.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _done.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      AnimatedBuilder(animation: _done, builder: _build);

  Widget _build(BuildContext context, Widget? _) {
    const ink = MilestoneCard._ink;
    const soft = MilestoneCard._soft;
    final m = widget.milestone;
    final bug = widget.bug;
    final food = widget.food;
    final short = widget.short;
    final d = widget.ready ? _shareDone : 0.0;
    final tone = _span(d, 0, 0.18, Curves.easeOut);
    final bounce =
        1 + 0.08 * _bell(_span(d, 0, 0.3)) - 0.025 * _bell(_span(d, 0.3, 0.48));
    final glow = math.max(_bell(_span(d, 0, 0.95)), 0.3 * tone);
    final textPop = _span(d, 0.22, 0.5, Curves.easeOutBack);
    const small = TextStyle(color: soft, fontSize: 11);
    final bold = small.copyWith(color: ink, fontWeight: FontWeight.w700);
    // The hint fades out as "Done!" pops in over it, in its place, so
    // nothing in the pill moves.
    final hint = Stack(
      alignment: Alignment.centerLeft,
      children: [
        Opacity(
          opacity: 1 - _span(d, 0.08, 0.28),
          child: Text(
            m.hintFor(bug, food: food, short: short),
            style: small,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        if (widget.ready)
          Transform.scale(
            scale: 0.6 + 0.4 * textPop,
            alignment: Alignment.centerLeft,
            child: Opacity(
              opacity: textPop.clamp(0.0, 1.0),
              child: Text(
                MilestoneCard.doneHint,
                style: bold.copyWith(color: Palette.wood0),
              ),
            ),
          ),
      ],
    );
    final body = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 5, 14, 4),
          child: Row(
            children: [
              _Box(
                fill: tone,
                scale: d < 0.12
                    ? 1 + 0.45 * _span(d, 0, 0.12, Curves.easeOut)
                    : 1 + 0.45 * (1 - _span(d, 0.12, 0.6, Curves.elasticOut)),
                tick: widget.ready && widget.still
                    ? 1
                    : _span(d, 0.06, 0.32, Curves.easeOutCubic),
              ),
              const SizedBox(width: 7),
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CrossedOutName(
                      name: m.titleFor(bug, food: food, short: short),
                      crossed: _span(d, 0.16, 0.52, Curves.easeInOut),
                      size: 13,
                      color: ink,
                    ),
                    const SizedBox(height: 1),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(child: hint),
                        Text(' · ', style: small),
                        DewIcon(key: widget.dewKey, size: 10),
                        Text('+${m.dew}', style: bold),
                        const SizedBox(width: 5),
                        Text('+${m.exp} exp', style: bold),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
    final pill = Material(
      color: Color.lerp(
        Palette.cream3.withValues(alpha: MilestoneCard.pendingAlpha),
        Palette.cream2,
        tone,
      ),
      shape: StadiumBorder(
        side: BorderSide(
          color: Color.lerp(
            Palette.cream0.withValues(alpha: 0.5),
            Palette.glow3,
            tone,
          )!,
          width: 1 + 0.5 * tone,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: widget.onTap,
        child: Stack(
          children: [
            body,
            Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(
                  painter: _Shine(_span(d, 0.36, 0.86, Curves.easeInOut)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
    return Transform.scale(
      scale: bounce,
      child: DecoratedBox(
        decoration: ShapeDecoration(
          shape: const StadiumBorder(),
          shadows: [
            if (glow > 0)
              BoxShadow(
                color: Palette.glow3.withValues(alpha: 0.6 * glow),
                blurRadius: 4 + 14 * glow,
                spreadRadius: 0.5 + 2 * glow,
              ),
          ],
        ),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            pill,
            Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(painter: _Burst(_span(d, 0.04, 0.7))),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The milestone's box: it fills gold, pops ([scale]) and its tick draws
/// itself in ([tick], 0 to 1).
class _Box extends StatelessWidget {
  const _Box({required this.fill, required this.scale, required this.tick});

  final double fill;
  final double scale;
  final double tick;

  @override
  Widget build(BuildContext context) => Transform.scale(
    scale: scale,
    child: Container(
      width: 15,
      height: 15,
      decoration: BoxDecoration(
        color: Color.lerp(
          Palette.glow3.withValues(alpha: 0),
          Palette.glow3,
          fill,
        ),
        border: Border.all(
          color: Color.lerp(Palette.wood10, Palette.wood2, fill)!,
          width: 1.5,
        ),
        borderRadius: BorderRadius.circular(4),
      ),
      child: CustomPaint(painter: _Tick(tick)),
    ),
  );
}

/// A tick drawn in as a pen stroke, short arm then long.
class _Tick extends CustomPainter {
  const _Tick(this.share);
  final double share;

  @override
  void paint(Canvas canvas, Size size) {
    if (share <= 0) return;
    final s = size.width / 12;
    final path = Path()
      ..moveTo(2.2 * s, 6.2 * s)
      ..lineTo(4.8 * s, 8.8 * s)
      ..lineTo(9.8 * s, 3.2 * s);
    final metric = path.computeMetrics().first;
    canvas.drawPath(
      metric.extractPath(0, metric.length * share.clamp(0.0, 1.0)),
      Paint()
        ..color = Palette.wood2
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_Tick old) => old.share != share;
}

/// Sparkles flung out from the box as it ticks ([share], 0 to 1): a gold
/// ring rushing out and square specks, gold and cream, some crossed like
/// little stars, flying off and shrinking.
class _Burst extends CustomPainter {
  const _Burst(this.share);
  final double share;

  /// How many specks fly.
  static const specks = 10;

  @override
  void paint(Canvas canvas, Size size) {
    if (share <= 0 || share >= 1) return;
    // The box's middle: the padding and half the box in, half the top
    // row down (the pill less its padding).
    final at = Offset(17.5, 5 + (size.height - 9) / 2);
    final out = Curves.easeOutCubic.transform(share);
    final fade = 1 - share;
    canvas.drawCircle(
      at,
      7 + 26 * out,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.5 * fade
        ..color = Palette.glow3.withValues(alpha: 0.85 * fade),
    );
    final paint = Paint()..isAntiAlias = false;
    for (var i = 0; i < specks; i++) {
      final angle = i * 2 * math.pi / specks + 0.3;
      final reach = (i.isEven ? 34.0 : 24.0) * out + 6;
      final c = at + Offset(math.cos(angle), math.sin(angle)) * reach;
      final s = (i.isEven ? 4.0 : 3.0) * (0.4 + 0.6 * fade);
      paint.color = (i % 3 == 0 ? Palette.cream3 : Palette.glow3).withValues(
        alpha: fade,
      );
      canvas.drawRect(Rect.fromCenter(center: c, width: s, height: s), paint);
      if (i.isEven) {
        // A little star: arms a speck long either way.
        canvas
          ..drawRect(
            Rect.fromCenter(center: c, width: s * 3, height: s / 2),
            paint,
          )
          ..drawRect(
            Rect.fromCenter(center: c, width: s / 2, height: s * 3),
            paint,
          );
      }
    }
  }

  @override
  bool shouldRepaint(_Burst old) => old.share != share;
}

/// A shine sweeping across the pill, left to right ([share], 0 to 1): a
/// slanted band of light screened over it.
class _Shine extends CustomPainter {
  const _Shine(this.share);
  final double share;

  @override
  void paint(Canvas canvas, Size size) {
    if (share <= 0 || share >= 1) return;
    final h = size.height;
    const band = 26.0;
    final x = -band - h + (size.width + 2 * (band + h)) * share;
    final path = Path()
      ..moveTo(x + h * 0.5, 0)
      ..lineTo(x + h * 0.5 + band, 0)
      ..lineTo(x - h * 0.5 + band, h)
      ..lineTo(x - h * 0.5, h)
      ..close();
    canvas.drawPath(
      path,
      Paint()
        ..blendMode = BlendMode.screen
        ..shader = LinearGradient(
          colors: [
            Palette.cream3.withValues(alpha: 0),
            Palette.cream3.withValues(alpha: 0.85),
            Palette.cream3.withValues(alpha: 0),
          ],
          stops: const [0, 0.5, 1],
        ).createShader(Rect.fromLTWH(x - h * 0.5, 0, band + h, h)),
    );
  }

  @override
  bool shouldRepaint(_Shine old) => old.share != share;
}

/// How to do a milestone, step by step ([Milestone.stepsFor]): a little
/// paper card over the jar, opened by tapping the milestone before it's
/// done. A tap anywhere, or Got it, closes it.
class MilestoneHelp extends StatelessWidget {
  const MilestoneHelp({
    required this.milestone,
    required this.bug,
    this.food = 'food',
    this.short,
    this.onDemo,
    super.key,
  });

  /// Shows how it's done (`lib/demo/`), once this has closed; null for no
  /// See demo button.
  final VoidCallback? onDemo;

  /// The stat the bug is short of to grow up, if that's what it's about.
  final Stat? short;

  /// What the button says.
  static const seeDemo = 'See demo';

  /// The food the first bug's kind loves (a plant's name).
  final String food;

  final Milestone milestone;

  /// The first bug's name, once it has one.
  final String? bug;

  /// What closes it.
  static const gotIt = 'Got it';

  /// Opens it over the screen.
  static Future<void> show(
    BuildContext context, {
    required Milestone milestone,
    required String? bug,
    String food = 'food',
    Stat? short,
    VoidCallback? onDemo,
  }) {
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
      pageBuilder: (context, _, _) => MilestoneHelp(
        milestone: milestone,
        bug: bug,
        food: food,
        short: short,
        onDemo: onDemo,
      ),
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
    final steps = milestone.stepsFor(bug, food: food, short: short);
    const body = TextStyle(color: _ink, fontSize: 14, height: 1.3);
    return SafeArea(
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 340),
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
                    Text(
                      milestone.titleFor(bug, food: food, short: short),
                      style: const TextStyle(
                        color: _ink,
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 12),
                    for (final (i, step) in steps.indexed)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _StepNumber(i + 1),
                            const SizedBox(width: 10),
                            Expanded(child: Text(step, style: body)),
                          ],
                        ),
                      ),
                    if (onDemo case final demo?)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: SizedBox(
                          width: double.infinity,
                          child: FilledButton.icon(
                            onPressed: () {
                              Navigator.of(context).pop();
                              demo();
                            },
                            style: FilledButton.styleFrom(
                              backgroundColor: Palette.glow3,
                              foregroundColor: _ink,
                              textStyle: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            icon: const Icon(Icons.play_arrow_rounded),
                            label: const Text(seeDemo),
                          ),
                        ),
                      ),
                    Row(
                      children: [
                        const DewIcon(size: 12),
                        Text(
                          ' +${milestone.dew}   +${milestone.exp} exp',
                          style: const TextStyle(
                            color: _soft,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const Spacer(),
                        TextButton(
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
                      ],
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

/// What shows in the milestone's place once every one is collected: the
/// jar is all caught up, and it keeps going while the player's away. It
/// says so for a moment ([MilestoneCard.caughtUpFor]), then crumbles into
/// dust.
class _CaughtUpPill extends StatelessWidget {
  const _CaughtUpPill({
    this.title = CaughtUpHelp.title,
    this.hint = CaughtUpHelp.hint,
    required this.still,
    required this.onGone,
    required this.onTap,
  });

  /// Its title and the line under it: every quest done, or (a long wait,
  /// [LongWait]) done for now.
  final String title;
  final String hint;

  final bool still;
  final VoidCallback onGone;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => DustAway(
    hold: MilestoneCard.caughtUpFor,
    still: still,
    onGone: onGone,
    child: Material(
      color: Palette.cream3.withValues(alpha: MilestoneCard.pendingAlpha),
      shape: StadiumBorder(
        side: BorderSide(color: Palette.cream0.withValues(alpha: 0.5)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 5, 14, 4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                title,
                style: const TextStyle(
                  color: MilestoneCard._ink,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 1),
              Text(
                hint,
                style: const TextStyle(
                  color: MilestoneCard._soft,
                  fontSize: 11,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// The caught-up pill's card: the jar keeps going while the player's
/// away, so they can stay and play or come back later to see it changed.
class CaughtUpHelp extends StatelessWidget {
  const CaughtUpHelp({this.heading = title, this.says = lines, super.key});

  /// Its title: [title], or a long wait's milestone.
  final String heading;

  /// What it says, a line each: [lines], or a long wait's
  /// ([LongWait.lines]).
  final List<String> says;

  /// The pill's title.
  static const title = 'All caught up!';

  /// The pill's line under it.
  static const hint = 'Your jar keeps growing while you\'re away';

  /// What the card says, a line each.
  static const lines = [
    'Your jar keeps going while you\'re away: plants grow, bugs get '
        'hungry and grow up, and leaves blow in.',
    'Stick around and play with your bugs, or come back in a few hours '
        'to see what\'s changed.',
  ];

  /// Opens it over the screen.
  static Future<void> show(
    BuildContext context, {
    String title = title,
    List<String> lines = lines,
  }) {
    final still =
        MediaQuery.reduceMotionOf(context) ||
        MediaQuery.disableAnimationsOf(context);
    return showGeneralDialog(
      context: context,
      barrierDismissible: true,
      barrierLabel: MilestoneHelp.gotIt,
      barrierColor: Palette.wood0.withValues(alpha: 0.4),
      transitionDuration: still
          ? Duration.zero
          : const Duration(milliseconds: 220),
      pageBuilder: (context, _, _) => CaughtUpHelp(heading: title, says: lines),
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

  @override
  Widget build(BuildContext context) {
    const body = TextStyle(color: _ink, fontSize: 14, height: 1.3);
    return SafeArea(
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 340),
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
                    Text(
                      heading,
                      style: const TextStyle(
                        color: _ink,
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 12),
                    for (final line in says)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Text(line, style: body),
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
                        child: const Text(MilestoneHelp.gotIt),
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

/// A step's number, in a little gold circle.
class _StepNumber extends StatelessWidget {
  const _StepNumber(this.n);

  final int n;

  @override
  Widget build(BuildContext context) => Container(
    width: 20,
    height: 20,
    alignment: Alignment.center,
    decoration: const BoxDecoration(
      color: Palette.glow3,
      shape: BoxShape.circle,
    ),
    child: Text(
      '$n',
      style: const TextStyle(
        color: Palette.wood2,
        fontSize: 12,
        fontWeight: FontWeight.w700,
      ),
    ),
  );
}
