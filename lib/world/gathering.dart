import 'dart:ui';

import 'debris.dart';
import 'litter.dart';

/// The pile as the rake gathers it, piece by piece: once two pieces lie
/// together (within [joinReach] of their middle) they're a pile, and each
/// piece brought within [joinReach] of its middle joins it ([update] says
/// which). A piece leaves only once it's [leaveReach] off, so one lying at
/// the edge doesn't flicker in and out. With fewer than two left it's no
/// pile. The whole litter in one pile is `Litter.pile`, ready to sweep.
class Gathering {
  /// How close to the pile's middle a piece joins it: as close as a whole
  /// pile's pieces lie ([Litter.pileReach]).
  static const joinReach = Litter.pileReach;

  /// How far from its middle a piece in the pile has to go to leave it.
  static const leaveReach = Litter.pileReach + 5;

  /// The pieces in the pile, in the order they joined.
  List<int> get members => List.unmodifiable(_members);
  final _members = <int>[];

  /// Whether two pieces or more lie together.
  bool get forming => _members.length >= 2;

  /// The pile's middle, or null if it isn't [forming].
  Offset? middleOf(Iterable<Debris> pieces) {
    if (!forming) return null;
    final inPile = [
      for (final d in pieces)
        if (_members.contains(d.id)) d,
    ];
    return inPile.isEmpty ? null : Litter.pileMiddle(inPile);
  }

  /// Looks again at [pieces] as they lie now. Returns the ids that joined
  /// the pile just now, in order (both of the first two, as it forms).
  List<int> update(Iterable<Debris> pieces) {
    final all = {for (final d in pieces) d.id: d};
    _members.removeWhere((id) => !all.containsKey(id));
    if (forming) {
      final mid = Litter.pileMiddle([for (final id in _members) all[id]!]);
      _members.removeWhere((id) => (all[id]!.at - mid).distance > leaveReach);
    }
    if (!forming) {
      _members.clear();
      final seed = _seed(all.values.toList());
      _members.addAll(seed);
      return seed;
    }
    final joined = <int>[];
    for (final d in all.values) {
      if (_members.contains(d.id)) continue;
      final mid = Litter.pileMiddle([for (final id in _members) all[id]!]);
      if ((d.at - mid).distance > joinReach) continue;
      _members.add(d.id);
      joined.add(d.id);
    }
    return joined;
  }

  /// The most pieces (two at least) that lie within [joinReach] of their
  /// middle, nearest first; none if no two do.
  static List<int> _seed(List<Debris> pieces) {
    var best = const <int>[];
    for (final a in pieces) {
      final near = [...pieces]
        ..sort(
          (p, q) => (p.at - a.at).distance.compareTo((q.at - a.at).distance),
        );
      final group = <Debris>[];
      for (final d in near) {
        final mid = Litter.pileMiddle([...group, d]);
        if ([...group, d].every((p) => (p.at - mid).distance <= joinReach)) {
          group.add(d);
        }
      }
      if (group.length >= 2 && group.length > best.length) {
        best = [for (final d in group) d.id];
      }
    }
    return best;
  }
}
