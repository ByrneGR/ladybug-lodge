import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'art/palette.dart';
import 'pixel_sprite.dart';
import 'world/field_book.dart';

/// The book's colors: cozy wood panels, as the shop's, with a cream page.
abstract final class _Book {
  static const panel = Palette.wood2;
  static const edge = Palette.wood8;
  static const text = Palette.cream3;
  static const soft = Palette.cream1;
  static const page = Palette.cream3;
  static const ink = Palette.wood0;
  static const pen = Palette.coral1;
}

/// [page]'s kind grown all the way up, crisp: a plant's last stage, a
/// bug's grown stage's first frame. A [silhouette] is its shape alone, in
/// one soft brown, for a page not yet crossed off.
class BookPicture extends StatelessWidget {
  const BookPicture({
    required this.page,
    this.zoom = 1,
    this.silhouette = false,
    super.key,
  });

  final BookPage page;
  final double zoom;
  final bool silhouette;

  @override
  Widget build(BuildContext context) {
    final picture = switch (page) {
      BookPage(:final plant?) => PixelSprite(
        asset: 'assets/images/${plant.stages.last.sprite}',
        size: plant.size,
        zoom: zoom,
      ),
      BookPage(:final bug?) => PixelSprite(
        asset: 'assets/images/${bug.grown.look.sprite}',
        size: bug.grown.size,
        frames: bug.grown.poses.length,
        zoom: zoom,
      ),
      _ => const SizedBox.shrink(),
    };
    if (!silhouette) return picture;
    return ColorFiltered(
      colorFilter: ColorFilter.mode(
        Palette.wood6.withValues(alpha: 0.55),
        BlendMode.srcIn,
      ),
      child: picture,
    );
  }
}

/// A little closed field book with a ribbon, in pixels, for its button.
class BookIcon extends StatelessWidget {
  const BookIcon({this.size = 24, super.key});

  /// About how tall it's drawn, in logical pixels.
  final double size;

  /// Row by row: `o` outline, `c` cover, `d` its shade, `l` the label,
  /// `k` the label's writing, `p` the pages' edge, `r` the ribbon.
  static const pixels = [
    '.ooooooooo.',
    'occcccccdpo',
    'occllllcdpo',
    'occlkkkcdpo',
    'occllllcdpo',
    'occcccccdpo',
    'occcccccdpo',
    'occcccccdpo',
    'oddddddddpo',
    '.ooooooooo.',
    '...or......',
    '...r.......',
  ];

  static const colors = {
    'o': Palette.wood0,
    'c': Palette.fern4,
    'd': Palette.fern2,
    'l': Palette.cream3,
    'k': Palette.wood6,
    'p': Palette.cream2,
    'r': Palette.coral1,
  };

  @override
  Widget build(BuildContext context) {
    final ratio = MediaQuery.devicePixelRatioOf(context);
    final pixel = math.max(1, (size / pixels.length * ratio).round()) / ratio;
    return CustomPaint(
      size: Size(pixels.first.length * pixel, pixels.length * pixel),
      painter: _IconPainter(pixel),
    );
  }
}

class _IconPainter extends CustomPainter {
  _IconPainter(this.pixel);
  final double pixel;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..isAntiAlias = false;
    for (final (y, row) in BookIcon.pixels.indexed) {
      for (var x = 0; x < row.length; x++) {
        final color = BookIcon.colors[row[x]];
        if (color == null) continue;
        canvas.drawRect(
          Rect.fromLTWH(x * pixel, y * pixel, pixel, pixel),
          paint..color = color,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_IconPainter old) => old.pixel != pixel;
}

/// The round wooden button that opens the field book.
class BookButton extends StatelessWidget {
  const BookButton({required this.onTap, super.key});
  final VoidCallback onTap;

  static const size = 44.0;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: 'Field book',
    triggerMode: TooltipTriggerMode.longPress,
    child: Semantics(
      button: true,
      label: 'Field book',
      excludeSemantics: true,
      child: Material(
        color: _Book.panel.withValues(alpha: 0.92),
        shape: const CircleBorder(
          side: BorderSide(color: _Book.edge, width: 2),
        ),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: () {
            HapticFeedback.selectionClick();
            onTap();
          },
          child: const SizedBox.square(
            dimension: size,
            child: Center(child: BookIcon()),
          ),
        ),
      ),
    ),
  );
}

