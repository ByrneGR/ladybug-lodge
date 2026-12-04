import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/art/terrarium_art.dart';
import 'package:little_critters/scene/pixel_fit.dart';

/// Screens to check: logical size and pixel density.
const devices = {
  'iPhone 17': (Size(402, 874), 3.0),
  'iPhone 17 Pro Max': (Size(440, 956), 3.0),
  'iPhone SE': (Size(375, 667), 2.0),
  'Pixel 8': (Size(412, 915), 2.625),
  'tall Android': (Size(360, 840), 3.0),
  'iPad': (Size(820, 1180), 2.0),
};

void main() {
  group('PixelFit', () {
    test('scales by a whole number of physical pixels', () {
      for (final MapEntry(key: name, value: (size, dpr)) in devices.entries) {
        final fit = PixelFit.of(size, dpr);
        expect(fit.zoom * dpr, closeTo(fit.scale, 1e-9), reason: name);
        expect(fit.scale, greaterThanOrEqualTo(1), reason: name);
      }
    });

    test('lands the art on a whole physical pixel', () {
      for (final MapEntry(key: name, value: (size, dpr)) in devices.entries) {
        final o = PixelFit.of(size, dpr).artOrigin * dpr;
        expect(o.dx, closeTo(o.dx.roundToDouble(), 1e-6), reason: name);
        expect(o.dy, closeTo(o.dy.roundToDouble(), 1e-6), reason: name);
      }
    });

    test('shows the whole art, as big as it can', () {
      for (final MapEntry(key: name, value: (size, dpr)) in devices.entries) {
        final fit = PixelFit.of(size, dpr);
        final art = Offset.zero & TerrariumArt.size;
        expect(fit.visible.contains(art.topLeft), isTrue, reason: name);
        expect(
          fit.visible.inflate(1e-6).contains(art.bottomRight),
          isTrue,
          reason: name,
        );
        final bigger = PixelFit(
          scale: fit.scale + 1,
          devicePixelRatio: dpr,
          artOrigin: Offset.zero,
          screen: size,
        );
        final tooBig =
            TerrariumArt.size.width * bigger.zoom > size.width + 1e-6 ||
            TerrariumArt.size.height * bigger.zoom > size.height + 1e-6;
        expect(tooBig, isTrue, reason: '$name could scale up');
      }
    });

    test('the room fills every screen around the jar', () {
      for (final MapEntry(key: name, value: (size, dpr)) in devices.entries) {
        final visible = PixelFit.of(size, dpr).visible;
        expect(
          TerrariumArt.roomRect.inflate(1e-6).contains(visible.topLeft) &&
              TerrariumArt.roomRect.inflate(1e-6).contains(visible.bottomRight),
          isTrue,
          reason: '$name sees $visible, room is ${TerrariumArt.roomRect}',
        );
      }
    });

    test('iPhone 17 shows the art at 6x', () {
      final fit = PixelFit.of(const Size(402, 874), 3);
      expect(fit.scale, 6);
      expect(fit.toArt(fit.artOrigin), Offset.zero);
    });
  });
}
