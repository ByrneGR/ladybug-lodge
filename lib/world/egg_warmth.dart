/// Warming an egg with a finger: the player holds it ([press]) and a ring
/// of warmth fills over [holdFor] seconds ([fill]), with a heartbeat that
/// quickens as it fills ([beat]). Let go early ([lift]) and the ring eases
/// back down at [coolRate] a second; nothing is lost, so it's just held
/// again. Once full it's a warming ([done] goes up): it rests cozy for
/// [cozyFor] and won't fill again until the finger is lifted and pressed
/// anew. Then it's toasty for [restFor] of garden time ([restLeft], which
/// the jar sets from `Nursling.warmedAt`): held then it doesn't fill. Once
/// rested it [wantsWarming] again (it shows a bubble and shivers).
/// While it's [incubating] (a first egg, while its home is being got
/// ready: the jar sets it) it neither wants warming nor fills.
/// [warmingsToHatch] warmings hatch it (the jar does that, as the last one
/// lands).
///
/// Times are in seconds. The jar reads what happened each frame with
/// [takeBeat] and [takeWarmed].
class EggWarmth {
  EggWarmth({this.done = 0});

  /// Warmings it takes to hatch.
  static const warmingsToHatch = 3;

  /// How long a new egg incubates at most before it wants warming, in
  /// garden time, if its home isn't ready by then (`TerrariumGame`'s
  /// `incubating`): no one waits on a trampoline for ever.
  static const incubateFor = Duration(minutes: 10);

  /// How long a hold takes to fill the ring.
  static const holdFor = 6.0;

  /// How long it stays toasty after a warming before it wants another, in
  /// seconds of garden time.
  static const restFor = 20.0;

  /// How fast the ring eases back once let go, a share of it a second.
  static const coolRate = 0.35;

  /// How long it rests cozy (glowing full) after a warming.
  static const cozyFor = 1.5;

  /// How fast its glow fades after that, a share a second.
  static const fadeRate = 0.5;

  /// The heartbeat's gap, slow at an empty ring and quicker at a full one.
  static const slowBeat = 0.9, quickBeat = 0.35;

  /// The warmings it's had.
  int done;

  /// How full the ring is now, 0 to 1.
  double fill = 0;

  /// Seconds of rest it has left before it wants warming again (the jar
  /// sets it each frame from garden time).
  double restLeft = 0;

  /// Whether a finger is on it.
  bool holding = false;

  /// Whether it's still incubating: snug in its shell, not wanting
  /// warming yet, and a hold doesn't fill it (the jar sets it each frame).
  bool incubating = false;

  /// Lifted since its last warming, so a new press can fill it.
  bool _lifted = true;

  double _cozy = 0;
  double _afterglow = 0;
  double _untilBeat = 0;
  bool _beat = false, _warmed = false;

  /// Seconds since its last heartbeat, and since its last warming landed
  /// (null if none yet), for the ring's swell and burst.
  double sinceBeat = double.infinity;
  double? sinceWarmed;

  /// Whether it's had all its warmings.
  bool get complete => done >= warmingsToHatch;

  /// Whether it's resting cozy after a warming.
  bool get cozy => _cozy > 0;

  /// Whether it's toasty from its last warming, not wanting another yet.
  bool get resting => restLeft > 0 && !complete;

  /// Whether the ring is filling now.
  bool get filling =>
      holding && _lifted && !complete && !cozy && !resting && !incubating;

  /// Whether it wants warming now: incubated, rested, not held, not done.
  bool get wantsWarming =>
      !complete && !resting && !cozy && !holding && !incubating;

  /// How warm it looks, 0 to 1: the ring, full while it rests cozy, then
  /// fading.
  double get glow => cozy ? 1 : (fill > _afterglow ? fill : _afterglow);

  /// The gap to the next heartbeat at the ring's [fill].
  double get beat => slowBeat + (quickBeat - slowBeat) * fill;

  /// A finger's on it.
  void press() {
    if (holding) return;
    holding = true;
    // The first beat comes at once, so the touch is felt.
    _untilBeat = 0;
  }

  /// The finger's lifted (or slid off).
  void lift() {
    holding = false;
    _lifted = true;
  }

  /// Whether a heartbeat fell since the last call.
  bool takeBeat() {
    final b = _beat;
    _beat = false;
    return b;
  }

  /// Whether a warming landed since the last call.
  bool takeWarmed() {
    final w = _warmed;
    _warmed = false;
    return w;
  }

  void update(double dt) {
    sinceBeat += dt;
    if (sinceWarmed case final s?) sinceWarmed = s + dt;
    if (_cozy > 0) {
      _cozy -= dt;
      if (_cozy <= 0) {
        _cozy = 0;
        fill = 0;
        _afterglow = 1;
      }
      return;
    }
    _afterglow = (_afterglow - fadeRate * dt).clamp(0.0, 1.0);
    if (!filling) {
      fill = (fill - coolRate * dt).clamp(0.0, 1.0);
      return;
    }
    fill = (fill + dt / holdFor).clamp(0.0, 1.0);
    _untilBeat -= dt;
    if (_untilBeat <= 0) {
      _beat = true;
      sinceBeat = 0;
      _untilBeat = beat;
    }
    if (fill >= 1) {
      done++;
      _warmed = true;
      sinceWarmed = 0;
      _cozy = cozyFor;
      _lifted = false;
    }
  }
}
