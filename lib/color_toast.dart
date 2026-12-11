import 'package:material_ui/material_ui.dart';

import 'art/palette.dart';

/// A plant's new color, by its name alone ("Candy Apple Red"), shown at the top of the screen for a moment: it
/// pops in, holds, then fades away. Give each showing its own key, so a
/// second tap pops it in again.
class ColorToast extends StatefulWidget {
  const ColorToast({super.key, required this.text});
  final String text;

  /// How long it pops in for.
  static const popIn = Duration(milliseconds: 280);

  /// How long it holds once in.
  static const hold = Duration(milliseconds: 2400);

  /// How long it fades out for.
  static const fadeOut = Duration(milliseconds: 700);

  /// The whole showing, pop to gone.
  static Duration get total => popIn + hold + fadeOut;

  /// How strong it is at its fullest: faint, so it doesn't pull the eye
  /// from the plant.
  static const peak = 0.6;

  /// How small it starts as it pops in.
  static const startScale = 0.6;

  @override
  State<ColorToast> createState() => _ColorToastState();
}

class _ColorToastState extends State<ColorToast>
    with SingleTickerProviderStateMixin {
  late final _clock = AnimationController(
    vsync: this,
    duration: ColorToast.total,
  )..forward();

  /// Where the pop in ends and the fade begins, as shares of the whole.
  static double get _inEnd =>
      ColorToast.popIn.inMicroseconds / ColorToast.total.inMicroseconds;
  static double get _outStart =>
      (ColorToast.popIn + ColorToast.hold).inMicroseconds /
      ColorToast.total.inMicroseconds;

  late final _opacity = TweenSequence<double>([
    TweenSequenceItem(
      tween: Tween(
        begin: 0.0,
        end: ColorToast.peak,
      ).chain(CurveTween(curve: Curves.easeOut)),
      weight: _inEnd,
    ),
    TweenSequenceItem(
      tween: ConstantTween(ColorToast.peak),
      weight: _outStart - _inEnd,
    ),
    TweenSequenceItem(
      tween: Tween(
        begin: ColorToast.peak,
        end: 0.0,
      ).chain(CurveTween(curve: Curves.easeInOut)),
      weight: 1 - _outStart,
    ),
  ]).animate(_clock);

  late final _scale = Tween(begin: ColorToast.startScale, end: 1.0)
      .chain(CurveTween(curve: Interval(0, _inEnd, curve: Curves.easeOutBack)))
      .animate(_clock);

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final still =
        MediaQuery.reduceMotionOf(context) ||
        MediaQuery.disableAnimationsOf(context);
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _clock,
        builder: (context, child) => Opacity(
          opacity: _opacity.value.clamp(0.0, 1.0),
          child: Transform.scale(scale: still ? 1 : _scale.value, child: child),
        ),
        child: Material(
          color: Palette.wood2.withValues(alpha: 0.92),
          shape: const StadiumBorder(
            side: BorderSide(color: Palette.wood8, width: 2),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
            child: Text(
              widget.text,
              style: const TextStyle(color: Palette.cream3, fontSize: 15),
            ),
          ),
        ),
      ),
    );
  }
}
