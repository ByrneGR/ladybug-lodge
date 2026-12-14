import '../world/critters.dart';
import '../world/nursery.dart';
import '../world/stats.dart';
import '../world/things.dart';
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

/// What a bug's card says about how it's doing at [now]: "Hungry · Needs
/// nectar to grow", "Fed · Hungry again in 2m", "Fed · Needs to be
/// happier", "All grown up". Grown bugs find their own food, so they're
/// never hungry for nectar. [nursling] is null for a bug that isn't being
/// raised.
String bugNote(CritterType type, Nursling? nursling, DateTime now) {
  final n = nursling;
  if (n == null) return 'All grown up';
  final checked = n.checked(now);
  final left = checked.toGrowIn(type);
  if (left == null) return 'All grown up';
  if (left == Duration.zero) {
    final needs = checked.needsIn(type);
    if (needs.isNotEmpty) return 'Fed · Needs to be ${needs.keys.first.more}';
    return 'Growing up';
  }
  final until = n.fedUntil;
  if (n.hungry(now) || until == null) return 'Hungry · Needs nectar to grow';
  return 'Fed · Hungry again in ${WateringTap.waitLabel(until.difference(now))}';
}

/// What a bug's card says beside one of its stats at [now], given the
/// thing in the jar that fills it ([thing], or null if there's none, and
/// [kinds], every thing there is): "Full", "Plays again in 2m", "Ready to
/// play", "Wants a trampoline"; "" if nothing fills it yet.
String statNote(
  Stat stat,
  Nursling nursling,
  ThingKind? thing,
  Iterable<ThingKind> kinds,
  DateTime now,
) {
  if (nursling.stats.full(stat)) return 'Full';
  if (thing != null && thing.fills == stat) {
    final left = nursling.restLeft(now, thing.rest);
    return left > Duration.zero
        ? 'Plays again in ${WateringTap.waitLabel(left)}'
        : 'Ready to play';
  }
  for (final k in kinds) {
    if (k.fills == stat) return 'Wants a ${k.name.toLowerCase()}';
  }
  return '';
}
