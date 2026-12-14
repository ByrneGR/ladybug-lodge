/// Warming an egg with a finger: the player holds it ([press]) and a ring
/// of warmth fills over [holdFor] seconds ([fill]), with a heartbeat that
/// quickens as it fills ([beat]). Let go early ([lift]) and the ring eases
/// back down at [coolRate] a second; nothing is lost, so it's just held
/// again. Once full it's a warming ([done] goes up): it rests cozy for
/// [cozyFor] and won't fill again until the finger is lifted and pressed
/// anew. [warmingsToHatch] warmings hatch it (the jar does that, as the
/// last one lands).
///
/// Times are in seconds. The jar reads what happened each frame with
/// [takeBeat] and [takeWarmed].
class EggWarmth {
  EggWarmth({this.done = 0});

  /// Warmings it takes to hatch.
  static const warmingsToHatch = 3;

  /// How long a hold takes to fill the ring.
  static const holdFor = 4.0;

  /// How fast the ring eases back once let go, a share of it a second.
  static const coolRate = 0.35;

  /// How long it rests cozy after a warming.
  static const cozyFor = 1.5;

  /// The heartbeat's gap, slow at an empty ring and quicker at a full one.
  static const slowBeat = 0.9, quickBeat = 0.4;

  /// The warmings it's had.
  int done;

  /// How full the ring is now, 0 to 1.
  double fill = 0;

  /// Whether a finger is on it.
  bool holding = false;

  /// Lifted since its last warming, so a new press can fill it.
  bool _lifted = true;

  double _cozy = 0;
  double _untilBeat = 0;
  bool _beat = false, _warmed = false;

  /// Whether it's had all its warmings.
  bool get complete => done >= warmingsToHatch;

  /// Whether it's resting cozy after a warming.
  bool get cozy => _cozy > 0;

  /// Whether the ring is filling now.
  bool get filling => holding && _lifted && !complete && !cozy;

  /// How warm it looks, 0 to 1: the ring, or full while it rests cozy.
  double get glow => cozy ? 1 : fill;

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
    if (_cozy > 0) {
      _cozy -= dt;
      if (_cozy <= 0) {
        _cozy = 0;
        fill = 0;
      }
      return;
    }
    if (!filling) {
      fill = (fill - coolRate * dt).clamp(0.0, 1.0);
      return;
    }
    fill = (fill + dt / holdFor).clamp(0.0, 1.0);
    _untilBeat -= dt;
    if (_untilBeat <= 0) {
      _beat = true;
      _untilBeat = beat;
    }
    if (fill >= 1) {
      done++;
      _warmed = true;
      _cozy = cozyFor;
      _lifted = false;
    }
  }
}
