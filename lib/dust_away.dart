import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Shows [child] for [hold], then crumbles it into dust: a picture of it is
/// cut into little squares ([grain]) that come loose from the right edge
/// back and drift off up and to the right, fading ([dustTime]). Then it's
/// gone: nothing's drawn, and [onGone] is told so its owner can drop it.
///
/// It only counts down while nothing's open over it (a card, its help), and
/// a tap passes through it once it starts to go. [still] (Reduce Motion),
/// it just goes.
class DustAway extends StatefulWidget {
  const DustAway({
    required this.hold,
    required this.child,
    this.onGone,
    this.still = false,
    super.key,
  });

  final Duration hold;
  final Widget child;
  final VoidCallback? onGone;
  final bool still;

  /// How long it takes to blow away.
  static const dustTime = Duration(milliseconds: 1400);

  /// How big a grain of dust is.
  static const grain = 2.0;

  @override
  State<DustAway> createState() => _DustAwayState();
}

class _DustAwayState extends State<DustAway>
    with SingleTickerProviderStateMixin {
  final _picture = GlobalKey();
  late final _dust =
      AnimationController(vsync: this, duration: DustAway.dustTime)
        ..addStatusListener((status) {
          if (status == AnimationStatus.completed) _finish();
        });
  Timer? _hold;
  ui.Image? _image;
  double _ratio = 1;
  bool _going = false;
  bool _gone = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_going) return;
    _hold?.cancel();
    _hold = ModalRoute.isCurrentOf(context) ?? true
        ? Timer(widget.hold, _go)
        : null;
  }

  void _go() {
    _going = true;
    if (widget.still) {
      _finish();
      return;
    }
    // Just after a frame, when what's on screen is sure to be painted.
    WidgetsBinding.instance
      ..addPostFrameCallback((_) {
        if (!mounted) return;
        final box = _picture.currentContext?.findRenderObject();
        if (box is! RenderRepaintBoundary) return _finish();
        final ratio = MediaQuery.devicePixelRatioOf(context);
        setState(() {
          _ratio = ratio;
          _image = box.toImageSync(pixelRatio: ratio);
        });
        _dust.forward();
      })
      ..scheduleFrame();
  }

  void _finish() {
    if (!mounted) return;
    setState(() => _gone = true);
    widget.onGone?.call();
  }

  @override
  void dispose() {
    _hold?.cancel();
    _dust.dispose();
    _image?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final image = _image;
    final hidden = _gone || image != null;
    return IgnorePointer(
      ignoring: hidden,
      child: CustomPaint(
        foregroundPainter: image == null || _gone
            ? null
            : _DustPainter(image, _ratio, _dust),
        // Kept in place, so nothing round it moves as it goes.
        child: Visibility(
          visible: !hidden,
          maintainSize: true,
          maintainAnimation: true,
          maintainState: true,
          child: RepaintBoundary(key: _picture, child: widget.child),
        ),
      ),
    );
  }
}

/// [image]'s squares, each drifting off once its turn comes.
class _DustPainter extends CustomPainter {
  _DustPainter(this.image, this.ratio, this.share) : super(repaint: share);

  final ui.Image image;

  /// The image's pixels to one of the screen's points.
  final double ratio;
  final Animation<double> share;

  /// How much of the time one grain's flight takes; the rest is spent
  /// coming loose, the right edge first, a little raggedly.
  static const flight = 0.45;
  static const ragged = 0.15;

  @override
  void paint(Canvas canvas, Size size) {
    final cell = math.max(1, (DustAway.grain * ratio).round());
    final cols = (image.width / cell).ceil();
    final rows = (image.height / cell).ceil();
    final places = Float32List(cols * rows * 4);
    final cuts = Float32List(cols * rows * 4);
    final tints = Int32List(cols * rows);
    // The same dust every frame.
    final random = math.Random(7);
    var n = 0;
    for (var y = 0; y < rows; y++) {
      for (var x = 0; x < cols; x++) {
        final a = random.nextDouble();
        final b = random.nextDouble();
        final c = random.nextDouble();
        final loose = (1 - x / cols) * (1 - flight - ragged) + a * ragged;
        final t = ((share.value - loose) / flight).clamp(0.0, 1.0);
        if (t >= 1) continue;
        final out = t * t * (3 - 2 * t);
        final dx = out * (14 + 34 * b);
        final dy = -out * (4 + 26 * c) + 3 * math.sin(t * math.pi * 2 + a * 6);
        final i = n * 4;
        places[i] = (1 - 0.5 * t) / ratio;
        places[i + 1] = 0;
        places[i + 2] = x * cell / ratio + dx;
        places[i + 3] =
            y * cell / ratio + (t == 0 ? 0 : dy * math.min(1, t * 5));
        cuts[i] = (x * cell).toDouble();
        cuts[i + 1] = (y * cell).toDouble();
        cuts[i + 2] = math.min((x + 1) * cell, image.width).toDouble();
        cuts[i + 3] = math.min((y + 1) * cell, image.height).toDouble();
        tints[n] = ((255 * (1 - t * t)).round() << 24) | 0xFFFFFF;
        n++;
      }
    }
    if (n == 0) return;
    canvas.drawRawAtlas(
      image,
      Float32List.sublistView(places, 0, n * 4),
      Float32List.sublistView(cuts, 0, n * 4),
      Int32List.sublistView(tints, 0, n),
      BlendMode.modulate,
      null,
      Paint()
        ..isAntiAlias = false
        ..filterQuality = FilterQuality.none,
    );
  }

  @override
  bool shouldRepaint(_DustPainter old) => old.image != image;
}
