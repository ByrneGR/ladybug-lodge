import '../world/critters.dart';
import '../world/grazing.dart';
import '../world/nursery.dart';
import '../world/stats.dart';
import '../world/things.dart';
import '../world/tuck_in.dart';
import 'watering.dart';

/// What a bug's card calls its stage: its name, capitalized ("Baby").
String stageLabel(CritterStage stage) => stage.name.isEmpty
    ? ''
    : stage.name[0].toUpperCase() + stage.name.substring(1);

/// Which of its growing-up stages [stage] is (1 for the first after its
/// egg) and how many there are, eggs left out.
(int, int) stageCount(CritterType type, CritterStage stage) {
  final i = type.stages.indexOf(stage);
  return (i - type.firstAfterEgg + 1, type.stages.length - type.firstAfterEgg);
}

/// How old a bug that arrived at [from] is at [now], as its card says it:
/// "Brand new", "12 minutes old", "5 hours old", "3 days old", and from
/// two weeks on, "2 weeks old".
String ageLabel(DateTime from, DateTime now) {
  final age = now.difference(from);
  String old(int n, String unit) => '$n $unit${n == 1 ? '' : 's'} old';
  if (age.inMinutes < 1) return 'Brand new';
  if (age.inHours < 1) return old(age.inMinutes, 'minute');
  if (age.inDays < 1) return old(age.inHours, 'hour');
  if (age.inDays < 14) return old(age.inDays, 'day');
  return old(age.inDays ~/ 7, 'week');
}

/// What a bug's card says about how it's doing at [now]: "Hungry · Needs
/// nectar to grow", "Fed · Hungry again in 2m", "Fed · Needs to be
/// happier", "All grown up". Grown bugs find their own food, never nectar:
/// one that grazes ([Grazing.grazes]) is "Full · Hungry again in 40m", or
/// hungry, "Hungry · Off for a nibble" ([foodReady]: a plant it eats has a
/// bite to give) or "Hungry · Wants a grown fittonia" ([food], the plant
/// it eats). [nursling] is null for a bug that isn't being raised.
String bugNote(
  CritterType type,
  Nursling? nursling,
  DateTime now, {
  String? food,
  bool foodReady = true,
}) {
  final n = nursling;
  if (n == null) return 'All grown up';
  final checked = n.checked(now);
  final left = checked.toGrowIn(type);
  if (left == null) {
    final stage = type.stages[checked.stageIn(type)];
    if (!Grazing.grazes(type, stage)) return 'All grown up';
    final until = n.fedUntil;
    if (until == null || n.hungry(now)) {
      return foodReady || food == null
          ? 'Hungry · Off for a nibble'
          : 'Hungry · Wants a grown ${food.toLowerCase()}';
    }
    return 'Full · Hungry again in '
        '${WateringTap.waitLabel(until.difference(now))}';
  }
  if (left == Duration.zero) {
    final needs = checked.needsIn(type);
    if (needs.isNotEmpty) return 'Fed · Needs to be ${needs.keys.first.more}';
    return 'Ready to grow!';
  }
  final until = n.fedUntil;
  if (n.hungry(now) || until == null) {
    // A stage that grazes finds its own food, as grown bugs do.
    if (Grazing.grazes(type, type.stages[checked.stageIn(type)])) {
      return foodReady || food == null
          ? 'Hungry · Off for a nibble'
          : 'Hungry · Wants a grown ${food.toLowerCase()}';
    }
    return 'Hungry · Needs nectar to grow';
  }
  return 'Fed · Hungry again in ${WateringTap.waitLabel(until.difference(now))}';
}

/// What a bug's card says beside one of its stats at [now], given the
/// thing in the jar that fills it ([thing], or null if there's none, and
/// [kinds], every thing there is, and the one the carpenter ants are
/// building, [building]): "Full", "Plays again in 2m", "Ready to play",
/// "Trampoline's being built", "Wants a trampoline"; with a built [bed],
/// where its nap is ([napping]): "Sleepy · Tuck it in", "Fast asleep",
/// "Naps again in 2m"; "" if nothing fills it yet.
String statNote(
  Stat stat,
  Nursling nursling,
  ThingKind? thing,
  Iterable<ThingKind> kinds,
  DateTime now, {
  ThingKind? building,
  Iterable<ThingKind> have = const [],
  ThingKind? bed,
  TuckPhase? napping,
}) {
  if (bed != null && bed.fills == stat) {
    switch (napping) {
      case TuckPhase.sleepy:
        return 'Sleepy · Tuck it in';
      case TuckPhase.climbing:
        return 'Climbing into bed';
      case TuckPhase.inBed:
        return 'In bed · Pull the covers up';
      case TuckPhase.tucked || TuckPhase.asleep:
        return 'Fast asleep';
      case TuckPhase.dozing:
        return 'Dozing by the bed';
      case TuckPhase.waking || TuckPhase.done || null:
        break;
    }
  }
  if (nursling.stats.full(stat)) return 'Full';
  if (building != null && building.fills == stat) {
    return "${building.name}'s being built";
  }
  if (thing != null && thing.fills == stat) {
    final left = nursling.restLeft(now, thing.rest);
    return left > Duration.zero
        ? 'Plays again in ${WateringTap.waitLabel(left)}'
        : 'Ready to play';
  }
  if (bed != null && bed.fills == stat) {
    final left = nursling.napRestLeft(now, bed.rest);
    return left > Duration.zero
        ? 'Naps again in ${WateringTap.waitLabel(left)}'
        : 'Ready for a nap';
  }
  for (final k in have) {
    if (k.fills != stat) continue;
    if (k.isBoombox) {
      final left = nursling.restLeft(now, k.rest);
      return left > Duration.zero
          ? 'Dances again in ${WateringTap.waitLabel(left)}'
          : 'Ready to dance · Tap the boombox';
    }
    return 'Has a ${k.name.toLowerCase()}';
  }
  for (final k in kinds) {
    if (k.fills == stat) return 'Wants a ${k.name.toLowerCase()}';
  }
  return '';
}
