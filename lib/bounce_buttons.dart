import 'dart:math' as math;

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

/// A button's flash as its press is judged: which [button] (-1 left, 0
/// middle, 1 right), whether it was [good], and its own [id], so the same
/// button twice flashes twice.
class BounceFlash {
  const BounceFlash(this.id, this.button, {required this.good});

  final int id, button;
  final bool good;
}

/// The trampoline's buttons, up in the tool bar's place while a bug is on
/// it (`TerrariumGame.bounceLive`): Left, Middle and Right, the one under the
/// bug nudging it back to the middle of the leaf as it comes down
/// (`TerrariumGame.bounceHit`), so the side ones' arrows point in. A press counts as the finger comes down
/// ([onHit]), so its timing is the finger's. Over them, the last press's
/// word pops and fades ([call]: "Perfect!", "Good!", "Miss").
///
/// It all builds with the streak. The button pressed flashes as it's
/// judged ([flash]): gold with a ring bursting off it for a hit, blush
/// with a shake for a miss. From two in a row a count pops over the word
/// ([streak]: "×5"), bigger and warmer each press ([countGrow],
/// [countColors] by [tier], the tricks so far), and the word grows with it
/// ([callGrow]); from the first trick the buttons' rims turn gold and
/// glow, brighter a trick ([rimColors], [glowGrow]). Over it all is the
/// jar's high score ([best]: "Best 23"), gold once this go has [beaten]
/// the one before.
class BounceButtons extends StatelessWidget {
  const BounceButtons({
    super.key,
    required this.onHit,
    this.call,
    this.flash,
    this.streak = 0,
    this.tier = 0,
    this.best = 0,
    this.beaten = false,
  });

  /// The most hits in a row there have ever been (0: none yet, and
  /// nothing's shown), and whether this go has passed the best before it.
  final int best;
  final bool beaten;

  /// The high score's row: how tall, and its text's size.
  static const bestHeight = 18.0, bestSize = 14.0;

  /// A press of a button: -1 left, 0 middle, 1 right.
  final void Function(int button) onHit;
  final BounceCall? call;
  final BounceFlash? flash;

  /// Good presses in a row, and the tricks they've earned.
  final int streak, tier;

  /// The count: its row's height, its size at two in a row and how much
  /// bigger a press (up to [countMost] presses), and its color a trick.
  static const countHeight = 44.0, countSize = 20.0, countGrow = 1.4;
  static const countMost = 12;
  static const countColors = [
    Palette.cream3,
    Palette.glow3,
    Palette.glow2,
    Palette.glow1,
    Palette.coral1,
  ];

  /// How much bigger the word is a press in a row.
  static const callGrow = 0.6;

  /// The buttons' rims a trick, and how much wider their glow gets.
  static const rimColors = [
    Palette.wood8,
    Palette.glow2,
    Palette.glow3,
    Palette.cream2,
    Palette.cream3,
  ];
  static const glowGrow = 5.0;

  /// How long a button's flash lasts.
  static const flashFor = Duration(milliseconds: 320);

  static T _by<T>(List<T> list, int tier) =>
      list[tier.clamp(0, list.length - 1)];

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
          height: bestHeight,
          child: best < 1
              ? null
              : Text(
                  'Best $best',
                  style: TextStyle(
                    color: beaten ? Palette.glow3 : Palette.cream3,
                    fontSize: bestSize,
                    height: 1,
                    fontWeight: FontWeight.w800,
                    shadows: const [
                      Shadow(color: Palette.wood0, offset: Offset(0, 1)),
                      Shadow(color: Palette.wood0, blurRadius: 4),
                    ],
                  ),
                ),
        ),
        SizedBox(
          height: countHeight,
          child: streak < 2
              ? null
              : _Count(key: ValueKey(streak), streak: streak, tier: tier),
        ),
        SizedBox(
          height: callHeight,
          child: call == null
              ? null
              : _Call(key: ValueKey(call!.id), call!, streak: streak),
        ),
        const SizedBox(height: 6),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _Button(
              label: 'Left',
              icon: Icons.arrow_forward_rounded,
              tier: tier,
              flash: flash?.button == -1 ? flash : null,
              onDown: () => onHit(-1),
            ),
            const SizedBox(width: gap),
            _Button(
              label: 'Middle',
              icon: Icons.circle,
              small: true,
              tier: tier,
              flash: flash?.button == 0 ? flash : null,
              onDown: () => onHit(0),
            ),
            const SizedBox(width: gap),
            _Button(
              label: 'Right',
              icon: Icons.arrow_back_rounded,
              tier: tier,
              flash: flash?.button == 1 ? flash : null,
              onDown: () => onHit(1),
            ),
          ],
        ),
      ],
    );
  }
}

/// The streak's count, popping in bigger each press and staying.
class _Count extends StatelessWidget {
  const _Count({super.key, required this.streak, required this.tier});

  final int streak, tier;

