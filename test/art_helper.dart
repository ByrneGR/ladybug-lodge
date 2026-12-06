import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:little_critters/art/terrarium_art.dart';

/// The jar's art, or one of its maps ([name] under `assets/images/`), as
/// raw RGBA at its own pixels, which are the game's ([TerrariumArt.size]);
/// it throws if the image isn't that size.
Future<Uint8List> artPixelsOf(String name) async {
  final codec = await ui.instantiateImageCodec(
    File('assets/images/$name').readAsBytesSync(),
  );
  final image = (await codec.getNextFrame()).image;
  final size = ui.Size(image.width.toDouble(), image.height.toDouble());
  final px = (await image.toByteData())!.buffer.asUint8List();
  image.dispose();
  if (size != TerrariumArt.size) {
    throw StateError('$name is $size, not ${TerrariumArt.size}');
  }
  return px;
}
