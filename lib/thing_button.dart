import 'package:material_ui/material_ui.dart';

import 'art/palette.dart';

/// The button over a thing tapped in the jar (the trampoline, a bed): it
/// calls a bug over to play (`TerrariumGame.callTo`). While the quest on
/// show is done with the thing ([quest]) it's gold and its glow breathes;
/// with Reduce Motion it holds still.
class ThingButton extends StatefulWidget {
  const ThingButton({
    super.key,
    required this.label,
    required this.onTap,
    this.quest = false,
  });

  final String label;
  final VoidCallback onTap;
  final bool quest;

  /// How long it takes to pop in, and one breath of its glow, out or back.
  static const popTime = Duration(milliseconds: 220);
  static const breath = Duration(milliseconds: 1100);

  @override
  State<ThingButton> createState() => _ThingButtonState();
}

class _ThingButtonState extends State<ThingButton>
    with SingleTickerProviderStateMixin {
  late final _glow = AnimationController(
    vsync: this,
    duration: ThingButton.breath,
  );
  bool _still = false;

  void _sync() {
    if (widget.quest && !_still) {
      if (!_glow.isAnimating) _glow.repeat(reverse: true);
    } else {
      _glow
        ..stop()
        ..value = 0.5;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _still =
        MediaQuery.reduceMotionOf(context) ||
        MediaQuery.disableAnimationsOf(context);
    _sync();
  }

  @override
  void didUpdateWidget(ThingButton old) {
    super.didUpdateWidget(old);
    _sync();
  }

  @override
  void dispose() {
    _glow.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final quest = widget.quest;
    final button = Semantics(
      button: true,
      child: Material(
        color: quest ? Palette.glow3 : Palette.wood2,
        shape: StadiumBorder(
          side: BorderSide(
            color: quest ? Palette.cream3 : Palette.wood8,
            width: 2,
          ),
        ),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: widget.onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44, minWidth: 88),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
              child: Center(
                widthFactor: 1,
                heightFactor: 1,
                child: Text(
                  widget.label,
                  style: TextStyle(
                    color: quest ? Palette.wood2 : Palette.cream3,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: _still ? 1 : 0.6, end: 1),
      duration: ThingButton.popTime,
      curve: Curves.easeOutBack,
      builder: (_, scale, child) => Transform.scale(
        scale: scale,
        alignment: Alignment.bottomCenter,
        child: child,
      ),
      child: !quest
          ? button
          : AnimatedBuilder(
              animation: _glow,
              child: button,
              builder: (_, child) {
                final t = Curves.easeInOut.transform(_glow.value);
                return DecoratedBox(
                  decoration: ShapeDecoration(
                    shape: const StadiumBorder(),
                    shadows: [
                      BoxShadow(
                        color: Palette.glow3.withValues(alpha: 0.35 + 0.4 * t),
                        blurRadius: 8 + 10 * t,
                        spreadRadius: 1 + 3 * t,
                      ),
                    ],
                  ),
                  child: child,
                );
              },
            ),
    );
  }
}
