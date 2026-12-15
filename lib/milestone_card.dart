import 'package:material_ui/material_ui.dart';

import 'art/palette.dart';
import 'bank.dart';
import 'field_book_view.dart';
import 'world/milestones.dart';

/// The milestone on show (`docs/milestones-plan.md`): a box, what to do
/// and a hint how, with its rewards and the caretaker level's exp bar.
/// Done, its box ticks, its title is struck through in pen and it turns
/// gold to be tapped ([onCollect]). With Reduce Motion it just changes.
class MilestoneCard extends StatelessWidget {
  const MilestoneCard({
    required this.milestones,
    required this.bug,
    required this.onCollect,
    super.key,
  });

  final Milestones milestones;

  /// The first bug's name, once it has one.
  final String? bug;

  final VoidCallback onCollect;

  /// What a crossed-off one says, to be collected.
  static const collectHint = 'Tap to collect';

  /// The most it's ever this wide: a small pill, not a panel.
  static const maxWidth = 260.0;

  static const _ink = Palette.wood2;
  static const _soft = Palette.wood10;

  @override
  Widget build(BuildContext context) {
    final m = milestones.current;
    if (m == null) return const SizedBox.shrink();
    final still =
        MediaQuery.reduceMotionOf(context) ||
        MediaQuery.disableAnimationsOf(context);
    final ready = milestones.ready;
    const small = TextStyle(color: _soft, fontSize: 11);
    final bold = small.copyWith(color: _ink, fontWeight: FontWeight.w700);
    final pill = Material(
      key: ValueKey((m, ready)),
      color: ready ? Palette.cream2 : Palette.cream3.withValues(alpha: 0.88),
      shape: StadiumBorder(
        side: BorderSide(
          color: ready ? Palette.glow3 : Palette.cream0.withValues(alpha: 0.5),
          width: ready ? 1.5 : 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: ready ? onCollect : null,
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
                            name: m.titleFor(bug),
                            crossed: crossed,
                            size: 13,
                            color: _ink,
                          ),
                        ),
                        const SizedBox(height: 1),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Flexible(
                              child: Text(
                                ready ? collectHint : m.hintFor(bug),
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
      constraints: const BoxConstraints(maxWidth: maxWidth),
      child: pill,
    );
    return Semantics(
      liveRegion: true,
      button: ready,
      label: ready
          ? '${m.titleFor(bug)}, done. $collectHint'
          : '${m.titleFor(bug)}. ${m.hintFor(bug)}',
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
