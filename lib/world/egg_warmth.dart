/// Warming an egg with a finger: the player holds it ([press]) and a ring
/// of warmth fills over [holdFor] seconds ([fill]), with a heartbeat that
/// quickens as it fills ([beat]). Let go early ([lift]) and the ring eases
/// back down at [coolRate] a second; nothing is lost, so it's just held
/// again. Once full it holds there a moment at its hottest ([peakFor],
/// [peaking]; lifting then loses nothing), then it's a warming ([done]
/// goes up, [warmFor] after the press): it rests cozy for
/// [cozyFor] and won't fill again until the finger is lifted and pressed
/// anew. Then it's toasty for [restFor] of garden time ([restLeft], which
/// the jar sets from `Nursling.warmedAt`): held then it doesn't fill. Once
/// rested it [wantsWarming] again (its ring hints at it and it shivers).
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

  /// How long a full ring holds at its hottest before the warming lands.
  static const peakFor = 0.4;

  /// A whole warming, from press to landing.
  static const warmFor = holdFor + peakFor;

  /// How fast the ring eases back once let go, a share of it a second.
  static const coolRate = 0.35;

  /// How long it rests cozy (glowing full) after a warming.
  static const cozyFor = 1.5;

  /// How fast its golden afterglow fades after that, a share a second.
  static const fadeRate = 0.4;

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
  double _peak = 0;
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

  /// Whether it's full and holding at its hottest, about to land.
  bool get peaking => _peak > 0;

  /// Whether the ring is filling now.
  bool get filling =>
      holding &&
      _lifted &&
      !complete &&
      !cozy &&
      !resting &&
      !incubating &&
      !peaking;

  /// Whether it wants warming now: incubated, rested, not held, not done.
  bool get wantsWarming =>
      !complete && !resting && !cozy && !holding && !incubating && !peaking;

  /// How warm it looks, 0 to 1: the ring, full while it rests cozy, then
  /// fading.
  double get glow =>
      cozy || peaking ? 1 : (fill > _afterglow ? fill : _afterglow);

  /// How hot its warmth looks, 0 (a soft peach) to 1 (a warm coral-red):
  /// the ring's fill, hottest while it peaks.
  double get heat => cozy || peaking ? 1 : fill;

  /// How far its warmth has cooled to gold after a warming, 0 to 1: eased
  /// over its cozy spell, then gold while its afterglow fades.
  double get cooled {
    if (cozy) {
      final k = 1 - _cozy / cozyFor;
      return k * k * (3 - 2 * k);
    }
    return _afterglow > 0 && _afterglow >= fill ? 1 : 0;
  }

  /// How strong its heartbeat is, 0 to 1: barely there at an empty ring,
  /// pronounced as it nears full.
  double get beatStrength => fill * fill;

  /// How long a heartbeat's pulse lasts at [beatStrength] [s].
  static double pulseFor(double s) => 0.12 + 0.16 * s;

  /// The current heartbeat's pulse, 0 to 1: a quick rise, a soft fall.
  double get pulse {
    if (!filling) return 0;
    final k = sinceBeat / pulseFor(beatStrength);
    if (k >= 1) return 0;
    const rise = 0.15;
    if (k < rise) return k / rise;
    final f = 1 - (k - rise) / (1 - rise);
    return f * f;
  }

  /// How much the egg itself swells on a heartbeat, as shares of its size
  /// across and up ([throb] at full), and how strong the faintest beat's
  /// throb is, so even the first is plain to see.
  static const throbWide = 0.07, throbTall = 0.1, throbFloor = 0.5;

  /// How far the egg is swelled by its heartbeat now, 0 to 1: the [pulse],
  /// from [throbFloor] at an empty ring to whole near full.
  double get throb => pulse * (throbFloor + (1 - throbFloor) * beatStrength);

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
    if (_peak > 0) {
      _peak -= dt;
      if (_peak <= 0) {
        _peak = 0;
        done++;
        _warmed = true;
        sinceWarmed = 0;
        _cozy = cozyFor;
      }
      return;
    }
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
      _peak = peakFor;
      _lifted = false;
    }
  }
}
