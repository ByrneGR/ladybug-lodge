import 'critters.dart';

/// A grown bug eating a plant, standing at its eating spot facing it
/// (`Wander.graze`): a meal of [mouthfuls], each leaning in on tiptoe
/// ([CritterPose.reach]), chomping on the leaf's edge ([CritterPose.chomp];
/// the first is where the bite is taken: [biteAt]), tugging it off
/// ([CritterPose.tug]) and chewing it ([CritterPose.munch],
/// [CritterPose.munchDown]), so it settles in to eat rather than taking a
/// bite and moving on; then it licks its lips ([CritterPose.yum]) and beams
/// ([CritterPose.happy]). The plant loses one bite however many mouthfuls
/// it takes. The same with Reduce Motion: it's only faces and leans,
/// nothing flies about.
class Graze {
  /// How many mouthfuls make a meal.
  static const mouthfuls = 5;

  /// Its steps: each pose until its time, in seconds from the start.
  static final steps = _meal();

  static List<(CritterPose, double)> _meal() {
    final steps = <(CritterPose, double)>[];
    var t = 0.0;
    void hold(CritterPose pose, double seconds) =>
        steps.add((pose, t += seconds));
    for (var m = 0; m < mouthfuls; m++) {
      hold(CritterPose.reach, m == 0 ? 0.35 : 0.3);
      hold(CritterPose.chomp, 0.2);
      hold(CritterPose.tug, 0.35);
      // Chews a little longer on some mouthfuls than others.
      final chews = m.isEven ? 4 : 3;
      for (var c = 0; c < chews; c++) {
        hold(CritterPose.munch, 0.14);
        hold(CritterPose.munchDown, 0.14);
      }
      if (m < mouthfuls - 1) hold(CritterPose.munch, 0.25);
    }
    hold(CritterPose.yum, 0.6);
    hold(CritterPose.happy, 0.8);
    return steps;
  }

  /// When the bite is taken: as it first chomps.
  static const biteAt = 0.35;

  /// How long it all takes.
  static double get length => steps.last.$2;

  double _t = 0;
  bool _bitten = false;
  bool _told = false;

  /// Moves on by [dt] seconds.
  void update(double dt) {
    _t += dt;
    if (_t >= biteAt) _bitten = true;
  }

  /// Whether it's over.
  bool get done => _t >= length;

  /// Whether it has chomped and the bite is still to be taken: true once
  /// ([takeBite] after the chomp), so the plant loses one bite.
  bool takeBite() {
    if (!_bitten || _told) return false;
    _told = true;
    return true;
  }

  /// The frame it shows now.
  CritterPose get pose {
    for (final (pose, until) in steps) {
      if (_t < until) return pose;
    }
    return steps.last.$1;
  }
}
