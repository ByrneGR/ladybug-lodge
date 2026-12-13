import '../world/critters.dart';
import '../world/nursery.dart';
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
/// nectar to grow", "Fed · Grows up in 40m", "Full", "All grown up" (and
/// "· Hungry" if so). [nursling] is null for a bug that isn't being raised.
String bugNote(CritterType type, Nursling? nursling, DateTime now) {
  final n = nursling;
  if (n == null) return 'All grown up';
  final hungry = n.hungry(now);
  final left = n.checked(now).toGrowIn(type);
  if (left == null) return hungry ? 'All grown up · Hungry' : 'All grown up';
  if (hungry) return 'Hungry · Needs nectar to grow';
  return 'Fed · Grows up in ${WateringTap.waitLabel(left)}';
}
