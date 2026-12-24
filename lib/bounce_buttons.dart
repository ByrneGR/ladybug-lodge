import 'package:material_ui/material_ui.dart';

import 'art/palette.dart';

/// What the trampoline's game just called out over its buttons: a word
/// ([text]) for the press or landing it's about, and how it went. Each has
/// its own [id], so the same word twice pops twice.
class BounceCall {
  const BounceCall(this.id, this.text, this.how);

  final int id;
  final String text;
  final BounceCallHow how;
}

/// How a press went: on the beat, right on it (or a trick), or not.
enum BounceCallHow { good, perfect, miss }

/// The trampoline's buttons, up in the tool bar's place while a bug is on
/// it (`TerrariumGame.bounceLive`): Left, Middle and Right, to steer the
/// bug back to the middle of the leaf as it comes down
/// (`TerrariumGame.bounceHit`). A press counts as the finger comes down
/// ([onHit]), so its timing is the finger's. Over them, the last press's
/// word pops and fades ([call]: "Perfect!", "Good!", "Miss").
class BounceButtons extends StatelessWidget {
  const BounceButtons({super.key, required this.onHit, this.call});

  /// A press of a button: -1 left, 0 middle, 1 right.
  final void Function(int button) onHit;
  final BounceCall? call;

  /// How big a button is, how far apart, and how tall the word's row is.
  static const size = 68.0, gap = 22.0, callHeight = 40.0;

  /// How long a word shows: it pops in over [popShare] of it and fades
  /// out from [fadeFrom].
  static const callFor = Duration(milliseconds: 750);
  static const popShare = 0.2, fadeFrom = 0.65;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          height: callHeight,
          child: call == null ? null : _Call(key: ValueKey(call!.id), call!),
        ),
        const SizedBox(height: 6),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _Button(
              label: 'Left',
              icon: Icons.arrow_back_rounded,
              onDown: () => onHit(-1),
            ),
            const SizedBox(width: gap),
            _Button(
              label: 'Middle',
              icon: Icons.circle,
              small: true,
              onDown: () => onHit(0),
            ),
            const SizedBox(width: gap),
            _Button(
              label: 'Right',
              icon: Icons.arrow_forward_rounded,
              onDown: () => onHit(1),
            ),
          ],
        ),
      ],
    );
  }
}

/// A word popping in, rising a little and fading out.
class _Call extends StatelessWidget {
  const _Call(this.call, {super.key});

  final BounceCall call;

  @override
  Widget build(BuildContext context) {
    final color = switch (call.how) {
      BounceCallHow.perfect => Palette.glow3,
      BounceCallHow.good => Palette.cream3,
      BounceCallHow.miss => Palette.blush0,
    };
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: BounceButtons.callFor,
      builder: (_, t, child) {
        final pop = Curves.easeOutBack.transform(
          (t / BounceButtons.popShare).clamp(0.0, 1.0),
        );
        final fade = t < BounceButtons.fadeFrom
            ? 1.0
            : 1 - (t - BounceButtons.fadeFrom) / (1 - BounceButtons.fadeFrom);
        return Opacity(
          opacity: fade.clamp(0.0, 1.0),
          child: Transform.translate(
            offset: Offset(0, -8 * t),
            child: Transform.scale(scale: 0.6 + 0.4 * pop, child: child),
          ),
        );
      },
      child: Center(
        child: Text(
          call.text,
          style: TextStyle(
            color: color,
            fontSize: call.how == BounceCallHow.miss ? 22 : 26,
            fontWeight: FontWeight.w800,
            shadows: const [
              Shadow(color: Palette.wood0, offset: Offset(0, 2)),
              Shadow(color: Palette.wood0, blurRadius: 4),
            ],
          ),
        ),
      ),
    );
  }
}

/// One round wooden button, dipping as it's pressed.
class _Button extends StatefulWidget {
  const _Button({
    required this.label,
    required this.icon,
    required this.onDown,
    this.small = false,
  });

  final String label;
  final IconData icon;
  final VoidCallback onDown;
  final bool small;

  @override
  State<_Button> createState() => _ButtonState();
}

class _ButtonState extends State<_Button> {
  bool _down = false;

  void _set(bool down) {
    if (mounted && down != _down) setState(() => _down = down);
  }

  @override
  Widget build(BuildContext context) {
    const size = BounceButtons.size;
    return Semantics(
      button: true,
      label: widget.label,
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (_) {
          _set(true);
          widget.onDown();
        },
        onPointerUp: (_) => _set(false),
        onPointerCancel: (_) => _set(false),
        child: AnimatedScale(
          scale: _down ? 0.9 : 1,
          duration: const Duration(milliseconds: 70),
          child: Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: _down ? Palette.wood8 : Palette.wood2,
              border: Border.all(color: Palette.wood8, width: 3),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x66000000),
                  offset: Offset(0, 3),
                  blurRadius: 4,
                ),
              ],
            ),
            child: Icon(
              widget.icon,
              color: Palette.cream3,
              size: widget.small ? 20 : 36,
            ),
          ),
        ),
      ),
    );
  }
}
