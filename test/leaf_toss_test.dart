import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/scene/layers/rope_basket.dart';
import 'package:little_critters/world/leaf_toss.dart';

void main() {
  test('the basket gets smaller each level, down to the smallest', () {
    final last = LeafToss.levels.length;
    for (var level = 1; level < last; level++) {
      expect(LeafToss.shrinksAfter(level), isTrue, reason: 'level $level');
      expect(LeafToss.reachAt(level + 1), lessThan(LeafToss.reachAt(level)));
    }
    expect(LeafToss.shrinksAfter(last), isFalse);
    expect(LeafToss.widthAt(last + 20), LeafToss.levels.last.width);
  });

  test('the basket is drawn as wide as its level says', () {
    for (final (:width, reach: _) in LeafToss.levels) {
      final across = {for (final (x, _, _) in RopeBasket.cellsAt(width)) x};
      expect(across, hasLength(width));
      // Its rope is tied on a cell of its handle's knot.
      final (kx, ky) = RopeBasket.ropeFrom(width);
      expect(
        RopeBasket.cellsAt(width).any((c) => c.$1 == kx && c.$2 == ky),
        isTrue,
      );
    }
  });
}
