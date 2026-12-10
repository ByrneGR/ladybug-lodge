import 'dart:typed_data';
import 'dart:ui' as ui;

import 'breeze.dart';
import 'offscreen.dart';
import 'scene_light.dart';
import 'terrarium_game.dart';

/// A sprite sheet and its maps for the light shader: cells of [cell]
/// pixels, [columns] to a row, read row by row, each drawn at its own size
/// in the jar (a pixel of the sheet is a pixel of the jar). [colors] is as
/// painted;
/// [index] the same as palette indices ([PaletteIndex]); [haze] each pixel's
/// share of its sprite's haze.
class SpriteSheet {
  const SpriteSheet({
    required this.colors,
    required this.index,
    required this.normal,
    required this.occlusion,
    required this.haze,
    required this.cell,
    required this.columns,
    this.footRow,
  });

  /// The row of each cell its sprite stands on, if it stands up
  /// ([SpriteBatchLayout.footRow]).
  final double? footRow;

  final ui.Image colors;
  final ui.Image index;
  final ui.Image normal;
  final ui.Image occlusion;
  final ui.Image haze;
  final ui.Size cell;
  final int columns;

  /// Where cell [n] starts on the sheet, in its own pixels.
  ui.Offset cellOrigin(int n) =>
      ui.Offset((n % columns) * cell.width, (n ~/ columns) * cell.height);

  ui.Size get size =>
      ui.Size(colors.width.toDouble(), colors.height.toDouble());
}

/// One sprite in a [SpriteBatch]: which cell of the sheet it shows, where
/// its top-left is in the jar (art pixels, may be fractional) and how far
/// back it is for the haze (0..1). Set them as it moves; the batch relights
/// at its next [SpriteBatch.relight].
class SpriteSlot {
  SpriteSlot._(this.batch);

  final SpriteBatch batch;
  int cell = 0;
  ui.Offset offset = ui.Offset.zero;
  double depth = 0;

  SlotLight get light => SlotLight(cell, offset, depth);

  /// Draws it as lit (or as painted, without the shader) at the canvas's
  /// origin, a cell in size ([SpriteSheet.cell]).
  void render(ui.Canvas canvas) => batch.render(canvas, this);

  void remove() => batch.remove(this);
}

/// Lights every sprite of one kind (one [SpriteSheet]) together: each pass
/// of the light shader lights up to [SceneLight.maxSlots] of them side by
/// side into one image, a slot each, where each one is and as far back as
/// it is. So a jar full of the same critter costs one offscreen image per
/// change of light or movement, not one per critter.
class SpriteBatch {
  SpriteBatch(this.sheet, {required this.ramps, ui.FragmentProgram? program})
    : _program = program; // ignore: prefer_initializing_formals

  final SpriteSheet sheet;

  /// The sprite light ramps (`sprite_ramps.png`).
  final ui.Image ramps;
  final ui.FragmentProgram? _program;

  final _slots = <SpriteSlot>[];
  final _chunks = <_Chunk>[];

  /// How many times a pass has been lit (for tests).
  int relights = 0;

  bool get hasShader => _program != null;

  Iterable<SpriteSlot> get slots => _slots;

  SpriteSlot add() {
    final slot = SpriteSlot._(this);
    _slots.add(slot);
    return slot;
  }

  void remove(SpriteSlot slot) => _slots.remove(slot);

  /// Relights each pass whose sprites moved, or all of them if the light or
  /// the beams changed since they were lit.
  void relight(TerrariumGame game) {
    final program = _program;
    if (program == null) return;
    const max = SceneLight.maxSlots;
    final needed = (_slots.length + max - 1) ~/ max;
    while (_chunks.length > needed) {
      _chunks.removeLast().dispose();
    }
    while (_chunks.length < needed) {
      _chunks.add(_Chunk(program.fragmentShader()));
    }
    // Compared by the scene's light (`forSprites` makes a new one).
    final base = game.lighting.scene;
    final light = base.forSprites;
    final beams = game.beamLights;
    final breeze = game.breezeLight.forSprites;
    for (var c = 0; c < _chunks.length; c++) {
      final chunk = _chunks[c];
      final lights = [
        for (var i = c * max; i < _slots.length && i < (c + 1) * max; i++)
          _slots[i].light,
      ];
      if (chunk.isLitFor(base, beams, breeze, lights)) continue;
      final size = ui.Size(lights.length * sheet.cell.width, sheet.cell.height);
      light.apply(
        chunk.shader,
        size: size,
        albedo: sheet.index,
        normal: sheet.normal,
        ramps: ramps,
        occlusion: sheet.occlusion,
        depth: sheet.haze,
        beams: beams,
        breeze: breeze,
        batch: SpriteBatchLayout(
          cell: sheet.cell,
          columns: sheet.columns,
          sheet: sheet.size,
          slots: lights,
          footRow: sheet.footRow,
        ),
      );
      final recorder = ui.PictureRecorder();
      ui.Canvas(recorder)
          .drawRect(ui.Offset.zero & size, ui.Paint()..shader = chunk.shader);
      final picture = recorder.endRecording();
      final image = Offscreen.image(
        picture,
        size.width.toInt(),
        size.height.toInt(),
      );
      picture.dispose();
      chunk.lit(image, base, beams, breeze, lights);
      relights++;
    }
  }

