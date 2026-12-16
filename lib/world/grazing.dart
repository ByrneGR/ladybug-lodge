import 'dart:ui';

import 'critters.dart';
import 'nursery.dart';
import 'plants.dart';

/// Grown bugs eat grown plants by themselves (`docs/nectar-plan.md`): a
/// bite of a plant of a kind it [eats] fills its belly for
/// [Nursling.biteFill]; hungry again, it goes for another. In the jar
/// that's `Wander.graze`; this is what it did while the jar was closed
/// ([catchUp]).
abstract final class Grazing {
  /// Whether [stage] of [type] grazes: out of its egg, past sipping nectar
  /// (grown bugs find their own food) and with plants it [eats].
  static bool grazes(CritterType type, CritterStage stage) =>
      !stage.isEgg && !stage.sipsNectar && type.eats.isNotEmpty;

  /// Whether [n], of [type], goes on grazing at [now]: its stage [grazes],
  /// and it's grown or still has meals to eat in its stage (one that's
  /// had them all and waits on its stats, `Nursling.needsIn`, wants no
  /// more, so it doesn't strip the plants).
  static bool eatsNow(CritterType type, Nursling n, DateTime now) {
    if (n.isEggIn(type)) return false;
    final at = n.stageIn(type);
    if (!grazes(type, type.stages[at])) return false;
    if (at >= type.stages.length - 1) return true;
    return n.checked(now).toGrowIn(type) != Duration.zero;
  }

  /// Whether [type] eats [plant]'s kind.
  static bool eats(CritterType type, String plant) => type.eats.contains(plant);

  /// The side of a plant at [foot] a critter at [from] eats it from: the
  /// one with a bite left at [at], the nearer one if both have; null if
  /// neither has.
  static PlantSide? sideOf(
    Plant plant,
    PlantType type,
    Offset foot,
    Offset from,
    DateTime at,
  ) {
    final near = from.dx < foot.dx ? PlantSide.left : PlantSide.right;
    final far = near == PlantSide.left ? PlantSide.right : PlantSide.left;
    for (final side in [near, far]) {
      if (plant.bitesLeft(type, at, side) > 0) return side;
    }
    return null;
  }

  /// While the jar was closed, up to [now], each grazing bug of
  /// [nurslings] (standing at [critterAt]) that went hungry ate a bite of
  /// the nearest plant of [plants] it eats that had one left then, and was
  /// full for [Nursling.biteFill]; hungry again, it ate again, and so on.
  /// Bites are taken in time order across the bugs, so two never take the
  /// same one, and none is taken before the plant's last bite. A bug
  /// that found nothing when it went hungry waits for the jar to open
  /// (it goes then, `Wander.graze`). Worked out from times, so it's the
  /// same however often it's done. Returns the plants and nurslings after,
  /// and how many bites were taken.
  static ({List<Plant> plants, List<Nursling?> nurslings, int bites}) catchUp({
    required List<Plant> plants,
    required List<Nursling?> nurslings,
    required List<Offset> critterAt,
    required PlantType Function(String kind) plantType,
    required CritterType Function(String kind) critterType,
    required Offset Function(Plant plant) footOf,
    required DateTime now,
  }) {
    final ps = [...plants];
    final ns = [...nurslings];
    final waiting = <int>{};
    var bites = 0;
    while (true) {
      // The bug that went hungry first and hasn't eaten.
      int? who;
      DateTime? when;
      for (var i = 0; i < ns.length; i++) {
        final n = ns[i];
        if (n == null || waiting.contains(i)) continue;
        final type = critterType(n.kind);
        final hungryAt = n.fedUntil;
        if (hungryAt == null || !eatsNow(type, n, hungryAt)) continue;
        if (!hungryAt.isBefore(now)) continue;
        if (when == null || hungryAt.isBefore(when)) {
          who = i;
          when = hungryAt;
        }
      }
      if (who == null || when == null) break;
      final type = critterType(ns[who]!.kind);
      final from = critterAt[who];
      // The nearest plant it eats with a bite left when it went hungry
      // (or after that plant's last bite).
      (int, PlantSide, DateTime)? best;
      var bestGap = double.infinity;
      for (final (j, p) in ps.indexed) {
        if (p.isSeed || !eats(type, p.type)) continue;
        final pt = plantType(p.type);
        final last = p.bitesAt;
        final at = last != null && last.isAfter(when) ? last : when;
        if (!at.isBefore(now)) continue;
        final foot = footOf(p);
        final side = sideOf(p, pt, foot, from, at);
        if (side == null) continue;
        final gap = (foot - from).distance;
        if (gap < bestGap) {
          bestGap = gap;
          best = (j, side, at);
        }
      }
      if (best == null) {
        waiting.add(who);
        continue;
      }
      final (j, side, at) = best;
      ps[j] = ps[j].eaten(plantType(ps[j].type), at, side);
      ns[who] = ns[who]!.ate(
        at,
        lasts: type.stages[ns[who]!.stageIn(type)].mealTime,
      );
      bites++;
    }
    return (plants: ps, nurslings: ns, bites: bites);
  }
}
