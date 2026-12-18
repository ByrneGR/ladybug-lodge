import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'art/palette.dart';
import 'bank.dart';
import 'field_book_view.dart';
import 'world/milestones.dart';

/// The milestone on show (`docs/milestones-plan.md`): a box, what to do
/// and a hint how, with its rewards and the caretaker level's exp bar.
/// Done, its box ticks, its title is struck through in pen and it turns
/// gold, then [collectAfter] later collects itself ([onCollect]), so the
/// player sees the reward land without stopping to tap; a tap collects it
/// at once. It only counts down while it's built, so a pill hidden behind
/// a card or the shop waits to be seen. Tapped before then, it opens its
/// help ([MilestoneHelp]): how to do it, step by step. With Reduce Motion
/// it just changes.
class MilestoneCard extends StatefulWidget {
  const MilestoneCard({
    required this.milestones,
    required this.bug,
    this.food = 'food',
    required this.onCollect,
    super.key,
  });

  final Milestones milestones;

  /// The first bug's name, once it has one.
  final String? bug;

  /// The food the first bug's kind loves (a plant's name).
  final String food;

  final VoidCallback onCollect;

  /// What a crossed-off one says while it waits to collect itself.
  static const doneHint = 'Done!';

  /// How long a done one shows, ticked and struck through, before it
  /// collects itself.
  static const collectAfter = Duration(milliseconds: 1400);

  /// How solid the pill is while its milestone isn't done: a little
  /// see-through, so the window's view shows behind it. Done, it's solid.
  static const pendingAlpha = 0.83;

  /// What a screen reader adds to one not done yet.
  static const helpHint = 'Tap for how to do it';

  /// The most it's ever this wide: a small pill, not a panel.
  static const maxWidth = 260.0;

  static const _ink = Palette.wood2;
  static const _soft = Palette.wood10;

  @override
  State<MilestoneCard> createState() => _MilestoneCardState();
}

class _MilestoneCardState extends State<MilestoneCard> {
  /// The done milestone counting down to collect itself, if any.
  Milestone? _waitingOn;
  Timer? _collect;

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(MilestoneCard old) {
    super.didUpdateWidget(old);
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
      if (mounted) widget.onCollect();
    });
  }

  @override
  void dispose() {
    _collect?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const ink = MilestoneCard._ink;
    const soft = MilestoneCard._soft;
    final milestones = widget.milestones;
    final bug = widget.bug;
    final food = widget.food;
    final m = milestones.current;
    if (m == null) return const SizedBox.shrink();
    final still =
        MediaQuery.reduceMotionOf(context) ||
        MediaQuery.disableAnimationsOf(context);
    final ready = milestones.ready;
    const small = TextStyle(color: soft, fontSize: 11);
    final bold = small.copyWith(color: ink, fontWeight: FontWeight.w700);
    final pill = Material(
      key: ValueKey((m, ready)),
      color: ready
          ? Palette.cream2
          : Palette.cream3.withValues(alpha: MilestoneCard.pendingAlpha),
      shape: StadiumBorder(
        side: BorderSide(
          color: ready ? Palette.glow3 : Palette.cream0.withValues(alpha: 0.5),
          width: ready ? 1.5 : 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: ready
            ? widget.onCollect
            : () => MilestoneHelp.show(
                context,
                milestone: m,
                bug: bug,
                food: food,
              ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 5, 14, 4),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _Box(ticked: ready),
                  const SizedBox(width: 7),
                  Flexible(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        TweenAnimationBuilder<double>(
                          tween: Tween(end: ready ? 1 : 0),
                          duration: still || !ready
                              ? Duration.zero
                              : const Duration(milliseconds: 450),
                          curve: Curves.easeOut,
                          builder: (context, crossed, _) => CrossedOutName(
                            name: m.titleFor(bug, food: food),
                            crossed: crossed,
                            size: 13,
                            color: ink,
                          ),
                        ),
                        const SizedBox(height: 1),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Flexible(
                              child: Text(
                                ready
                                    ? MilestoneCard.doneHint
                                    : m.hintFor(bug, food: food),
                                style: ready ? bold : small,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            Text(' · ', style: small),
                            const DewIcon(size: 10),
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
            _ExpLine(exp: milestones.exp, still: still),
          ],
        ),
      ),
    );
    final shown = ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: MilestoneCard.maxWidth),
      child: pill,
    );
    return Semantics(
      liveRegion: true,
      button: true,
      label: ready
          ? '${m.titleFor(bug, food: food)}, done'
          : '${m.titleFor(bug, food: food)}. ${m.hintFor(bug, food: food)}. '
                '${MilestoneCard.helpHint}',
      excludeSemantics: true,
      child: still
          ? shown
          : AnimatedSwitcher(
              duration: const Duration(milliseconds: 250),
              transitionBuilder: (child, animation) => ScaleTransition(
                alignment: Alignment.topCenter,
                scale: Tween(begin: 0.85, end: 1.0).animate(
                  CurvedAnimation(parent: animation, curve: Curves.easeOutBack),
                ),
                child: FadeTransition(opacity: animation, child: child),
              ),
              child: shown,
            ),
    );
  }
}

/// The milestone's box: ticked once it's done.
class _Box extends StatelessWidget {
  const _Box({required this.ticked});

  final bool ticked;

  @override
  Widget build(BuildContext context) => Container(
    width: 15,
    height: 15,
    decoration: BoxDecoration(
      color: ticked ? Palette.glow3 : null,
      border: Border.all(
        color: ticked ? Palette.wood2 : Palette.wood10,
        width: 1.5,
      ),
      borderRadius: BorderRadius.circular(4),
    ),
    child: ticked
        ? const Icon(Icons.check, size: 11, color: Palette.wood2)
        : null,
  );
}

/// How far the caretaker level is to the next: a hairline along the
/// pill's foot, its level ([Caretaker.levelOf]) for screen readers.
class _ExpLine extends StatelessWidget {
  const _ExpLine({required this.exp, required this.still});

  final int exp;
  final bool still;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Lv ${Caretaker.levelOf(exp)}',
    child: TweenAnimationBuilder<double>(
      tween: Tween(end: Caretaker.shareOf(exp)),
      duration: still ? Duration.zero : const Duration(milliseconds: 600),
      curve: Curves.easeOut,
      builder: (context, share, _) => LinearProgressIndicator(
        value: share,
        minHeight: 2.5,
        color: Palette.glow3,
        backgroundColor: Palette.cream1.withValues(alpha: 0.5),
      ),
    ),
  );
}

/// How to do a milestone, step by step ([Milestone.stepsFor]): a little
/// paper card over the jar, opened by tapping the milestone before it's
/// done. A tap anywhere, or Got it, closes it.
class MilestoneHelp extends StatelessWidget {
  const MilestoneHelp({
    required this.milestone,
    required this.bug,
    this.food = 'food',
    super.key,
  });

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
      pageBuilder: (context, _, _) =>
          MilestoneHelp(milestone: milestone, bug: bug, food: food),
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
    final steps = milestone.stepsFor(bug, food: food);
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
                      milestone.titleFor(bug, food: food),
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