  /// Where [slot] is lit: its pass's image and the rect in it, or null
  /// before it's lit (or without the shader).
  (ui.Image, ui.Rect)? litOf(SpriteSlot slot) {
    final i = _slots.indexOf(slot);
    const max = SceneLight.maxSlots;
    final c = i ~/ max;
    if (i < 0 || c >= _chunks.length) return null;
    final chunk = _chunks[c];
    final image = chunk.image;
    final k = i - c * max;
    if (image == null || k >= chunk.lights.length) return null;
    return (
      image,
      ui.Rect.fromLTWH(
        k * sheet.cell.width,
        0,
        sheet.cell.width,
        sheet.cell.height,
      ),
    );
  }

  void render(ui.Canvas canvas, SpriteSlot slot) => renderPart(
    canvas,
    slot,
    ui.Offset.zero & sheet.cell,
    ui.Offset.zero & sheet.cell,
  );

  /// Draws the part [part] of [slot]'s cell (in the cell's own pixels) at
  /// [dst], as lit (or as painted, without the shader).
  void renderPart(
    ui.Canvas canvas,
    SpriteSlot slot,
    ui.Rect part,
    ui.Rect dst,
  ) {
    final lit = litOf(slot);
    final (image, cell) = lit != null
        ? (lit.$1, lit.$2.topLeft)
        : (sheet.colors, sheet.cellOrigin(slot.cell));
    canvas.drawImageRect(image, part.shift(cell), dst, TerrariumGame.crisp);
  }

  /// [slot]'s cell of each map and its lit pixels, as raw RGBA (for tests:
  /// reads the GPU back).
  Future<SlotPixels> pixelsOf(SpriteSlot slot) async {
    final rect = sheet.cellOrigin(slot.cell) & sheet.cell;
    Future<Uint8List> crop(ui.Image image, ui.Rect r) async {
      final all = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!
          .buffer
          .asUint8List();
      final w = r.width.toInt(), h = r.height.toInt();
      final out = Uint8List(w * h * 4);
      for (var y = 0; y < h; y++) {
        final from = ((r.top.toInt() + y) * image.width + r.left.toInt()) * 4;
        out.setRange(y * w * 4, (y + 1) * w * 4, all, from);
      }
      return out;
    }

    final lit = litOf(slot);
    final haze = await crop(sheet.haze, rect);
    return SlotPixels(
      width: sheet.cell.width.toInt(),
      height: sheet.cell.height.toInt(),
      footRow: sheet.footRow,
      colors: await crop(sheet.colors, rect),
      normal: await crop(sheet.normal, rect),
      occlusion: await crop(sheet.occlusion, rect),
      depth: Uint8List.fromList([
        for (var i = 0; i < haze.length; i++)
          i % 4 == 3 ? 255 : (haze[i] * slot.depth).round(),
      ]),
      ramps: (await ramps.toByteData(format: ui.ImageByteFormat.rawRgba))!
          .buffer
          .asUint8List(),
      lit: lit == null ? null : await crop(lit.$1, lit.$2),
    );
  }

  void dispose() {
    for (final c in _chunks) {
      c.dispose();
    }
    _chunks.clear();
  }
}

/// A slot's maps and lit pixels as raw RGBA ([SpriteBatch.pixelsOf]).
class SlotPixels {
  const SlotPixels({
    required this.width,
    required this.height,
    required this.colors,
    required this.normal,
    required this.occlusion,
    required this.depth,
    required this.ramps,
    required this.lit,
    this.footRow,
  });

  /// Its sheet's [SpriteSheet.footRow].
  final double? footRow;

  final int width, height;
  final Uint8List colors, normal, occlusion, depth, ramps;

  /// Null before it's lit.
  final Uint8List? lit;
}

/// One pass of a batch: its shader and what it was last lit with.
class _Chunk {
  _Chunk(this.shader);

  final ui.FragmentShader shader;
  ui.Image? image;
  SceneLight? _light;
  List<BeamLight> _beams = const [];
  BreezeLight _breeze = BreezeLight.still;
  List<SlotLight> lights = const [];

  bool isLitFor(
    SceneLight light,
    List<BeamLight> beams,
    BreezeLight breeze,
    List<SlotLight> slots,
  ) =>
      image != null &&
      identical(light, _light) &&
      _same(beams, _beams) &&
      breeze == _breeze &&
      _same(slots, lights);

  void lit(
    ui.Image image,
    SceneLight light,
    List<BeamLight> beams,
    BreezeLight breeze,
    List<SlotLight> slots,
  ) {
    this.image?.dispose();
    this.image = image;
    _light = light;
    _beams = beams;
    _breeze = breeze;
    lights = slots;
  }

  static bool _same<T>(List<T> a, List<T> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  void dispose() {
    image?.dispose();
    image = null;
    shader.dispose();
  }
}
