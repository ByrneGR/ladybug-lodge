import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'art/palette.dart';
import 'pixel_sprite.dart';
import 'scene/egg_letter.dart';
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

/// [page]'s picture, crisp: a plant's last stage, the first frame of a
/// bug's stage. A [silhouette] is its shape alone, in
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
      BookPage(:final stage?) => PixelSprite(
        asset: 'assets/images/${stage.look.sprite}',
        size: stage.size,
        frames: stage.poses.length,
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

/// The field book, open, kept like a yearbook: an entry for every kind of
/// plant and each stage of every bug ([BookPage]), crossed off in pen
/// once it's been grown or raised (its portrait in color, the day it was
/// and a fun fact), the rest a faint silhouette. It opens on the [fresh]
/// entries, just crossed off, marked new.
///
/// Its second tab, Keepsakes, holds the letters read off eggs ([letters]),
/// each opened again with a tap ([onOpenLetter]).
class FieldBookSheet extends StatefulWidget {
  const FieldBookSheet({
    required this.book,
    required this.pages,
    required this.onClose,
    this.fresh = const {},
    this.letters = const [],
    this.onOpenLetter,
    super.key,
  });

  /// The letters kept, as the Keepsakes tab lists them: what each is
  /// called ("A letter from Scout", "Dotty's letter") and when it was read.
  final List<({String title, DateTime readAt})> letters;

  /// Opens the [letters] entry at an index again.
  final ValueChanged<int>? onOpenLetter;

  /// Its tabs' names.
  static const bookTab = 'Field book', keepsakesTab = 'Keepsakes';

  /// What the Keepsakes tab says with nothing kept.
  static const noKeepsakes = 'Letters and treasures you find go here';

  final FieldBook book;
  final List<BookPage> pages;
  final VoidCallback onClose;

  /// The ids of pages just crossed off: marked new, and scrolled to.
  final Set<String> fresh;

  /// What it says under the count.
  static const hint = 'Grow each plant and raise each bug to cross them off';

  @override
  State<FieldBookSheet> createState() => _FieldBookSheetState();
}

class _FieldBookSheetState extends State<FieldBookSheet> {
  /// The first fresh entry, to scroll to.
  final _freshKey = GlobalKey();

  /// Whether the Keepsakes tab is open.
  bool _keepsakes = false;

  Widget _tab(String name, bool on, VoidCallback onTap) => Padding(
    padding: const EdgeInsets.only(right: 8),
    child: Material(
      color: on ? _Book.page : Colors.transparent,
      shape: StadiumBorder(
        side: BorderSide(color: on ? _Book.edge : _Book.soft, width: 1.5),
      ),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          child: Text(
            name,
            style: TextStyle(
              color: on ? _Book.ink : _Book.soft,
              fontSize: 14,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    ),
  );

  Widget _keepsakeList() {
    final letters = widget.letters;
    if (letters.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(20),
        child: Text(
          FieldBookSheet.noKeepsakes,
          style: TextStyle(
            color: _Book.ink.withValues(alpha: 0.6),
            fontSize: 14,
          ),
        ),
      );
    }
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _Heading('Letters'),
          for (final (i, l) in letters.indexed)
            InkWell(
              onTap: () => widget.onOpenLetter?.call(i),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                child: Row(
                  children: [
                    const LetterIcon(size: 22),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        l.title,
                        style: const TextStyle(
                          color: _Book.ink,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    Text(
                      'Read ${crossedOnLabel(l.readAt)}',
                      style: TextStyle(
                        color: _Book.ink.withValues(alpha: 0.6),
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    _showFresh();
  }

  @override
  void didUpdateWidget(FieldBookSheet old) {
    super.didUpdateWidget(old);
    if (!setEquals(old.fresh, widget.fresh)) _showFresh();
  }

  void _showFresh() {
    if (widget.fresh.isEmpty) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final entry = _freshKey.currentContext;
      if (entry == null || !entry.mounted) return;
      Scrollable.ensureVisible(
        entry,
        alignment: 0.2,
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 450),
        curve: Curves.easeOutCubic,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final pages = widget.pages;
    final book = widget.book;
    final plants = pages.where((p) => p.plant != null).toList();
    final bugs = pages.where((p) => p.bug != null).toList();
    final done = book.countIn(pages);
    final firstFresh = pages
        .where((p) => widget.fresh.contains(p.id))
        .firstOrNull;
    var n = 0;
    // An entry has nothing more to show, so a tap on one closes the book
    // and the player is back in the jar.
    Widget entry(BookPage p) => GestureDetector(
      key: identical(p, firstFresh) ? _freshKey : null,
      behavior: HitTestBehavior.opaque,
      onTap: widget.onClose,
      child: BookLine(
        page: p,
        crossedAt: book.crossedAt(p.id),
        fresh: widget.fresh.contains(p.id),
        tilt: (n++).isEven ? -1 : 1,
      ),
    );
    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.8,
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
                onPressed: widget.onClose,
                icon: const Icon(Icons.close, color: _Book.soft),
              ),
            ],
          ),
          Row(
            children: [
              _tab(
                FieldBookSheet.bookTab,
                !_keepsakes,
                () => setState(() => _keepsakes = false),
              ),
              _tab(
                FieldBookSheet.keepsakesTab,
                _keepsakes,
                () => setState(() => _keepsakes = true),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (!_keepsakes)
            const Text(
              FieldBookSheet.hint,
              style: TextStyle(color: _Book.soft, fontSize: 13),
            ),
          const SizedBox(height: 10),
          if (_keepsakes)
            Flexible(
              child: Container(
                decoration: BoxDecoration(
                  color: _Book.page,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: _Book.edge, width: 2),
                ),
                margin: const EdgeInsets.only(right: 8),
                clipBehavior: Clip.antiAlias,
                child: _keepsakeList(),
              ),
            )
          else
            Flexible(
              child: Container(
                decoration: BoxDecoration(
                  color: _Book.page,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: _Book.edge, width: 2),
                ),
                margin: const EdgeInsets.only(right: 8),
                clipBehavior: Clip.antiAlias,
                // Every entry is built, so a fresh one can be scrolled to.
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (plants.isNotEmpty) const _Heading('Plants'),
                      for (final p in plants) entry(p),
                      for (final kind in {for (final b in bugs) b.bug!}) ...[
                        _Heading('Bugs · ${kind.name}'),
                        for (final p in bugs.where((b) => b.bug == kind))
                          entry(p),
                      ],
                    ],
                  ),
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
    padding: const EdgeInsets.fromLTRB(16, 10, 16, 2),
    child: Row(
      children: [
        Text(
          text,
          style: const TextStyle(
            color: Palette.wood6,
            fontSize: 13,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.5,
          ),
        ),
        const SizedBox(width: 8),
        const Expanded(child: Divider(color: Palette.wood6, thickness: 1)),
      ],
    ),
  );
}

/// One entry of the book, as in a yearbook: its portrait, taped in a
/// little crooked ([tilt]), and its name, crossed off in pen with a tick,
/// the day and its fun fact once [crossedAt] is set. A [fresh] one, just
/// crossed off, glows gold and is stamped new.
class BookLine extends StatelessWidget {
  const BookLine({
    required this.page,
    required this.crossedAt,
    this.fresh = false,
    this.tilt = 1,
    super.key,
  });

  final BookPage page;
  final DateTime? crossedAt;
  final bool fresh;

  /// Which way its portrait leans: -1 left, 1 right.
  final int tilt;

  /// The portrait's box, in logical pixels: every picture fits in it.
  static const pictureBox = Size(84, 72);

  /// What it says in place of the fact before it's crossed off.
  static const factHidden = 'Cross it off to learn a fun fact';

  /// What it says under the name: "Hatched Dec 13", "Not grown yet".
  String get dayLabel {
    final at = crossedAt;
    if (at != null) return '${page.crossedVerb} ${crossedOnLabel(at)}';
    return page.plant != null ? 'Not grown yet' : 'Not raised yet';
  }

  @override
  Widget build(BuildContext context) {
    final at = crossedAt;
    final done = at != null;
    final fact = page.fact;
    return Semantics(
      label: [
        if (done)
          '${page.name}, crossed off ${crossedOnLabel(at)}'
        else
          '${page.name}, ${dayLabel.toLowerCase()}',
        if (fresh) 'new',
        if (done && fact != null) 'Fun fact: $fact',
      ].join('. '),
      excludeSemantics: true,
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        padding: const EdgeInsets.fromLTRB(6, 8, 4, 8),
        decoration: BoxDecoration(
          color: fresh ? Palette.cream2.withValues(alpha: 0.6) : null,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: fresh ? Palette.glow3 : Colors.transparent,
            width: 2,
          ),
          boxShadow: [
            if (fresh)
              BoxShadow(
                color: Palette.glow2.withValues(alpha: 0.45),
                blurRadius: 12,
              ),
          ],
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _Portrait(page: page, done: done, fresh: fresh, tilt: tilt),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: CrossedOutName(
                          name: page.name,
                          crossed: done ? 1 : 0,
                        ),
                      ),
                      if (done) const _Tick(),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    dayLabel,
                    style: const TextStyle(color: Palette.wood6, fontSize: 12),
                  ),
                  if (fact != null) ...[
                    const SizedBox(height: 6),
                    if (done) ...[
                      const Text(
                        'FUN FACT',
                        style: TextStyle(
                          color: _Book.pen,
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.2,
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        fact,
                        style: const TextStyle(
                          color: _Book.ink,
                          fontFamily: 'Georgia',
                          fontStyle: FontStyle.italic,
                          fontSize: 13,
                          height: 1.3,
                        ),
                      ),
                    ] else
                      Text(
                        factHidden,
                        style: TextStyle(
                          color: Palette.wood6.withValues(alpha: 0.7),
                          fontStyle: FontStyle.italic,
                          fontSize: 12,
                        ),
                      ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// An entry's portrait: its picture on a cream card in a white frame, a
/// strip of tape over its top, leaning a little; a faint silhouette in a
/// plain frame till it's crossed off, and a fresh one stamped "New!".
class _Portrait extends StatelessWidget {
  const _Portrait({
    required this.page,
    required this.done,
    required this.fresh,
    required this.tilt,
  });

  final BookPage page;
  final bool done;
  final bool fresh;
  final int tilt;

  @override
  Widget build(BuildContext context) {
    final photo = Container(
      padding: const EdgeInsets.fromLTRB(5, 5, 5, 12),
      decoration: BoxDecoration(
        color: done ? Palette.cream3 : Palette.cream2,
        border: Border.all(
          color: done ? Palette.wood6 : Palette.wood6.withValues(alpha: 0.4),
        ),
        boxShadow: [
          if (done)
            BoxShadow(
              color: Palette.wood0.withValues(alpha: 0.25),
              offset: const Offset(1, 2),
              blurRadius: 2,
            ),
        ],
      ),
      child: Container(
        color: done ? Palette.cream1 : Palette.cream2,
        child: SizedBox.fromSize(
          size: BookLine.pictureBox,
          child: Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: BookPicture(page: page, silhouette: !done),
            ),
          ),
        ),
      ),
    );
    if (!done) return photo;
    return Transform.rotate(
      angle: 0.035 * tilt,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          photo,
          // A strip of tape over its top.
          Positioned(
            top: -6,
            left: 0,
            right: 0,
            child: Center(
              child: Transform.rotate(
                angle: -0.08 * tilt,
                child: Container(
                  width: 38,
                  height: 12,
                  color: Palette.blush2.withValues(alpha: 0.75),
                ),
              ),
            ),
          ),
          if (fresh)
            Positioned(
              right: -10,
              bottom: -4,
              child: Transform.rotate(
                angle: -0.25,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 1,
                  ),
                  decoration: BoxDecoration(
                    color: _Book.page,
                    border: Border.all(color: _Book.pen, width: 2),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: const Text(
                    'New!',
                    style: TextStyle(
                      color: _Book.pen,
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
            ),
        ],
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
                          Text(
                            widget.page.headline,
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

/// A letter, folded and tied with twine ([EggLetter.pixels]), drawn crisp
/// in palette pixels for the Keepsakes.
class LetterIcon extends StatelessWidget {
  const LetterIcon({super.key, this.size = 18});

  /// About how wide it's drawn, in logical pixels.
  final double size;

  @override
  Widget build(BuildContext context) {
    const pixels = EggLetter.pixels;
    final ratio = MediaQuery.devicePixelRatioOf(context);
    final pixel =
        math.max(1, (size / pixels.first.length * ratio).round()) / ratio;
    return CustomPaint(
      size: Size(pixels.first.length * pixel, pixels.length * pixel),
      painter: _LetterPainter(pixel),
    );
  }
}

class _LetterPainter extends CustomPainter {
  _LetterPainter(this.pixel);
  final double pixel;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..isAntiAlias = false;
    for (final (y, row) in EggLetter.pixels.indexed) {
      for (var x = 0; x < row.length; x++) {
        final color = EggLetter.colors[row[x]];
        if (color == null) continue;
        canvas.drawRect(
          Rect.fromLTWH(x * pixel, y * pixel, pixel, pixel),
          paint..color = color,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_LetterPainter old) => old.pixel != pixel;
}
