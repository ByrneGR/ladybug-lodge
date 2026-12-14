import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/scene/debris_heap.dart';

void main() {
  test('pieces apart lie flat on the moss', () {
    final heap = DebrisHeap.of([
      (0, const Offset(100, 300)),
      (1, const Offset(130, 300)),
      (2, const Offset(100, 320)),
    ]);
    expect(heap.lifts.values, everyElement(0));
    expect(heap.rows, {0: 300, 1: 300, 2: 320});
  });

  test('pieces gathered together heap up, the last on top', () {
    final heap = DebrisHeap.of([
      (0, const Offset(100, 300)),
      (1, const Offset(101, 300)),
      (2, const Offset(99, 301)),
    ]);
    expect(heap.lifts[0], 0);
    expect(heap.lifts[1], greaterThan(0));
    expect(heap.lifts[2], greaterThan(heap.lifts[1]!));
    // Each sorts in front of what it lies on, though it lies behind it.
    final h = DebrisHeap.of([
      (0, const Offset(100, 300)),
      (1, const Offset(100, 299)),
    ]);
    expect(h.rows[1]!, greaterThan(h.rows[0]!));
  });

  test('a piece half on another rises less, and a heap never towers', () {
    final square = DebrisHeap.of([(0, Offset.zero), (1, Offset.zero)]);
    final half = DebrisHeap.of([(0, Offset.zero), (1, const Offset(5, 0))]);
    expect(square.lifts[1], DebrisHeap.step);
    expect(half.lifts[1]!, lessThan(square.lifts[1]!));
    final tower = DebrisHeap.of([for (var i = 0; i < 9; i++) (i, Offset.zero)]);
    expect(tower.lifts.values.reduce((a, b) => a > b ? a : b), DebrisHeap.most);
  });
}
