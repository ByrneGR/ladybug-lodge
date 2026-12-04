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
        final up = fit.scale + 1;
        final tooBig =
            TerrariumArt.core.width * up > size.width * dpr + 1e-6 ||
            TerrariumArt.size.height * up > size.height * dpr + 1e-6;
        expect(tooBig, isTrue, reason: '$name could scale up');
      }
    });

    test('slides to the jar edges and no further', () {
      for (final MapEntry(key: name, value: (size, dpr)) in devices.entries) {
        final (min, max) = PixelFit.of(size, dpr).panLimits;
        final left = PixelFit.of(size, dpr, pan: -1000);
        final right = PixelFit.of(size, dpr, pan: 1000);
        expect(left.pan, closeTo(min, 1 / left.scale), reason: name);
        expect(right.pan, closeTo(max, 1 / right.scale), reason: name);
        expect(
          left.visible.left,
          lessThanOrEqualTo(0.5),
          reason: '$name hides the left edge',
        );
        expect(
          right.visible.right,
          greaterThanOrEqualTo(TerrariumArt.size.width - 0.5),
          reason: '$name hides the right edge',
        );
        if (max > 0) {
          expect(
            left.visible.left,
            greaterThanOrEqualTo(-TerrariumArt.panMargin - 1),
            reason: '$name slides too far',
          );
        }
      }
    });

    test('slides by whole physical pixels', () {
      final fit = PixelFit.of(const Size(402, 874), 3, pan: 3.37);
      final x = fit.artOrigin.dx * 3;
      expect(x, closeTo(x.roundToDouble(), 1e-6));
      expect(fit.pan * fit.scale, closeTo((fit.pan * fit.scale).round(), 1e-9));
    });

    test('iPhone 17 shows the art at 8x', () {
      final fit = PixelFit.of(const Size(402, 874), 3);
      expect(fit.scale, 8);
      expect(fit.toArt(fit.artOrigin), Offset.zero);
    });
  });
}