/// When a page was crossed off, as the book writes it: "Dec 13".
String crossedOnLabel(DateTime at) {
  const months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];
  final local = at.toLocal();
  return '${months[local.month - 1]} ${local.day}';
}

/// The field book, open: a page for every kind of plant and bug, a line
/// each, crossed off in pen once one has been grown all the way up (its
/// picture in color, the day it was), the rest a faint silhouette.
class FieldBookSheet extends StatelessWidget {
  const FieldBookSheet({
    required this.book,
    required this.pages,
    required this.onClose,
    super.key,
  });

  final FieldBook book;
  final List<BookPage> pages;
  final VoidCallback onClose;

  /// What it says under the count.
  static const hint = 'Grow each one all the way up to cross it off';

  @override
  Widget build(BuildContext context) {
    final plants = pages.where((p) => p.plant != null).toList();
    final bugs = pages.where((p) => p.bug != null).toList();
    final done = book.countIn(pages);
    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.75,
      ),
      padding: EdgeInsets.fromLTRB(
        20,
        12,
        12,
        MediaQuery.paddingOf(context).bottom + 16,
      ),
      decoration: const BoxDecoration(
        color: _Book.panel,
        border: Border(top: BorderSide(color: _Book.edge, width: 2)),
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const BookIcon(size: 20),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  'Field book',
                  style: TextStyle(
                    color: _Book.text,
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Text(
                '$done of ${pages.length} crossed off',
                style: const TextStyle(color: _Book.soft, fontSize: 13),
              ),
              IconButton(
                tooltip: 'Close',
                onPressed: onClose,
                icon: const Icon(Icons.close, color: _Book.soft),
              ),
            ],
          ),
          const Text(hint, style: TextStyle(color: _Book.soft, fontSize: 13)),
          const SizedBox(height: 10),
          Flexible(
            child: Container(
              decoration: BoxDecoration(
                color: _Book.page,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: _Book.edge, width: 2),
              ),
              margin: const EdgeInsets.only(right: 8),
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.symmetric(vertical: 8),
                children: [
                  if (plants.isNotEmpty) const _Heading('Plants'),
                  for (final p in plants)
                    BookLine(page: p, crossedAt: book.crossedAt(p.id)),
                  if (bugs.isNotEmpty) const _Heading('Bugs'),
                  for (final p in bugs)
                    BookLine(page: p, crossedAt: book.crossedAt(p.id)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 8, 16, 2),
    child: Text(
      text,
      style: const TextStyle(
        color: Palette.wood6,
        fontSize: 13,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.5,
      ),
    ),
  );
}

/// One line of the book: a kind's picture and name, crossed off in pen
/// with a tick and the day once [crossedAt] is set.
class BookLine extends StatelessWidget {
  const BookLine({required this.page, required this.crossedAt, super.key});

  final BookPage page;
  final DateTime? crossedAt;

  /// The picture's box, in logical pixels: every kind's grown picture
  /// fits in it.
  static const pictureBox = Size(84, 72);

  @override
  Widget build(BuildContext context) {
    final at = crossedAt;
    final done = at != null;
    return Semantics(
      label: done
          ? '${page.name}, crossed off ${crossedOnLabel(at)}'
          : '${page.name}, not grown yet',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Row(
          children: [
            SizedBox.fromSize(
              size: pictureBox,
              child: Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: BookPicture(page: page, silhouette: !done),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  CrossedOutName(name: page.name, crossed: done ? 1 : 0),
                  const SizedBox(height: 2),
                  Text(
                    done ? 'Grown ${crossedOnLabel(at)}' : 'Not grown yet',
                    style: const TextStyle(color: Palette.wood6, fontSize: 12),
                  ),
                ],
              ),
            ),
            if (done) const _Tick() else const SizedBox(width: 28),
          ],
        ),
      ),
    );
  }
}

/// A pen tick, for a line crossed off.
class _Tick extends StatelessWidget {
  const _Tick();

  @override
  Widget build(BuildContext context) => const SizedBox.square(
    dimension: 28,
    child: CustomPaint(painter: _TickPainter()),
  );
}

