import 'package:flutter_test/flutter_test.dart';
import 'package:little_critters/world/garden_clock.dart';

void main() {
  final started = DateTime(2026, 6, 1, 15);

  test('a jar\'s day counts from the one it started, by local midnights', () {
    expect(GardenClock.dayAt(started, started), 1);
    expect(GardenClock.dayAt(started, DateTime(2026, 6, 1, 23, 59)), 1);
    expect(GardenClock.dayAt(started, DateTime(2026, 6, 2, 0, 1)), 2);
    expect(GardenClock.dayAt(started, DateTime(2026, 6, 10, 15)), 10);
    expect(GardenClock.dayAt(started, DateTime(2026, 5, 30)), 1);
  });

  test('jumping to a day moves on whole days, and only forward', () {
    final at = DateTime(2026, 6, 2, 9);
    expect(GardenClock.skipToDay(3, started, at), const Duration(days: 1));
    expect(GardenClock.skipToDay(10, started, at), const Duration(days: 8));
    expect(GardenClock.skipToDay(2, started, at), isNull, reason: 'today');
    expect(GardenClock.skipToDay(1, started, at), isNull, reason: 'back');
    expect(GardenClock.skipToDay(GardenClock.lastDay + 1, started, at), isNull);
  });

  test('the start and the days jumped are saved beside the rest', () {
    var json = GardenClock.toJson(const Duration(minutes: 5));
    expect(GardenClock.startedAt(json), isNull);
    expect(GardenClock.devSkip(json), Duration.zero);
    json = GardenClock.withStartedAt(json, started);
    json = GardenClock.withDevSkip(json, const Duration(days: 2));
    expect(GardenClock.startedAt(json), started.toUtc());
    expect(GardenClock.devSkip(json), const Duration(days: 2));
    expect(GardenClock.read(json), const Duration(minutes: 5));
    expect(GardenClock.devSkip({'devSkip': -4}), Duration.zero);
    expect(GardenClock.startedAt({'startedAt': 7}), isNull);
  });
}