  @override
  Widget build(BuildContext context) {
    final size =
        BounceButtons.countSize +
        BounceButtons.countGrow * math.min(streak, BounceButtons.countMost);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 1.5, end: 1),
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutBack,
      builder: (_, scale, child) => Transform.scale(scale: scale, child: child),
      child: Center(
        child: Text(
          '×$streak',
          style: TextStyle(
            color: BounceButtons._by(BounceButtons.countColors, tier),
            fontSize: size,
            height: 1,
            fontWeight: FontWeight.w900,
            shadows: const [
              Shadow(color: Palette.wood0, offset: Offset(0, 2)),
              Shadow(color: Palette.wood0, blurRadius: 5),
            ],
          ),
        ),
      ),
    );
  }
}

/// A word popping in, rising a little and fading out.
class _Call extends StatelessWidget {
  const _Call(this.call, {super.key, this.streak = 0});

  final BounceCall call;
  final int streak;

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
            fontSize: call.how == BounceCallHow.miss
                ? 22
                : 26 +
                      BounceButtons.callGrow *
                          math.min(streak, BounceButtons.countMost),
            height: 1,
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

/// One round wooden button, dipping as it's pressed, flashing as its
/// press is judged and rimmed in gold once the streak's had a trick.
class _Button extends StatefulWidget {
  const _Button({
    required this.label,
    required this.icon,
    required this.onDown,
    required this.tier,
    this.flash,
    this.small = false,
  });

  final String label;
  final IconData icon;
  final VoidCallback onDown;
  final int tier;
  final BounceFlash? flash;
  final bool small;

  @override
  State<_Button> createState() => _ButtonState();
}

class _ButtonState extends State<_Button> {
  bool _down = false;

  void _set(bool down) {
    if (mounted && down != _down) setState(() => _down = down);
  }

  Widget _face(Color fill) {
    const size = BounceButtons.size;
    final tier = widget.tier;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: fill,
        border: Border.all(
          color: BounceButtons._by(BounceButtons.rimColors, tier),
          width: 3,
        ),
        boxShadow: [
          const BoxShadow(
            color: Color(0x66000000),
            offset: Offset(0, 3),
            blurRadius: 4,
          ),
          if (tier > 0)
            BoxShadow(
              color: Palette.glow3.withValues(
                alpha: (0.3 + 0.12 * tier).clamp(0.0, 0.8),
              ),
              blurRadius: 4 + BounceButtons.glowGrow * tier,
              spreadRadius: tier.toDouble(),
            ),
        ],
      ),
      child: Icon(
        widget.icon,
        color: Palette.cream3,
        size: widget.small ? 20 : 36,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    const size = BounceButtons.size;
    final base = _down ? Palette.wood8 : Palette.wood2;
    final flash = widget.flash;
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
          child: flash == null
              ? _face(base)
              : TweenAnimationBuilder<double>(
                  key: ValueKey(flash.id),
                  tween: Tween(begin: 0, end: 1),
                  duration: BounceButtons.flashFor,
                  builder: (_, t, _) {
                    final lit = flash.good ? Palette.glow3 : Palette.coral1;
                    final face = _face(Color.lerp(lit, base, t)!);
                    if (!flash.good) {
                      // A miss: a quick shake, dying away.
                      return Transform.translate(
                        offset: Offset(
                          math.sin(t * math.pi * 5) * 5 * (1 - t),
                          0,
                        ),
                        child: face,
                      );
                    }
                    // A hit: a gold ring bursts off it.
                    return Stack(
                      clipBehavior: Clip.none,
                      alignment: Alignment.center,
                      children: [
                        Transform.scale(
                          scale: 1 + 0.7 * Curves.easeOut.transform(t),
                          child: Container(
                            width: size,
                            height: size,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: Palette.glow3.withValues(alpha: 1 - t),
                                width: 4,
                              ),
                            ),
                          ),
                        ),
                        face,
                      ],
                    );
                  },
                ),
        ),
      ),
    );
  }
}

/// The trampoline's fever: once a streak's had a trick, gold glows in
/// from the screen's edges, deeper a trick ([most] by [tier]), swelling on
/// each landing (built afresh a beat, by its key) and easing back to
/// [rest] of it.
class BounceFever extends StatelessWidget {
  const BounceFever({super.key, required this.tier});

  final int tier;

  /// How strong the glow is at its edge, by tricks, and the share of it
  /// that stays between beats.
  static const most = [0.0, 0.16, 0.24, 0.32, 0.4];
  static const rest = 0.55;

  @override
  Widget build(BuildContext context) {
    final peak = most[tier.clamp(0, most.length - 1)];
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 1, end: rest),
      duration: const Duration(milliseconds: 520),
      curve: Curves.easeOut,
      builder: (_, k, _) => DecoratedBox(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            radius: 0.95,
            colors: [
              Palette.glow3.withValues(alpha: 0),
              Palette.glow3.withValues(alpha: 0),
              Palette.glow3.withValues(alpha: peak * k),
            ],
            stops: const [0, 0.55, 1],
          ),
        ),
      ),
    );
  }
}
