import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:little_critters/art/terrarium_art.dart';

/// The jar's art, or one of its maps ([name] under `assets/images/`), as
/// raw RGBA at art pixels ([TerrariumArt.size]): at a density over 1
/// ([TerrariumArt.densityOf]) each art pixel is its top-left own pixel. For
/// checks made in art pixels, like the window's, which is drawn at art
/// pixels at any density.
Future<Uint8List> artPixelsOf(String name) async {
  final codec = await ui.instantiateImageCodec(
    File('assets/images/$name').readAsBytesSync(),
  );
  final image = (await codec.getNextFrame()).image;
  final px = (await image.toByteData())!.buffer.asUint8List();
  final d = TerrariumArt.densityOf(image.width);
  final w = image.width;
  image.dispose();
  if (d == 1) return px;
  final aw = TerrariumArt.size.width.toInt();
  final ah = TerrariumArt.size.height.toInt();
  final out = Uint8List(aw * ah * 4);
  for (var y = 0; y < ah; y++) {
    for (var x = 0; x < aw; x++) {
      final i = (y * d * w + x * d) * 4, o = (y * aw + x) * 4;
      out.setRange(o, o + 4, px, i);
    }
  }
  return out;
}
