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
        expect(v.top, lessThanOrEqualTo(TerrariumArt.core.top), reason: name);
        expect(
          v.bottom,
          greaterThanOrEqualTo(TerrariumArt.core.bottom),
          reason: name,
        );
        expect(
          v.top + v.bottom,
          closeTo(TerrariumArt.core.top + TerrariumArt.core.bottom, 2),
          reason: '$name: the core is off center',
        );
        final up = fit.scale + 1;
        final tooBig =
            TerrariumArt.core.width * up > size.width * dpr + 1e-6 ||
            TerrariumArt.core.height * up > size.height * dpr + 1e-6;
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

    test('a 1080-wide Android shows the art at 3x', () {
      // As it did when an art pixel was two of today's: 6x, kept even so a
      // fine pixel was whole.
      expect(PixelFit.of(const Size(360, 840), 3).scale, 3);
    });

    test('iPhone 17 shows the art at 3x, the whole planter on screen', () {
      final fit = PixelFit.of(const Size(402, 874), 3);
      expect(fit.scale, 3);
      expect(fit.toArt(fit.artOrigin), Offset.zero);
      final v = fit.visible;
      expect(v.top, lessThanOrEqualTo(0));
      expect(v.bottom, greaterThanOrEqualTo(TerrariumArt.size.height));
    });

    test("the moss fills nearly half an iPhone 17's height", () {
      // The planter is the game: the window above it and the room round
      // it are its frame.
      final fit = PixelFit.of(const Size(402, 874), 3);
      final moss = TerrariumArt.groundBand.height;
      expect(moss / fit.visible.height, greaterThan(0.45));
    });

    test('an iPhone SE still shows the art at 2x', () {
      expect(PixelFit.of(const Size(375, 667), 2).scale, 2);
    });

    test('zooms onto a point in whole scales, crisp and in bounds', () {
      const focus = Offset(160, 400);
      for (final MapEntry(key: name, value: (size, dpr)) in devices.entries) {
        final base = PixelFit.of(size, dpr);
        expect(
          identical(
            base.zoomedOn(focus, scale: base.scale * 2, share: 0),
            base,
          ),
          isTrue,
        );
        var last = base.scale;
        for (var k = 0.05; k <= 1.0001; k += 0.05) {
          final z = base.zoomedOn(focus, scale: base.scale * 2, share: k);
          expect(z.scale, greaterThanOrEqualTo(last), reason: '$name $k');
          last = z.scale;
          final o = z.artOrigin * dpr;
          expect(o.dx, closeTo(o.dx.roundToDouble(), 1e-6), reason: name);
          expect(o.dy, closeTo(o.dy.roundToDouble(), 1e-6), reason: name);
          final v = z.visible, b = base.visible.inflate(1e-6);
          expect(
            b.contains(v.topLeft) &&
                b.contains(v.bottomRight - const Offset(1e-3, 1e-3)),
            isTrue,
            reason: '$name $k',
          );
        }
        final full = base.zoomedOn(focus, scale: base.scale * 2, share: 1);
        expect(full.scale, base.scale * 2, reason: name);
        // The point it zooms on is near the middle, unless an edge holds it.
        expect(full.visible.contains(focus), isTrue, reason: name);
        expect(full.toArt(full.toScreen(focus)).dx, closeTo(focus.dx, 1e-6));
      }
    });
  });
}
