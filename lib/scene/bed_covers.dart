import 'dart:ui' as ui;

import 'package:flame/components.dart';

import '../art/palette.dart';
import '../world/things.dart';
import '../world/tuck_in.dart';
import 'depth.dart';
import 'sprite_batch.dart';
import 'thing_sprite.dart';

/// A bed's covers while a bug naps in it ([TuckIn]): the quilt, cut from
/// the bed's own made-up look (`rest`, lit in its batch), drawn over the
/// bed's covers-off look (`sheet`) and the bug in it, slid back as far as
/// [TuckIn.cover] says: its turned-down band rides down to the foot and
/// the quilt under it folds away. Under it, while the bug lies there, a
/// lump of its shell (a stand-in, on the palette, till its lying art is
/// drawn). It sorts just in front of the bug, which sorts just in front of
/// the bed.
class BedCovers extends PositionComponent with DepthSorted {
  BedCovers({required this.bed, required this.slot, required this.tuck}) {
    final p = bed.topLeft;
    position = Vector2(p.dx, p.dy);
    size = Vector2(bed.kind.size.width, bed.kind.size.height);
    slot
      ..cell = bed.kind.cellOf('rest')
      ..offset = p
      ..depth = bed.slot.depth;
    updateDepth();
  }

  final ThingSprite bed;

  /// The bed's made-up look, in its kind's batch: the quilt is cut from it.
  final SpriteSlot slot;

  /// The nap it covers.
  final TuckIn tuck;

  BedNap get _nap => bed.kind.nap!;

  /// How many rows the band has slid down now.
  /// The covers' bounce up as they snap to its chin ([TuckIn.settle]) is
  /// a row less.
  int get slid => (tuck.cover * _nap.cover.travel).round() - tuck.settle;

  @override
  double get footY => bed.foot.dy + 2;

  @override
  void render(ui.Canvas canvas) {
    if (tuck.lyingDown) _renderLump(canvas);
    final c = _nap.cover, d = slid.toDouble(), w = bed.kind.size.width;
    // The quilt under the band, as far down as it still covers.
    final under = c.top + c.band + (d < 0 ? 0.0 : d);
    if (under < c.bottom) {
      final rows = ui.Rect.fromLTRB(0, under, w, c.bottom.toDouble());
      slot.batch.renderPart(canvas, slot, rows, rows);
    }
    // The band, slid down.
    final band = ui.Rect.fromLTRB(0, c.top.toDouble(), w, c.top + c.band + .0);
    slot.batch.renderPart(canvas, slot, band, band.shift(ui.Offset(0, d)));
  }

  /// The bug's shell lying under where the covers go: a rounded red lump
  /// with a few spots, from its chin to the mattress's front.
  void _renderLump(ui.Canvas canvas) {
    final mid = _nap.mouth.dx;
    final top = _nap.mouth.dy + 4, bottom = _nap.climbOn.dy - 1;
    final paint = ui.Paint();
    for (var y = top; y <= bottom; y++) {
      final k = (y - top) / (bottom - top);
      final half = (9 + 4 * (1 - (2 * k - 1) * (2 * k - 1))).roundToDouble();
      for (var x = mid - half; x <= mid + half; x++) {
        final edge = x == mid - half || x == mid + half || y == bottom;
        final lit = x < mid - half / 3 && y < top + 3;
        final spot = _spots.any(
          (s) => (s - ui.Offset(x - mid, y - top)).distance < 1.6,
        );
        paint.color = edge
            ? Palette.chitin1
            : spot
            ? Palette.chitin2
            : lit
            ? Palette.shell4
            : x > mid + half / 2
            ? Palette.shell2
            : Palette.shell3;
        canvas.drawRect(ui.Rect.fromLTWH(x, y, 1, 1), paint);
      }
    }
  }

  static const _spots = [ui.Offset(-6, 3), ui.Offset(5, 4), ui.Offset(-2, 7)];

  @override
  void onRemove() {
    slot.remove();
    super.onRemove();
  }
}
