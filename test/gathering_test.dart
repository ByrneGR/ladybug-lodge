import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/world/debris.dart';
import 'package:little_critters/world/gathering.dart';

Debris piece(int id, double x, [double y = 300]) =>
    Debris(id: id, kind: 'leaf', at: Offset(x, y));

void main() {
  test('scattered pieces are no pile', () {
    final g = Gathering();
    expect(g.update([piece(0, 100), piece(1, 140), piece(2, 180)]), isEmpty);
    expect(g.forming, isFalse);
  });

  test('two together start a pile; the rest join one at a time', () {
    final g = Gathering();
    expect(g.update([piece(0, 100), piece(1, 104), piece(2, 180)]), [0, 1]);
    expect(g.forming, isTrue);
    expect(g.update([piece(0, 100), piece(1, 104), piece(2, 150)]), isEmpty);
    expect(g.update([piece(0, 100), piece(1, 104), piece(2, 106)]), [2]);
    expect(g.members, [0, 1, 2]);
    expect(g.update([piece(0, 100), piece(1, 104), piece(2, 106)]), isEmpty);
  });

  test(
    'a piece at the edge doesn\'t flicker out; pulled well off, it goes',
    () {
      final g = Gathering()
        ..update([piece(0, 100), piece(1, 104), piece(2, 108)]);
      g.update([piece(0, 100), piece(1, 104), piece(2, 118)]);
      expect(g.members, contains(2));
      g.update([piece(0, 100), piece(1, 104), piece(2, 140)]);
      expect(g.members, [0, 1]);
      g.update([piece(0, 100), piece(1, 140), piece(2, 180)]);
      expect(g.forming, isFalse);
    },
  );
}
