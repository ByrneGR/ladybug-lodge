import 'critters.dart';

/// A grown bug taking a bite of a plant, standing at its eating spot
/// facing it (`Wander.graze`): it leans in on tiptoe ([CritterPose.reach]),
/// chomps on the leaf's edge ([CritterPose.chomp], where the bite is taken:
/// [biteAt]), tugs it off ([CritterPose.tug]), chews ([CritterPose.munch],
/// [CritterPose.munchDown]), licks its lips ([CritterPose.yum]) and beams
/// ([CritterPose.happy]). The same with Reduce Motion: it's only faces and
/// leans, nothing flies about.
class Graze {
  /// Its steps: each pose until its time, in seconds from the start.
  static const steps = <(CritterPose, double)>[
    (CritterPose.reach, 0.35),
    (CritterPose.chomp, 0.55),
    (CritterPose.tug, 0.9),
    (CritterPose.munch, 1.03),
    (CritterPose.munchDown, 1.16),
    (CritterPose.munch, 1.29),
    (CritterPose.munchDown, 1.42),
    (CritterPose.munch, 1.55),
    (CritterPose.munchDown, 1.68),
    (CritterPose.yum, 2.2),
    (CritterPose.happy, 3.0),
  ];

  /// When the bite is taken: as it chomps.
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
