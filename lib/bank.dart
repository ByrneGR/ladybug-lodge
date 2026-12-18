import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'art/palette.dart';

/// A dewdrop, the game's money, drawn in palette pixels ([pixels]), each
/// a whole number of physical pixels so it stays crisp.
class DewIcon extends StatelessWidget {
  const DewIcon({super.key, this.size = 18, this.faded = false});

  /// About how tall it's drawn, in logical pixels.
  final double size;

  /// Drawn faint (a price the bank can't pay yet).
  final bool faded;

  /// The drop, row by row: `o` outline, `d` water, `m` its lit side, `w`
  /// a glint, `.` clear.
  static const pixels = [
    '...o...',
    '..odo..',
    '..odo..',
    '.oddmo.',
    '.odddmo',
    'oddddmo',
    'owdddmo',
    'owwddmo',
    '.oddmo.',
    '..ooo..',
  ];

  static const colors = {
    'o': Palette.dusk0,
    'd': Palette.dusk2,
    'm': Palette.dusk3,
    'w': Palette.cream3,
  };

  @override
  Widget build(BuildContext context) {
    final ratio = MediaQuery.devicePixelRatioOf(context);
    final pixel = math.max(1, (size / pixels.length * ratio).round()) / ratio;
    return Opacity(
      opacity: faded ? 0.45 : 1,
      child: CustomPaint(
        size: Size(pixels.first.length * pixel, pixels.length * pixel),
        painter: _DropPainter(pixel, colors),
      ),
    );
  }
}

/// A drop of nectar, the babies' food, drawn like a [DewIcon] in golds.
class NectarIcon extends StatelessWidget {
  const NectarIcon({super.key, this.size = 18, this.faded = false});

  /// About how tall it's drawn, in logical pixels.
  final double size;

  /// Drawn faint (an empty jar).
  final bool faded;

  /// The dewdrop's pixels ([DewIcon.pixels]) in nectar's golds.
  static const colors = {
    'o': Palette.wood0,
    'd': Palette.glow2,
    'm': Palette.glow3,
    'w': Palette.cream3,
  };

  @override
  Widget build(BuildContext context) {
    const pixels = DewIcon.pixels;
    final ratio = MediaQuery.devicePixelRatioOf(context);
    final pixel = math.max(1, (size / pixels.length * ratio).round()) / ratio;
    return Opacity(
      opacity: faded ? 0.45 : 1,
      child: CustomPaint(
        size: Size(pixels.first.length * pixel, pixels.length * pixel),
        painter: _DropPainter(pixel, colors),
      ),
    );
  }
}

/// A leaf, a bite of a plant: a bug's meal ([LeafIcon.pixels]), drawn
/// like a [DewIcon] in the fittonia's greens with a pink vein.
class LeafIcon extends StatelessWidget {
  const LeafIcon({super.key, this.size = 18, this.faded = false});

  /// About how tall it's drawn, in logical pixels.
  final double size;

  /// Drawn faint (a meal not eaten yet).
  final bool faded;

  /// The leaf, row by row: `o` outline, `L` leaf, `m` its lit side, `v`
  /// its vein, `s` its stalk, `.` clear.
  static const pixels = [
    '....ooo',
    '..oomLo',
    '.omLLvo',
    '.omLvLo',
    'omLvLLo',
    'oLvLLo.',
    'ovLLo..',
    'svoo...',
    's......',
    '.......',
  ];

  static const colors = {
    'o': Palette.ink0,
    'L': Palette.nerve4,
    'm': Palette.nerve6,
    'v': Palette.coral1,
    's': Palette.nerve1,
  };

  @override
  Widget build(BuildContext context) {
    final ratio = MediaQuery.devicePixelRatioOf(context);
    final pixel = math.max(1, (size / pixels.length * ratio).round()) / ratio;
    return Opacity(
      opacity: faded ? 0.45 : 1,
      child: CustomPaint(
        size: Size(pixels.first.length * pixel, pixels.length * pixel),
        painter: _DropPainter(pixel, colors, pixels),
      ),
    );
  }
}

class _DropPainter extends CustomPainter {
  _DropPainter(this.pixel, this.colors, [this.pixels = DewIcon.pixels]);
  final double pixel;
  final Map<String, Color> colors;
  final List<String> pixels;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..isAntiAlias = false;
    for (final (y, row) in pixels.indexed) {
      for (var x = 0; x < row.length; x++) {
        final color = colors[row[x]];
        if (color == null) continue;
        canvas.drawRect(
          Rect.fromLTWH(x * pixel, y * pixel, pixel, pixel),
          paint..color = color,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_DropPainter old) =>
      old.pixel != pixel || old.colors != colors;
}

/// A price: a dewdrop and how many, faint when the bank can't pay it.
class Price extends StatelessWidget {
  const Price(this.dew, {super.key, this.affordable = true});
  final int dew;
  final bool affordable;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      DewIcon(size: 14, faded: !affordable),
      const SizedBox(width: 4),
      Text(
        '$dew',
        style: TextStyle(
          color: Palette.cream3.withValues(alpha: affordable ? 1 : 0.55),
          fontSize: 14,
          fontWeight: FontWeight.w700,
        ),
      ),
    ],
  );
}

