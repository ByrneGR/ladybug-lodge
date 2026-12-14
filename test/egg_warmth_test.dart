import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/world/egg_warmth.dart';

/// Warming an egg with a finger.
void main() {
  const dt = 1 / 60;

  /// Steps [w] on for [seconds], counting heartbeats and warmings.
  (int beats, int warmings) run(EggWarmth w, double seconds) {
    var beats = 0, warmings = 0;
    for (var t = 0.0; t < seconds; t += dt) {
      w.update(dt);
      if (w.takeBeat()) beats++;
      if (w.takeWarmed()) warmings++;
    }
    return (beats, warmings);
  }

  test('held, its ring fills, and once full it\'s a warming', () {
    final w = EggWarmth()..press();
    run(w, EggWarmth.holdFor / 2);
    expect(w.fill, closeTo(0.5, 0.05));
    final (_, warmings) = run(w, EggWarmth.holdFor / 2 + 0.1);
    expect(warmings, 1);
    expect(w.done, 1);
    expect(w.cozy, isTrue);
  });

  test('its heartbeat comes at once, and quickens as it fills', () {
    final w = EggWarmth()..press();
    w.update(dt);
    expect(w.takeBeat(), isTrue, reason: 'the touch is felt');
    final slow = w.beat;
    run(w, EggWarmth.holdFor * 0.9);
    expect(w.beat, lessThan(slow));
  });

  test('let go early, nothing is lost: the ring eases back', () {
    final w = EggWarmth()..press();
    run(w, EggWarmth.holdFor / 2);
    w.lift();
    final (beats, _) = run(w, 0.5);
    expect(beats, 0, reason: 'no heartbeat once let go');
    expect(w.fill, inExclusiveRange(0, 0.5));
    run(w, 10);
    expect(w.fill, 0);
    expect(w.done, 0);
  });

  test('held on after a warming, it waits for the finger to lift', () {
    final w = EggWarmth()..press();
    final (_, first) = run(w, EggWarmth.holdFor + 5);
    expect(first, 1, reason: 'one warming a press');
    w
      ..lift()
      ..press();
    final (_, second) = run(w, EggWarmth.holdFor + 0.2);
    expect(second, 1);
    expect(w.done, 2);
  });

  test('it takes ${EggWarmth.warmingsToHatch} warmings to hatch', () {
    final w = EggWarmth();
    for (var i = 0; i < EggWarmth.warmingsToHatch; i++) {
      expect(w.complete, isFalse);
      w.press();
      run(w, EggWarmth.holdFor + EggWarmth.cozyFor + 0.2);
      w.lift();
    }
    expect(w.complete, isTrue);
    w.press();
    expect(w.filling, isFalse, reason: 'warm enough');
  });
}
