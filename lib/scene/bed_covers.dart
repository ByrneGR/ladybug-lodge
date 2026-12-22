import 'dart:ui' as ui;

import 'package:flame/components.dart';

import '../world/things.dart';
import '../world/tuck_in.dart';
import 'bed_pulse.dart';
import 'critter_sprite.dart';
import 'depth.dart';
import 'sprite_batch.dart';
import 'thing_sprite.dart';

/// A bed's covers while a bug naps in it ([TuckIn]): the quilt, cut from
/// the bed's own made-up look (`rest`, lit in its batch), drawn over the
/// bed's covers-off look (`sheet`) and the bug in it, slid back as far as
/// [TuckIn.cover] says: its turned-down band rides down to the foot and
/// the quilt under it folds away. Over it, while the bug lies there, its
/// feet poke out at the foot of the bed ([CritterSprite.renderLyingFeet]).
/// It sorts just in front of the bug, which sorts just in front of the
/// bed.
class BedCovers extends PositionComponent with DepthSorted {
  BedCovers({
    required this.bed,
    required this.slot,
    required this.tuck,
    required this.critter,
  }) {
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

  /// The bug napping under it.
  final CritterSprite critter;

  BedNap get _nap => bed.kind.nap!;

  /// How many rows the band has slid down now.
  /// The covers' bounce up as they snap to its chin ([TuckIn.settle]) is
  /// a row less.
  int get slid => (tuck.cover * _nap.cover.travel).round() - tuck.settle;

  @override
  double get footY => bed.foot.dy + 2;

  @override
  void render(ui.Canvas canvas) {
    final s = bed.shake;
    if (s == null) return _render(canvas);
    canvas.save();
    BedPulse.apply(canvas, s, ui.Offset(x, y));
    _render(canvas);
    canvas.restore();
  }

  void _render(ui.Canvas canvas) {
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
    if (tuck.lyingDown) {
      canvas
        ..save()
        ..translate(critter.x - x, critter.y - y);
      critter.renderLyingFeet(canvas);
      canvas.restore();
    }
  }

  @override
  void onRemove() {
    slot.remove();
    super.onRemove();
  }
}
