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

    test('keeps the core on screen, as big as it can', () {
      for (final MapEntry(key: name, value: (size, dpr)) in devices.entries) {
        final fit = PixelFit.of(size, dpr);
        final v = fit.visible.inflate(1e-6);
        expect(v.left, lessThanOrEqualTo(TerrariumArt.core.left), reason: name);
        expect(
          v.right,
          greaterThanOrEqualTo(TerrariumArt.core.right),
          reason: name,
        );
        expect(v.top, lessThanOrEqualTo(0), reason: name);
        expect(
          v.bottom,
          greaterThanOrEqualTo(TerrariumArt.size.height),
          reason: name,
        );
        final up = fit.scale + TerrariumArt.finest;
        final tooBig =
            TerrariumArt.core.width * up > size.width * dpr + 1e-6 ||
            TerrariumArt.size.height * up > size.height * dpr + 1e-6;
        expect(tooBig, isTrue, reason: '$name could scale up');
      }
    });

    test('centers the jar (within the pixel it snaps to)', () {
      for (final MapEntry(key: name, value: (size, dpr)) in devices.entries) {
        final fit = PixelFit.of(size, dpr);
        final seen = fit.visible;
        expect(
          seen.left,
          closeTo(TerrariumArt.size.width - seen.right, 2 / fit.scale),
          reason: '$name is off center',
        );
      }
    });

    test('makes fine pixels whole physical pixels too', () {
      for (final MapEntry(key: name, value: (size, dpr)) in devices.entries) {
        final fit = PixelFit.of(size, dpr);
        expect(fit.scale % TerrariumArt.finest, 0, reason: name);
      }
    });

    test('a 7x phone shows the art at 6x, so fine pixels are 3', () {
      // A 1080-wide Android: 7 physical pixels an art pixel would make a
      // fine pixel 3.5.
      expect(PixelFit.of(const Size(360, 840), 3).scale, 6);
    });

    test('iPhone 17 shows the art at 8x', () {
      final fit = PixelFit.of(const Size(402, 874), 3);
      expect(fit.scale, 8);
      expect(fit.toArt(fit.artOrigin), Offset.zero);
    });
  });
}