class _TickPainter extends CustomPainter {
  const _TickPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    canvas.drawPath(
      Path()
        ..moveTo(w * 0.18, h * 0.52)
        ..quadraticBezierTo(w * 0.3, h * 0.62, w * 0.42, h * 0.8)
        ..quadraticBezierTo(w * 0.58, h * 0.4, w * 0.86, h * 0.16),
      Paint()
        ..color = _Book.pen
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.5
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_TickPainter old) => false;
}

/// A kind's name, with a pen line struck through it [crossed] of the way
/// across (0 to 1), a little slanted, as a hand crosses a list off.
class CrossedOutName extends StatelessWidget {
  const CrossedOutName({
    required this.name,
    required this.crossed,
    this.size = 18,
    this.color = _Book.ink,
    super.key,
  });

  final String name;
  final double crossed;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) => CustomPaint(
    foregroundPainter: _StrikePainter(crossed, size),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: Text(
        name,
        style: TextStyle(
          color: color,
          fontFamily: 'Georgia',
          fontSize: size,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
  );
}

class _StrikePainter extends CustomPainter {
  const _StrikePainter(this.share, this.fontSize);
  final double share;
  final double fontSize;

  @override
  void paint(Canvas canvas, Size size) {
    if (share <= 0) return;
    final from = Offset(-2, size.height * 0.6);
    final to = Offset(size.width + 2, size.height * 0.48);
    final end = Offset.lerp(from, to, share.clamp(0.0, 1.0))!;
    canvas.drawLine(
      from,
      end,
      Paint()
        ..color = _Book.pen
        ..strokeWidth = math.max(2.5, fontSize / 7)
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_StrikePainter old) =>
      old.share != share || old.fontSize != fontSize;
}

/// How long the jar's crossed-off moment runs.
const crossedOffDuration = Duration(milliseconds: 3400);

/// After v1's discovery moment: the first time a kind is grown all the
/// way up, its picture pops up over the jar in a glow of light rays, its
/// name is crossed off in pen, then it flies into the book's button at
/// [target]. [onDone] runs when it lands; a tap skips ahead.
class CrossedOffMoment extends StatefulWidget {
  const CrossedOffMoment({
    required this.page,
    required this.target,
    required this.onDone,
    super.key,
  });

  final BookPage page;
  final GlobalKey target;
  final VoidCallback onDone;

  @override
  State<CrossedOffMoment> createState() => _CrossedOffMomentState();
}

class _CrossedOffMomentState extends State<CrossedOffMoment>
    with SingleTickerProviderStateMixin {
  late final _time = AnimationController(
    vsync: this,
    duration: crossedOffDuration,
  );
  bool _done = false;

  @override
  void initState() {
    super.initState();
    _time.forward().whenComplete(_finish);
  }

  void _finish() {
    if (_done || !mounted) return;
    _done = true;
    widget.onDone();
  }

  @override
  void dispose() {
    _time.dispose();
    super.dispose();
  }

  /// The book button's middle, in this widget's coordinates.
  Offset? _target() {
    final self = context.findRenderObject() as RenderBox?;
    final button =
        widget.target.currentContext?.findRenderObject() as RenderBox?;
    if (self == null || button == null || !self.hasSize) return null;
    return self.globalToLocal(
      button.localToGlobal(button.size.center(Offset.zero)),
    );
  }

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    label: '${widget.page.name} crossed off in your field book',
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _finish,
      child: LayoutBuilder(
        builder: (context, box) => AnimatedBuilder(
          animation: _time,
          builder: (context, _) {
            final t = _time.value;
            double phase(double from, double to) =>
                ((t - from) / (to - from)).clamp(0.0, 1.0);
            final dim = phase(0, 0.1) * (1 - phase(0.8, 0.97));
            final pop = Curves.elasticOut.transform(phase(0.04, 0.4));
            final strike = Curves.easeInOut.transform(phase(0.34, 0.5));
            final fly = Curves.easeInCubic.transform(phase(0.72, 0.95));
            final words = phase(0.16, 0.28) * (1 - phase(0.68, 0.76));
            final center = Offset(box.maxWidth / 2, box.maxHeight * 0.4);
            final end = _target() ?? const Offset(32, 100);
            // Arcs up and over on the way to the book.
            final point =
                Offset.lerp(center, end, fly)! +
                Offset(0, -120 * 4 * fly * (1 - fly));
            final size = 150 * pop * (1 - 0.8 * fly);
            return Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned.fill(
                  child: ColoredBox(
                    color: Palette.wood0.withValues(alpha: 0.7 * dim),
                  ),
                ),
                if (fly < 1)
                  Positioned(
                    left: point.dx - 170,
                    top: point.dy - 170,
                    child: Opacity(
                      opacity: phase(0.02, 0.15) * (1 - fly),
                      child: Transform.rotate(
                        angle: t * math.pi * 0.6,
                        child: CustomPaint(
                          size: const Size.square(340),
                          painter: _RaysPainter(
                            scale: (pop * (1 - 0.7 * fly)).clamp(0.0, 1.2),
                          ),
                        ),
                      ),
                    ),
                  ),
                if (size > 1)
                  Positioned(
                    left: point.dx - size / 2,
                    top: point.dy - size / 2,
                    child: Opacity(
                      opacity: 1 - phase(0.93, 0.97),
                      child: Container(
                        width: size,
                        height: size,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: _Book.page,
                          border: Border.all(
                            color: Palette.glow3,
                            width: 4 * (1 - 0.6 * fly),
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Palette.glow2.withValues(alpha: 0.65),
                              blurRadius: 24,
                            ),
                          ],
                        ),
                        padding: EdgeInsets.all(size * 0.16),
                        child: FittedBox(
                          child: BookPicture(page: widget.page, zoom: 2),
                        ),
                      ),
                    ),
                  ),
                Positioned(
                  left: 24,
                  right: 24,
                  top: center.dy + 100,
                  child: Opacity(
                    opacity: words,
                    child: Transform.translate(
                      offset: Offset(0, 12 * (1 - words)),
                      child: Column(
                        children: [
                          const Text(
                            'Grown all the way up!',
                            style: TextStyle(
                              color: Palette.glow3,
                              fontWeight: FontWeight.w700,
                              fontSize: 16,
                              letterSpacing: 1,
                            ),
                          ),
                          const SizedBox(height: 6),
                          CrossedOutName(
                            name: widget.page.name,
                            crossed: strike,
                            size: 30,
                            color: _Book.text,
                          ),
                          const SizedBox(height: 6),
                          const Text(
                            'Crossed off in your field book',
                            style: TextStyle(color: _Book.soft),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    ),
  );
}

/// Soft golden rays fanning out from the middle.
class _RaysPainter extends CustomPainter {
  const _RaysPainter({required this.scale});

  final double scale;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final reach = size.shortestSide / 2 * scale;
    if (reach <= 0) return;
    final rayColor = Palette.glow3;
    final paint = Paint()
      ..shader = RadialGradient(
        colors: [
          rayColor.withValues(alpha: 0.8),
          rayColor.withValues(alpha: 0),
        ],
        stops: const [0, 1],
      ).createShader(Rect.fromCircle(center: center, radius: reach));
    const rays = 12;
    for (var i = 0; i < rays; i++) {
      final angle = i * 2 * math.pi / rays;
      canvas.drawPath(
        Path()
          ..moveTo(center.dx, center.dy)
          ..lineTo(
            center.dx + math.cos(angle - 0.12) * reach,
            center.dy + math.sin(angle - 0.12) * reach,
          )
          ..lineTo(
            center.dx + math.cos(angle + 0.12) * reach,
            center.dy + math.sin(angle + 0.12) * reach,
          )
          ..close(),
        paint,
      );
    }
    final glow = reach * 0.45;
    final glowColor = Palette.cream3;
    canvas.drawCircle(
      center,
      glow,
      Paint()
        ..shader = RadialGradient(
          colors: [
            glowColor.withValues(alpha: 0.6),
            glowColor.withValues(alpha: 0),
          ],
          stops: const [0, 1],
        ).createShader(Rect.fromCircle(center: center, radius: glow)),
    );
  }

  @override
  bool shouldRepaint(_RaysPainter old) => old.scale != scale;
}