/// The bank at the top of the jar: a pill with a dewdrop and the balance,
/// and the nectar jar's drops beside it ([nectar]). Each earning ([gains])
/// floats up beside it as "+3" and fades, and each drop of nectar picked
/// ([nectarGains]) as "+1" with a drop. Tapped, it opens the shop.
class Bank extends StatelessWidget {
  const Bank({
    super.key,
    required this.dew,
    this.nectar,
    required this.gains,
    this.nectarGains = const {},
    required this.onTap,
    required this.onGainShown,
    this.dewKey,
    this.bumps = 0,
  });

  /// On the bank's dewdrop, for drops flying in to find it.
  final Key? dewKey;

  /// Counts up as each flying drop lands: each change bumps the bank.
  final int bumps;

  /// The balance.
  final int dew;

  /// The drops of nectar in the jar, or null for none shown.
  final int? nectar;

  /// Earnings still floating up, by a key of their own.
  final Map<int, int> gains;

  /// Nectar picked still floating up, by a key of their own (shared with
  /// [gains]'s, so [onGainShown] says which).
  final Map<int, int> nectarGains;

  /// Opens the shop.
  final VoidCallback onTap;

  /// A gain has floated away (its key).
  final ValueChanged<int> onGainShown;

  /// How long a "+3" floats up for.
  static const gainTime = Duration(milliseconds: 1400);

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    excludeSemantics: true,
    label:
        '$dew ${dew == 1 ? 'dewdrop' : 'dewdrops'}'
        '${nectar == null ? '' : ', $nectar nectar'}. Open the shop',
    child: Stack(
      clipBehavior: Clip.none,
      children: [
        _Bump(
          bumps: bumps,
          child: Material(
            color: Palette.wood2.withValues(alpha: 0.92),
            shape: const StadiumBorder(
              side: BorderSide(color: Palette.wood8, width: 2),
            ),
            child: InkWell(
              customBorder: const StadiumBorder(),
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(10, 6, 14, 6),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    KeyedSubtree(key: dewKey, child: const DewIcon(size: 20)),
                    const SizedBox(width: 6),
                    TweenAnimationBuilder<double>(
                      tween: Tween(end: dew.toDouble()),
                      duration: const Duration(milliseconds: 500),
                      builder: (context, value, _) => Text(
                        '${value.round()}',
                        key: const ValueKey('bankDew'),
                        style: const TextStyle(
                          color: Palette.cream3,
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                    if (nectar case final n?) ...[
                      const SizedBox(width: 12),
                      NectarIcon(size: 20, faded: n == 0),
                      const SizedBox(width: 6),
                      Text(
                        '$n',
                        key: const ValueKey('bankNectar'),
                        style: const TextStyle(
                          color: Palette.cream3,
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
        for (final MapEntry(:key, :value) in gains.entries)
          Positioned(
            left: 0,
            right: 0,
            top: 6,
            child: IgnorePointer(
              child: _Gain(
                key: ValueKey(key),
                dew: value,
                onDone: () => onGainShown(key),
              ),
            ),
          ),
        for (final MapEntry(:key, :value) in nectarGains.entries)
          Positioned(
            left: 0,
            right: 0,
            top: 6,
            child: IgnorePointer(
              child: _Gain(
                key: ValueKey(key),
                dew: value,
                nectar: true,
                onDone: () => onGainShown(key),
              ),
            ),
          ),
      ],
    ),
  );
}

/// The bank swelling a little and back each time [bumps] changes, as a
/// flying drop lands in it.
class _Bump extends StatefulWidget {
  const _Bump({required this.bumps, required this.child});
  final int bumps;
  final Widget child;

  @override
  State<_Bump> createState() => _BumpState();
}

class _BumpState extends State<_Bump> with SingleTickerProviderStateMixin {
  late final _bump = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 220),
  );

  @override
  void didUpdateWidget(_Bump old) {
    super.didUpdateWidget(old);
    if (widget.bumps != old.bumps) _bump.forward(from: 0);
  }

  @override
  void dispose() {
    _bump.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _bump,
    child: widget.child,
    builder: (context, child) => Transform.scale(
      scale: 1 + 0.09 * math.sin(math.pi * _bump.value),
      alignment: Alignment.centerLeft,
      child: child,
    ),
  );
}

/// One "+3" floating up out of the bank and fading.
class _Gain extends StatelessWidget {
  const _Gain({
    super.key,
    required this.dew,
    this.nectar = false,
    required this.onDone,
  });
  final int dew;

  /// Nectar, with a drop beside it, not dew.
  final bool nectar;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: 1),
    duration: Bank.gainTime,
    curve: Curves.easeOut,
    onEnd: onDone,
    builder: (context, t, child) => Transform.translate(
      offset: Offset(0, 56 - 26 * t),
      child: Opacity(opacity: (1 - t * t).clamp(0, 1), child: child),
    ),
    child: Center(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '+$dew',
            style: const TextStyle(
              color: Palette.cream3,
              fontSize: 15,
              fontWeight: FontWeight.w800,
              shadows: [Shadow(color: Palette.wood0, blurRadius: 3)],
            ),
          ),
          if (nectar) ...[const SizedBox(width: 3), const NectarIcon(size: 15)],
        ],
      ),
    ),
  );
}
