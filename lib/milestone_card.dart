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

  static const _width = 236.0;

  @override
  Widget build(BuildContext context) {
    final m = milestones.current;
    if (m == null) return const SizedBox.shrink();
    final still =
        MediaQuery.reduceMotionOf(context) ||
        MediaQuery.disableAnimationsOf(context);
    final ready = milestones.ready;
    final ink = ready ? Palette.wood2 : Palette.cream3;
    final soft = ready ? Palette.wood4 : Palette.cream1;
    final card = Material(
      key: ValueKey((m, ready)),
      color: ready ? Palette.cream2 : Palette.wood2,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: ready ? Palette.glow3 : Palette.wood8,
          width: 2,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: ready ? onCollect : null,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 8, 12, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _Box(ticked: ready, color: ink),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(end: ready ? 1 : 0),
                      duration: still || !ready
                          ? Duration.zero
                          : const Duration(milliseconds: 450),
                      curve: Curves.easeOut,
                      // Fitted to the title, so the pen stops where it does.
                      builder: (context, crossed, _) => Align(
                        alignment: Alignment.centerLeft,
                        child: CrossedOutName(
                          name: m.titleFor(bug),
                          crossed: crossed,
                          size: 15,
                          color: ink,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 3),
              Padding(
                padding: const EdgeInsets.only(left: 30),
                child: Text(
                  ready ? collectHint : m.hintFor(bug),
                  style: TextStyle(
                    color: soft,
                    fontSize: 12,
                    fontWeight: ready ? FontWeight.w700 : FontWeight.w400,
                  ),
                ),
              ),
              const SizedBox(height: 5),
              Padding(
                padding: const EdgeInsets.only(left: 30),
                child: Row(
                  children: [
                    const DewIcon(size: 13),
                    const SizedBox(width: 3),
                    Text(
                      '+${m.dew}',
                      style: TextStyle(
                        color: ink,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      '+${m.exp} exp',
                      style: TextStyle(
                        color: ink,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      '${milestones.step + 1}/${Milestone.values.length}',
                      style: TextStyle(color: soft, fontSize: 11),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              _ExpBar(exp: milestones.exp, still: still, ink: ink, soft: soft),
            ],
          ),
        ),
      ),
    );
    final shown = SizedBox(width: _width, child: card);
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
              duration: const Duration(milliseconds: 280),
              transitionBuilder: (child, animation) => ScaleTransition(
                alignment: Alignment.topLeft,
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
  const _Box({required this.ticked, required this.color});

  final bool ticked;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    width: 20,
    height: 20,
    margin: const EdgeInsets.only(top: 1),
    decoration: BoxDecoration(
      color: ticked ? Palette.glow3 : null,
      border: Border.all(color: color, width: 2),
      borderRadius: BorderRadius.circular(5),
    ),
    child: ticked ? Icon(Icons.check, size: 15, color: color) : null,
  );
}

/// The caretaker level and how far it is to the next.
class _ExpBar extends StatelessWidget {
  const _ExpBar({
    required this.exp,
    required this.still,
    required this.ink,
    required this.soft,
  });

  final int exp;
  final bool still;
  final Color ink;
  final Color soft;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Text(
        'Lv ${Caretaker.levelOf(exp)}',
        style: TextStyle(color: ink, fontSize: 11, fontWeight: FontWeight.w700),
      ),
      const SizedBox(width: 6),
      Expanded(
        child: TweenAnimationBuilder<double>(
          tween: Tween(end: Caretaker.shareOf(exp)),
          duration: still ? Duration.zero : const Duration(milliseconds: 600),
          curve: Curves.easeOut,
          builder: (context, share, _) => ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: LinearProgressIndicator(
              value: share,
              minHeight: 6,
              color: Palette.glow3,
              backgroundColor: soft.withValues(alpha: 0.3),
            ),
          ),
        ),
      ),
    ],
  );
}
