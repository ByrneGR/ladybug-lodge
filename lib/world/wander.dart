import 'dart:math' as math;
import 'dart:ui';

import 'bounce.dart';
import 'ball_moves.dart';
import 'cheer.dart';
import 'dance.dart';
import 'critters.dart';
import 'flight.dart';
import 'graze.dart';
import 'greeting.dart';
import 'hide_and_seek.dart';
import 'hop_flutter.dart';
import 'idle.dart';
import 'moss_bed.dart';
import 'terrarium_map.dart';
import 'tuck_in.dart';

/// A critter's life on the paths: it rests on a node a while (playing its
/// [IdleAnimation]), then walks to another node along the paths
/// ([TerrariumMap.route]), and rests again.
///
/// It walks like something alive rather than a machine: it speeds up as it
/// sets off and slows to a stop ([accel], up to [speed] at its own
/// [paceRange] for the walk), surging a little with each step
/// ([stepSurge]); it takes the
/// paths' corners in curves ([smooth]); now and then it stops at a node on
/// the way for a moment ([pauseChance]); it only turns round when it's
/// plainly heading the other way ([turnShare]), and then it slows to a
/// stop first and turns in a beat ([turnTime]) before easing off again;
/// and resting or paused, it now and then glances the other way and back
/// ([glanceEvery]). Sometimes, rather than walk, it flies there
/// ([flyChanceFor], a [Flight]: up toward the window and on a sightseeing
/// tour across the jar first, turning round in the air as it goes): more
/// often the further the paths would take it. Its legs step one walk
/// frame per [stride] it covers, so they slow down and speed up with it
/// and its planted feet stay put on the ground. [at] is where it is, in
/// fractions of an art pixel: it's drawn there to the nearest physical
/// pixel, so it glides.
///
/// It has little habits, each at its own random pace and never two at
/// once: now and then it walks over to see a plant ([visitEvery]: to the
/// path node nearest one of [plants]) and stands beside it looking at it
/// with its curious face ([visitFor]); resting, it glances up toward the
/// window ([windowGlanceEvery], at [windowX]); and its idle loop has it
/// smile to itself ([IdleAnimation.smileEvery]). Tapped, it [cheer]s: stops, turns to
/// your finger, hops and beams ([Cheer]), then carries on.
///
/// It knows the jar's [others]. Walking up behind one standing on its way
/// (or one coming the other way), it slows to stop [keepGap] short, waits a
/// beat ([waitFor]) and then steps aside ([stepAside]) to get by, or steps
/// aside straight away now and then ([waitChance]). It never sets off for a
/// node another rests on or is heading to ([claimed]), and arriving where
/// one rests anyway (a plant visit) it rests a little short of it. Still,
/// it sometimes glances at one passing close ([critterGlanceEvery],
/// [critterGlanceChance]), never at the same one twice in a row. And it
/// [notice]s a plant planted or grown near it: turns to look, curious, and
/// maybe walks over to see it ([noticeVisitChance]).
class Wander {
  Wander({
    required this.map,
    required String node,
    math.Random? random,
    this.reduceMotion = false,
    this.plants = const [],
    this.windowX,
    this.canFly = true,
    this.canFlutter = false,
    this.canRoll = false,
    this.shy = false,
  }) : _random = random ?? math.Random(),
       _node = node,
       _at = map.node(node).at {
    idle = IdleAnimation(random: _random);
    _restLeft = _between(restFor) * _random.nextDouble();
    _untilVisit = _between(visitEvery);
    _untilWindow = _between(windowGlanceEvery);
    _untilFlutter = _between(flutterEvery);
  }

  /// The paths it walks: the game swaps in a copy with a pool's nodes
  /// closed while a waterfall flows (`TerrariumMap.closing`).
  TerrariumMap map;
  final math.Random _random;

  /// With Reduce Motion it doesn't fidget while resting or fly; it still
  /// walks.
  bool reduceMotion;

  /// Whether it can fly at all (its stage has wings for it,
  /// `CritterStage.flies`): if not, it always walks.
  bool canFly;

  /// Whether it tries its soft wings now and then while resting, a hop and
  /// a buzz on its spot or a short wobbly hop along ([HopFlutter],
  /// `CritterStage.flutters`).
  bool canFlutter;

  /// Whether it can curl into a ball and roll where it's going
  /// (`CritterStage.rolls`): now and then, setting off on a walk of
  /// [rollLeast] or more, it does ([rollChance]; not with Reduce Motion).
  /// It curls up on its spot ([curlFrame] a frame, [CritterPose.curling]),
  /// rolls there without stopping or turning round, up to [rollSpeed]
  /// (a frame of its turn per [rollStride]), slows to a stop, uncurls and
  /// peeks out over its shell ([peekFor]) before it stands up. Anything
  /// that stops its walk (a tap, a plant it notices, being sent somewhere)
  /// has it up on its feet at once, to go on walking.
  bool canRoll;

  /// Whether it's shy (`CritterType.shy`): tapped, it hides in its shell
  /// and peeks out before it smiles (`Cheer.shy`), and it hides from a bug
  /// passing close rather than glance at it ([shyGlanceChance], peeking out
  /// for the last [shyPeek] of the glance).
  bool shy;

  /// Whether it's holding still, hoping for nectar (the jar is feeding and
  /// it can eat): on the ground it stops where it is and looks up with its
  /// curious face until it's fed or feeding ends; then it carries on. In
  /// the air it finishes its flight first.
  bool hold = false;

  /// Whether it's holding still now ([hold], on the ground and not busy
  /// beaming or trying its wings).
  bool get holding =>
      hold && !flying && _flutter == null && _cheer == null && _turnLeft <= 0;

  /// Whether it's asking to play hide and seek (`TerrariumGame.seekInviter`):
  /// on the ground it stops where it is and plays peekaboo ([peekaboo]),
  /// its hands over its eyes then beaming, till it's tapped or gives up.
  bool get invite => _invite;
  set invite(bool on) {
    if (on && !_invite) _inviteTime = 0;
    _invite = on;
  }

  bool _invite = false;
  double _inviteTime = 0;

  /// Whether it's playing peekaboo now ([invite], on the ground, not busy).
  bool get inviting =>
      _invite &&
      !_inGame &&
      !flying &&
      _flutter == null &&
      _cheer == null &&
      _turnLeft <= 0;

  /// Peekaboo: its hands over its eyes for [peekabooHide] (bobbing every
  /// [peekabooBob]), then beaming for [peekabooShow], over and over.
  static const peekabooHide = 1.2, peekabooShow = 0.7, peekabooBob = 0.3;

  /// Its peekaboo frame [t] seconds in ([CritterPose.coverEyes0] held with
  /// Reduce Motion).
  static CritterPose peekaboo(double t, {bool still = false}) {
    if (still) return CritterPose.coverEyes0;
    final k = t % (peekabooHide + peekabooShow);
    if (k >= peekabooHide) return CritterPose.happy;
    return (k / peekabooBob).floor().isEven
        ? CritterPose.coverEyes0
        : CritterPose.coverEyes1;
  }

  late final IdleAnimation idle;

  /// Where the plants in the jar stand (their drawn feet), for its visits.
  List<Offset> plants;

  /// The middle of the window, sideways, in art pixels: where it glances
  /// up to (null: it doesn't).
  double? windowX;

  /// The jar's critters (the scene's list, which may hold this one too), so
  /// it keeps its distance and notices them.
  List<Wander> others = const [];

  Iterable<Wander> get _others => others.where((o) => !identical(o, this));

  /// On the ground, where walkers must get round it (not flying).
  bool get _grounded => !flying;

  /// How far ahead along its way it looks for someone in it, in art
  /// pixels, and how near its way they must be to be in it.
  static const lookAhead = 36.0;
  static const laneWidth = 10.0;

  /// The closest it rests to another resting critter.
  static const restGap = keepGap - 6;

  /// How far short of someone in its way it stops, along its way.
  static const keepGap = 20.0;

  /// How long it waits behind someone standing in its way before stepping
  /// aside, and the chance it waits first rather than stepping aside
  /// straight away. It never waits longer than [maxWait] in all.
  static const waitFor = (0.6, 1.4);
  static const waitChance = 0.6;
  static const maxWait = 4.0;

  /// How far it steps aside to get by (art pixels, across its way), how
  /// fast (art pixels a second), and its pace getting by (a share of
  /// [speed]).
  static const stepAside = 7.0;
  static const asideRate = 10.0;

  static const passPace = 0.55;

  /// The least it steps aside: where there's no room for that (a hill on
  /// either side of a narrow path), it waits a while and then goes on.
  static const minAside = 3.0;

  /// How far before stopping short of someone it may start stepping aside
  /// to get by them, along its way (about what easing aside takes).
  static const asideRun = 12.0;

  /// Seconds between glances at a critter passing close, the chance it
  /// glances when one does, how close, and how long it looks.
  static const critterGlanceEvery = (18.0, 45.0);
  static const critterGlanceChance = 0.5;
  static const critterGlanceNear = 32.0;

  /// How far apart two must get before their next passing counts as new.
  static const critterParted = 48.0;
  static const critterGlanceFor = (0.9, 1.6);

  /// How near a plant planted or grown must be for it to notice, how long
  /// it looks, and the chance it then walks over to see it.
  static const noticeRange = 120.0;
  static const noticeFor = (1.6, 2.6);
  static const noticeVisitChance = 0.5;

  /// Noticing, it's surprised for this long first, once it has turned to
  /// look, then curious ([CritterPose.surprised]).
  static const surprisedFor = 0.6;

  /// Tapped again within this many seconds of a cheer's end, it winks
  /// instead of beaming ([Cheer.wink]).
  static const winkWithin = 4.0;

  /// The share of its glances at a passing critter that are a wink.
  static const winkChance = 0.3;

  /// The share of its flights that are happy ones ([Flight.happy]).
  static const happyFlightChance = 0.25;

  /// Seconds between visits to a plant (from when it sets off on the last
  /// one), and how long it stands looking at the plant.
  static const visitEvery = (35.0, 80.0);
  static const visitFor = (3.0, 5.0);

  /// Seconds between glances up toward the window while resting, and how
  /// long each lasts.
  static const windowGlanceEvery = (14.0, 32.0);
  static const windowGlanceFor = (1.4, 2.4);

  /// Seconds resting between tries at its soft wings, if it [canFlutter].
  static const flutterEvery = (14.0, 35.0);

  /// How often it flies rather than walks: [flyChance], plus
  /// [flyChancePerPixel] for every art pixel the paths would take it, up
  /// to [maxFlyChance] (see [flyChanceFor]).
  /// Flying is the grown bug's showpiece, so it's common, but it still
  /// walks plenty (and always walks to see a plant).
  static const flyChance = 0.2;
  static const flyChancePerPixel = 0.0015;
  static const maxFlyChance = 0.65;

  /// The chance it flies to a node rather than walking [routeLength] art
  /// pixels along the paths there.
  static double flyChanceFor(double routeLength) =>
      math.min(maxFlyChance, flyChance + flyChancePerPixel * routeLength);

  /// How long it rests on a node between walks (a random time between).
  static const restFor = (6.0, 16.0);

  /// Rolling ([canRoll]): how often a walk of [rollLeast] art pixels or
  /// more is a roll, how fast it goes and gets going (art pixels a second,
  /// and a second squared), and how far it rolls per frame of its turn
  /// (its ball's way round, over [CritterPose.roll]'s frames).
  static const rollChance = 0.35;
  static const rollLeast = 48.0;
  static const rollSpeed = 46.0;
  static const rollAccel = 70.0;
  static const rollStride = 6.7;

  /// How long each frame of curling up (and uncurling) shows, and how long
  /// it peeks out over its shell once it's stopped.
  static const curlFrame = 0.1;
  static const peekFor = 0.5;
  static const curlTime = curlFrame * 2;

  /// A shy one's ([shy]): how often it hides from a bug passing close, and
  /// how long before the end of that it peeks out.
  static const shyGlanceChance = 0.85;
  static const shyPeek = 0.5;

  /// Whether it's rolled up (curling, rolling or uncurling).
  bool get rolling => _rolling && walking;
  bool _rolling = false;
  bool _rollOn = false;
  double _curled = 0;
  double? _uncurl;
  int _rollFrame = 0;
  double _sinceRoll = 0;

  CritterPose get _rollPose {
    const curl = CritterPose.curling;
    if (_uncurl case final t?) {
      final i = (t / curlFrame).floor();
      return i < curl.length ? curl[curl.length - 1 - i] : CritterPose.hide;
    }
    if (_curled < curlTime) return curl[(_curled / curlFrame).floor()];
    return CritterPose.roll[_rollFrame];
  }

  /// Curls up and rolls to node [goal].
  void _rollTo(String goal) {
    walkTo(goal, pauses: false);
    if (!walking) return;
    _rolling = true;
    _rollOn = true;
    _curled = 0;
    _uncurl = null;
    _rollFrame = 0;
    _sinceRoll = 0;
    _pace = rollSpeed / speed;
  }

  /// Up out of its ball at once, to walk the rest of its way.
  void _endRoll() {
    if (!_rolling) return;
    _rolling = false;
    _uncurl = null;
    _pace = _between(paceRange);
    _turns = [];
    if (_goal case final goal? when walking) walkTo(goal);
  }

  /// At its walk's end: a roller uncurls first.
  void _endWalk() {
    if (_rolling) {
      _uncurl = 0;
      _v = 0;
      return;
    }
    _arrive();
  }

  /// Its walking speed, in art pixels a second, and how quickly it gets
  /// up to it and slows down again, in art pixels a second, a second.
  static const speed = 18.0;
  static const accel = 32.0;

  /// Each walk goes at its own pace, a share of [speed] picked as it sets
  /// off, so no two walks are quite alike.
  static const paceRange = (0.85, 1.08);

  /// Its body surges with its steps: it's slowest as a foot comes down and
  /// quickest between, by this share either way (two surges a walk cycle,
  /// one a step), so it pushes off each foot rather than sliding.
  static const stepSurge = 0.18;

  /// Each step bounces its own height ([stepBounce]), a share of the drawn
  /// bounce: picked as its foot comes down, somewhere in [bounceRange] but
  /// eased toward the last step's ([bounceKeep] of it kept), so steps
  /// differ without jolting; one foot of each walk pushes off a little
  /// harder than the other (up to [footFavor] either way); and slow steps
  /// bounce less (by its speed over a mid pace, from [bounceSlowest]), so
  /// it sets off and comes to a stop softly. Chance from a hash, not the
  /// critter's random, so what it does is unchanged.
  static const bounceRange = (0.7, 1.15);
  static const bounceKeep = 0.5;
  static const footFavor = 0.08;
  static const bounceSlowest = 0.4;

  /// The fastest it ever moves on foot, in art pixels a second.
  static double get fastest => speed * paceRange.$2 * (1 + stepSurge);

  /// It never creeps slower than this into a stop, so it gets there.
  static const minSpeed = 3.0;

  /// Art pixels covered per walk frame: two (a coarse pixel, as the walk
  /// cycle is drawn), so the feet stay put.
  static const stride = 2.0;

  /// How often it stops at a node on the way, and for how long.
  static const pauseChance = 0.35;
  static const pauseFor = (0.5, 1.4);

  /// It turns round once its way sideways, over the next [turnLook] art
  /// pixels, is at least this share of its way the other way: low, so it
  /// never slides off backwards down a slanting stretch (the stairs), but
  /// not so low that a path running straight up or down the jar flips it.
  static const turnShare = 0.12;

  /// How far ahead it looks to tell which way its way goes sideways, so a
  /// wiggle in a rounded corner doesn't turn it round.
  static const turnLook = 10.0;

  /// How long a turn takes, stopped: it faces the new way halfway, and
  /// over the middle half of it faces straight out ([CritterPose.front]),
  /// so it swings round rather than flipping.
  static const turnTime = 0.24;

  /// Glancing the other way (or back), it faces straight out this long
  /// first ([CritterPose.front]), so the glance doesn't snap.
  static const glanceSwivel = 0.07;

  /// How often it glances the other way while resting or paused, and for
  /// how long.
  static const glanceEvery = (3.0, 8.0);
  static const glanceFor = (0.6, 1.4);

  /// Where its feet are, in art pixels (fractions as it walks); flying,
  /// the point on the ground under it.
  Offset get at => _at;
  Offset _at;

  /// How high it is over [at], in art pixels: 0 unless it's flying or
  /// hopping for joy.
  double get lift =>
      _jump?.lift ??
      _tuck?.lift ??
      _bounce?.lift ??
      _dance?.lift ??
      _flight?.lift ??
      _flutter?.lift ??
      _cheer?.lift ??
      _greetJoy?.lift ??
      0;

  /// Its nap in a bed, while it lasts ([tuckIn]).
  TuckIn? get tuck => _tuck;
  TuckIn? _tuck;

  /// How it'll be tucked in once it's beside the bed ([tuckIn]).
  TuckIn Function(Offset from)? _tuckTo;

  /// Facing the bed as it waits by it.
  Facing? _bedSide;

  /// Whether it's on its way to a bed, or napping in (or by) it.
  bool get tucking => _tuckTo != null || _tuck != null;

  /// Its go on the trampoline, while it lasts ([jumpOn]).
  Bounce? get bouncing => _bounce;
  Bounce? _bounce;

  /// Where it's on its way to jump ([jumpOn]): the trampoline's foot and
  /// how high its leaf is.
  ({Offset onto, double surface})? _jumpTo;

  /// The bite it's going for ([graze]): the plant's foot, its plot and the
  /// side it eats from; kept till the bite is taken ([takeBite]).
  ({Offset plant, String plot, PlantSide side})? _grazeTo;

  /// Its bite of a plant, while it lasts ([graze]).
  Graze? get grazingNow => _graze;
  Graze? _graze;

  /// Whether it's on its way to take a bite of a plant, or taking it.
  bool get grazing => _grazeTo != null || _graze != null;

  /// The plot of the plant it's on its way to bite, or biting; null if
  /// none.
  String? get grazingPlot => _grazeTo?.plot;

  /// The plot and side of the bite it's just chomped, once ([Graze.biteAt]):
  /// the plant there loses a bite. Null otherwise.
  ({String plot, PlantSide side})? takeBite() {
    final g = _graze, to = _grazeTo;
    if (g == null || to == null || !g.takeBite()) return null;
    return (plot: to.plot, side: to.side);
  }

  /// Whether it's on its way to the trampoline, or on it.
  bool get jumping => _jumpTo != null || _bounce != null;

  /// Its dance to the boombox, while it lasts ([danceBy]).
  Dance? get dancing => _dance;
  Dance? _dance;

  /// How it'll dance once it's by the boombox ([danceBy]), and the way
  /// it'll face.
  Dance Function(Offset from, Facing facing)? _danceTo;
  Facing? _danceSide;

  /// Whether it's on its way to dance by the boombox, or dancing.
  bool get dancer => _danceTo != null || _dance != null;

  /// Whether it's on its way to a thing or using one: the trampoline, a
  /// bed or the boombox.
  bool get _onAThing => jumping || tucking || dancer || _inGame || greeting;

  /// Whether it's playing hide and seek (`TerrariumGame.hideAndSeek`):
  /// till the game's over it stays where the game puts it, sets off for
  /// nothing and takes up no habits ([joinGame], [leaveGame]).
  bool get inGame => _inGame;
  bool _inGame = false;

  /// Where it's hiding, or null ([hideAt]).
  Offset? get hidingAt => _hidingAt;
  Offset? _hidingAt;

  /// Whether it's hiding now: crouched where [hideAt] put it.
  bool get hiding => _hidingAt != null;

  /// Whether it can start a game of hide and seek: on the ground and not
  /// busy with anything that won't stop for it.
  bool get canJoinGame =>
      !flying &&
      !_inGame &&
      _flutter == null &&
      _gatherLeft <= 0 &&
      !jumping &&
      !tucking &&
      !dancer &&
      !grazing &&
      !greeting &&
      !holding;

  /// Starts a game of hide and seek: it stops where it is ([canJoinGame]
  /// first). Returns whether it joined.
  bool joinGame() {
    if (!canJoinGame) return false;
    _stopForGame();
    _invite = false;
    _inGame = true;
    return true;
  }

  /// Hides at [at] (its feet there, art pixels), facing [facing], crouched
  /// till it's found ([unhide]). It scurried there while the player's eyes
  /// were covered, so it's simply there. Only [inGame].
  void hideAt(Offset at, Facing facing) {
    if (!_inGame) return;
    _stopForGame();
    _jump = null;
    _cheerAfter = null;
    _hidingAt = at;
    _at = at;
    _node = nearestNode(at);
    _facing = facing;
  }

  /// Found: it's out of hiding, still in the game.
  void unhide() {
    _hidingAt = null;
    _tell = null;
  }

  /// Found, it jumps out of hiding into the open toward [to] (a node, at
  /// most [JumpOut.reach] off), surprised, then cheers facing [toward]
  /// (with Reduce Motion it's just out, and cheers).
  void jumpOut(Offset to, {required Facing toward}) {
    if (_hidingAt == null) return;
    unhide();
    _cheerAfter = toward;
    if (reduceMotion) {
      _landJump();
      return;
    }
    final target = JumpOut.toward(_at, to);
    if ((target - _at).dx.abs() > 1) {
      _facing = target.dx < _at.dx ? Facing.left : Facing.right;
    }
    _jump = JumpOut(_at, target);
  }

  /// Its jump out of hiding, while it lasts.
  JumpOut? get jumpingOut => _jump;
  JumpOut? _jump;
  Facing? _cheerAfter;

  void _landJump() {
    if (_jump case final j?) _at = j.to;
    _jump = null;
    _node = nearestNode(_at);
    final toward = _cheerAfter;
    _cheerAfter = null;
    if (toward != null) cheer(toward: toward);
  }

  /// The tell it's playing while hiding, or null ([tell]).
  TellPlay? get telling => _tell;
  TellPlay? _tell;

  /// Hiding, gives itself away a little ([SeekTell]): its antennae
  /// twitch up, it giggles, or it peeks out [side]ways (-1 left, 1 right)
  /// and back. Held still with Reduce Motion. Not mid-tell.
  bool tell(SeekTell tell, {int side = 1}) {
    if (_hidingAt == null || _tell != null || tell == SeekTell.rustle) {
      return false;
    }
    _tell = TellPlay(tell, side: side, still: reduceMotion);
    return true;
  }

  /// The game's over: it goes back to its day from where it stands.
  void leaveGame() {
    _inGame = false;
    _hidingAt = null;
    _tell = null;
    if (_jump != null) _landJump();
    _restLeft = _between(restFor);
  }

  /// Stops whatever it was doing on the ground, where it is.
  void _stopForGame() {
    _endGlance(swivel: false);
    _goal = null;
    _v = 0;
    _aside = Offset.zero;
    _shift = 0;
    _passing = null;
    _cheer = null;
    _turnLeft = 0;
    _pauseLeft = 0;
    _waitLeft = 0;
    _noticeLeft = 0;
    _noticeVisit = false;
    _visit = null;
    _visitLeft = 0;
  }

  /// Whether it has finished a go since this was last asked ([takeJumped]).
  bool _jumped = false;

  /// Whether it finished a go on the trampoline since the last call.
  bool takeJumped() {
    final was = _jumped;
    _jumped = false;
    return was;
  }

  /// How far it's drawn to the side of [at], in art pixels: its weave in
  /// the air ([Flight.drift]), its teeter and stumble trying its wings
  /// ([HopFlutter.drift]), else 0.
  double get drift =>
      _tell?.drift ??
      _flight?.drift ??
      _flutter?.drift(_facing == Facing.right ? 1 : -1) ??
      (_gatherLeft > 0 ? _tremble : 0);

  /// Its try at its soft wings, while it lasts ([canFlutter]).
  HopFlutter? get fluttering => _flutter;
  HopFlutter? _flutter;
  late double _untilFlutter;

  /// The node its try at its wings carries it to, while it does.
  String? _hopTo;

  /// Of its tries at its wings, the share that get it somewhere: a short
  /// hop to the next node along a straight path the way it faces, between
  /// [hopLeast] and [hopMost] away and free. The rest buzz on its spot.
  static const hopChance = 0.65;
  static const hopLeast = 8.0;
  static const hopMost = 44.0;

  /// Whether it's turning round to hop the other way ([_tryWings]).
  bool _hopAfterTurn = false;

  /// A try at its wings: a hop to a node near by if one will do
  /// ([hopChance]), else a buzz on its spot. With none the way it faces
  /// but one the other way, it turns round first (null) and hops once it
  /// has.
  HopFlutter? _tryWings() {
    final forced = _hopAfterTurn;
    _hopAfterTurn = false;
    final here = map.node(_node).at;
    if ((!forced && _random.nextDouble() >= hopChance) ||
        (_at - here).distance > 0.5) {
      return HopFlutter();
    }
    final taken = claimed;
    final near = [
      for (final id in map.links[_node] ?? const <String>[])
        if (map.edgeBetween(_node, id)!.via.isEmpty && !taken.contains(id))
          if (map.node(id).at case final at
              when (at.dx - here.dx).abs() >= 2 &&
                  (at - here).distance >= hopLeast &&
                  (at - here).distance <= hopMost)
            (id, at),
    ];
    final way = _facing == Facing.right ? 1 : -1;
    final ahead = [
      for (final (id, at) in near)
        if ((at.dx - here.dx) * way > 0) (id, at),
    ];
    if (ahead.isEmpty) {
      if (near.isEmpty || forced) return HopFlutter();
      _hopAfterTurn = true;
      _turn(_other(_facing));
      return null;
    }
    final (id, at) = ahead[_random.nextInt(ahead.length)];
    _hopTo = id;
    return HopFlutter(from: _at, to: at);
  }

  /// Its happy reaction to a tap, while it lasts ([cheer]).
  Cheer? get cheering => _cheer;

  /// Stops beaming, if it's cheering and not in the air: off to do
  /// something else at once.
  void endCheer() {
    final c = _cheer;
    if (c == null || c.lift > 0 || c.sipping) return;
    _cheer = null;
    _sinceCheer = 0;
  }

  /// Leaves whatever it's looking at, or stopped for on a walk, so it can
  /// set off at once (after a ball).
  void dropEverything() {
    _endGlance();
    _noticeLeft = 0;
    _noticeVisit = false;
    _visitLeft = 0;
    _visit = null;
    _pauseLeft = 0;
    _waitLeft = 0;
  }

  /// How fast to walk to [goal]: [hurry] times its pace, or with a [rush]
  /// on, the least from there up to its `most` that gets it there within
  /// its `within` seconds (its `most`, if none does), so a long way off
  /// it sprints rather than keeps the player waiting.
  double _rushTo(
    String goal,
    double hurry,
    ({double within, double most})? rush,
  ) {
    final way = wayTo(goal);
    if (rush == null || way == null || way.length < 2) return hurry;
    final path = smooth(way);
    for (var h = hurry; h < rush.most; h += 0.25) {
      if (walkTime(path, _facing, h) <= rush.within) return h;
    }
    return math.max(hurry, rush.most);
  }

  /// Walks [by] times as fast from here on, up to [most] times its usual
  /// pace.
  void hurryUp(double by, {required double most}) {
    if (!walking || _hurry >= most) return;
    final to = math.min(most, _hurry * by);
    _pace *= to / _hurry;
    _hurry = to;
  }

  /// About how long till it gets where it's walking, in seconds (0 if it
  /// isn't): what's left of its way at its pace, a [stopCost] for each
  /// turn round on it, and slowing to a stop at the end.
  double get arrivesIn {
    if (!walking || _legs.isEmpty) return 0;
    var left = math.max(0.0, _length - _along);
    for (var i = _leg + 1; i < _legs.length; i++) {
      left += _lengthOf(_legs[i]);
    }
    final turns = _turns?.length ?? 0;
    final top = speed * math.max(0.1, _pace);
    return left / top +
        turns * stopCost(_hurry) +
        top / (2 * accelAt(_hurry)) +
        _turnLeft +
        _pauseLeft +
        _waitLeft;
  }

  /// What a walk at [hurry] loses each time it turns round on its way:
  /// slowing to a stop, the turn, and getting going again.
  static double stopCost(double hurry) =>
      turnTimeAt(hurry) + speed * paceMid * hurry / accelAt(hurry);

  /// About how long a walk along [path] takes at [hurry], setting off
  /// facing [facing]: its length at its usual pace, a [stopCost] each time
  /// it turns round, and getting going and stopping at its ends.
  static double walkTime(List<Offset> path, Facing facing, double hurry) {
    if (path.length < 2) return 0;
    final length = _lengthOf(path);
    final turns = turnsAlong(path, length, facing).length;
    return length / (speed * paceMid * hurry) +
        turns * stopCost(hurry) +
        speed * paceMid * hurry / accelAt(hurry);
  }

  /// A walk's usual pace ([paceRange]'s middle).
  static const paceMid = (0.85 + 1.08) / 2;

  /// [path]'s length.
  static double lengthOf(List<Offset> path) => _lengthOf(path);

  Cheer? _cheer;

  /// The way it faced when tapped: walking, it turns back to it after.
  Facing _cheerFrom = Facing.right;

  /// The plant it's on its way to see, or looking at.
  Offset? get visiting => _visit;
  Offset? _visit;

  /// Standing beside a plant, looking at it.
  bool get lookingAtPlant => _visitLeft > 0;
  double _visitLeft = 0;
  late double _untilVisit;

  /// Glancing up toward the window.
  bool get lookingAtWindow => _glancing && _glanceUp;
  bool _glanceUp = false;

  /// Glancing at a critter passing close ([critterGlanceEvery]).
  bool get lookingAtCritter => _glancing && _glanceCritter;

  /// The critter it's glancing at, or null.
  Wander? get glancingAt => lookingAtCritter ? _lastLookedAt : null;
  bool _glanceCritter = false;
  late double _untilCritterGlance = _between(critterGlanceEvery);

  /// The critters close by now, and those whose passing it has already
  /// decided whether to glance at (until they part).
  final Set<Wander> _near = {};
  final Set<Wander> _decided = {};

  /// The critter it glanced at last, and those it glanced at on their last
  /// passing: not again on their next.
  Wander? _lastLookedAt;
  final Set<Wander> _lookedAt = {};

  /// The plant it's turned to look at, just planted or grown ([notice]).
  Offset? get noticing => _noticeLeft > 0 ? _noticed : null;
  Offset? _noticed;
  double _noticeLeft = 0;
  double _noticeTotal = 0;
  bool _noticeVisit = false;

  /// Seconds since its last cheer ended (for a wink if tapped again).
  double _sinceCheer = double.infinity;

  /// Whether its glance at a passing critter is a wink.
  bool _glanceWink = false;

  /// Waiting behind someone in its way.
  bool get waiting => walking && _waitLeft > 0;
  double _waitLeft = 0;

  /// How long it has waited behind whoever is in its way, in all.
  double _waited = 0;
  double _waitTarget = 0;

  /// Whether it steps aside for the one in its way without waiting first.
  bool _eager = false;

  /// The one in its way it has decided about (wait or step aside), and the
  /// one it's stepping aside to get by, and to which side (+1 or -1).
  Wander? _metAhead;
  Wander? _passing;
  double _side = 0;

  /// How far it has stepped off its way (art pixels).
  Offset get aside => _aside;
  Offset _aside = Offset.zero;

  /// How far it has stepped aside, across its way (to its right if
  /// positive).
  double _shift = 0;

  /// Whether the glance turned it round (so it turns back after).
  bool _glanceTurned = false;
  late double _untilWindow;

  /// Its flight, from taking off to having landed (null on foot).
  Flight? get flight => _flight;
  Flight? _flight;

  bool get flying => _flight != null;

  /// Its first flight, just grown its wings ([firstFlight]): seconds left
  /// of gathering itself on its spot before it takes off, 0 once it has.
  double _gatherLeft = 0;

  /// Where its first flight lands, while it gathers itself.
  String? _firstGoal;

  /// Whether the flight it's on is its first.
  bool _firstFlying = false;

  /// How far it is through gathering itself for its first flight, 0 to 1,
  /// or null if it isn't.
  double? get gathering =>
      _gatherLeft > 0 ? 1 - _gatherLeft / firstFlightGather : null;

  /// Whether it's on its first flight, in the air or landing.
  bool get onFirstFlight => _firstFlying && _flight != null;

  /// Seconds it gathers itself before its first flight: looking up at the
  /// sky with its curious face for [firstFlightLook] of them, then crouched
  /// and trembling, quicker and quicker, as it works up to it.
  static const firstFlightGather = 1.8, firstFlightLook = 0.6;

  /// How far it trembles side to side gathering itself, in art pixels,
  /// and how long each side's held at first and at last.
  static const trembleSize = 0.5, trembleSlow = 0.12, trembleFast = 1 / 30;

  /// Takes its first flight, just grown its wings (`TerrariumGame`, once
  /// the grow-up's screens are done, after v1's): it looks up, crouches
  /// and trembles as it gathers itself ([gathering]), then takes off on a
  /// happy flight that ends in a circle, to a free node far across the
  /// jar. Returns whether it could: it must fly, be on the ground and not
  /// busy; never with Reduce Motion.
  bool firstFlight() {
    if (!canFly ||
        reduceMotion ||
        flying ||
        travelling ||
        _gatherLeft > 0 ||
        _flutter != null ||
        _cheer != null ||
        _turnLeft > 0 ||
        _onAThing ||
        grazing) {
      return false;
    }
    final taken = claimed;
    final far = [
      for (final n in map.openNodes)
        if (n.id != _node &&
            !taken.contains(n.id) &&
            map.route(_node, n.id) != null)
          n,
    ]..sort((a, b) => (b.at - _at).distance.compareTo((a.at - _at).distance));
    if (far.isEmpty) return false;
    _endGlance(swivel: false);
    _noticeLeft = 0;
    _noticeVisit = false;
    _visitLeft = 0;
    _visit = null;
    _firstGoal = far[_random.nextInt(math.min(3, far.length))].id;
    _gatherLeft = firstFlightGather;
    _trembleSide = 0;
    _trembleHeld = 0;
    return true;
  }

  /// Says hello to the player, back at the jar ([Greeting]): it looks up
  /// at you, surprised then curious ([Greeting.lookFor]), then, given
  /// [to], hurries there ([Greeting.hurry]; flying, circling in, if
  /// [fly]), turns to face [faceX] and hops for joy ([GreetJoy], as big as
  /// [size]); with no [to] it hops where it is. Walking, it heads there at
  /// once. Only on the ground and not busy (eating, bouncing, in bed, in a
  /// game, trying its wings, being fed or asking to play). Returns
  /// whether it did.
  bool greet(GreetSize size, {String? to, double? faceX, bool fly = false}) {
    if (flying ||
        greeting ||
        _flutter != null ||
        _cheer != null ||
        _gatherLeft > 0 ||
        _onAThing ||
        grazing ||
        hold ||
        _invite) {
      return false;
    }
    _endGlance(swivel: false);
    _noticeLeft = 0;
    _noticeVisit = false;
    _visitLeft = 0;
    _visit = null;
    idle.putOffSmile();
    _greetSize = size;
    _greetGoal = to == _node && !travelling ? null : to;
    _greetFaceX = faceX;
    _greetFly = fly && canFly && !reduceMotion;
    if (travelling && _greetGoal != null) {
      _greetSetOff();
    } else {
      _greetLook = Greeting.lookFor;
    }
    return true;
  }

  /// Whether it's saying hello ([greet]): looking up, hurrying over or
  /// hopping for joy.
  bool get greeting => _greetLook > 0 || _greetTo || _greetJoy != null;

  /// Its hello's hops, once it's there.
  GreetJoy? get greetJoy => _greetJoy;

  double _greetLook = 0;
  bool _greetTo = false;
  bool _greetFly = false;
  GreetSize _greetSize = GreetSize.small;
  String? _greetGoal;
  double? _greetFaceX;
  GreetJoy? _greetJoy;
  final _greetBeats = <GreetBeat>[];

  /// What its hello did since this was last asked ([GreetBeat]), each
  /// once.
  List<GreetBeat> takeGreetBeats() {
    final out = [..._greetBeats];
    _greetBeats.clear();
    return out;
  }

  /// Done looking up: off to where it says hello, or hopping where it is.
  void _greetSetOff() {
    _greetLook = 0;
    final goal = _greetGoal;
    if (goal == null) return _startJoy();
    _greetTo = true;
    if (_greetFly) {
      flyTo(goal, happy: true, circles: _greetSize == GreetSize.huge);
    } else {
      walkTo(goal, pauses: false, hurry: Greeting.hurry);
    }
    // No way there (or already there): it says hello where it is.
    if (!travelling) {
      _greetTo = false;
      _startJoy();
    }
  }

  /// There: turns to face the player's middle ([_greetFaceX]) and hops
  /// for joy.
  void _startJoy() {
    _greetJoy = GreetJoy(_greetSize, hop: !reduceMotion);
    final x = _greetFaceX;
    if (x != null && (x - _at.dx).abs() >= facePast) {
      final want = x < _at.dx ? Facing.left : Facing.right;
      if (want != _facing) _turn(want);
    }
  }

  /// Gathering itself, side to side, quicker and quicker: how far aside.
  double get _tremble {
    if (firstFlightGather - _gatherLeft < firstFlightLook) return 0;
    return _trembleSide.isEven ? trembleSize : -trembleSize;
  }

  /// Its tremble: which side it's on, and how long it's been there.
  int _trembleSide = 0;
  double _trembleHeld = 0;

  /// Moves its tremble on by [dt]: each side held a little shorter than
  /// the last, never under [trembleFast].
  void _trembleOn(double dt) {
    final into = firstFlightGather - _gatherLeft - firstFlightLook;
    if (into <= 0) return;
    final k = (into / (firstFlightGather - firstFlightLook)).clamp(0.0, 1.0);
    _trembleHeld += dt;
    if (_trembleHeld >= trembleSlow + (trembleFast - trembleSlow) * k) {
      _trembleHeld = 0;
      _trembleSide++;
    }
  }

  Facing get facing => switch (_dance) {
    final d? when !d.waiting && _turnLeft <= 0 => d.facingNow,
    _ => (_bounce?.spun ?? 0).isOdd ? _other(_facing) : _facing,
  };
  Facing _facing = Facing.right;

  /// The node it's resting on, or last left.
  String get node => _node;
  String _node;

  /// Where it's walking or flying to (null at rest).
  String? get goal => _goal;
  String? _goal;

  /// On its way somewhere on foot.
  bool get walking => _goal != null && !flying;

  /// On its way somewhere, walking or flying.
  bool get travelling => _goal != null;

  /// Stopped for a moment on the way (or waiting for someone in it).
  bool get pausing => walking && (_pauseLeft > 0 || _waitLeft > 0);

  /// Stopped to turn round (on the ground: in the air, see
  /// [Flight.turning]).
  bool get turning => _turnLeft > 0;

  /// Looking the other way for a moment.
  bool get glancing => _glancing;

  /// How fast it's going now, in art pixels a second.
  double get velocity => _v;

  /// The frame it shows now.
  CritterPose get pose {
    if (_tuck case final t?) return t.pose;
    if (_bounce case final b?) return b.pose;
    if (_hidingAt != null) return _tell?.pose ?? CritterPose.hide;
    if (_jump case final j?) return j.pose;
    if (_dance case final d? when !d.waiting && _turnLeft <= 0) return d.pose;
    if (turning) {
      // Facing straight out over the middle half of the turn; a cheer's
      // turn ends beaming.
      final into = _turnFor - _turnLeft;
      if (into >= _turnFor / 4 && into < _turnFor * 3 / 4) {
        return CritterPose.front;
      }
      if (_cheer case final c? when into >= _turnFor / 2) {
        return c.wink ? CritterPose.wink : CritterPose.happy;
      }
      return _noticeLeft > 0 && into >= _turnFor / 2
          ? CritterPose.surprised
          : CritterPose.rest;
    }
    if (_gatherLeft > 0) {
      return firstFlightGather - _gatherLeft < firstFlightLook
          ? CritterPose.curious
          : CritterPose.crouch;
    }
    if (_graze case final g?) return g.pose;
    if (_greetLook > 0) {
      return Greeting.lookFor - _greetLook < Greeting.surprisedFor
          ? CritterPose.surprised
          : _blinkOr(CritterPose.curious);
    }
    if (_greetJoy case final g?) return g.pose;
    if (_cheer case final c?) return c.pose;
    if (_flutter case final f?) return f.pose;
    if (_flight case final f?) return f.pose;
    if (holding) return _blinkOr(CritterPose.curious);
    if (inviting) return peekaboo(_inviteTime, still: reduceMotion);
    if (rolling && _noticeLeft <= 0) return _rollPose;
    if (_swivelLeft > 0 && !(walking && !pausing)) return CritterPose.front;
    if (_noticeLeft > 0) {
      return _noticeTotal - _noticeLeft < surprisedFor
          ? CritterPose.surprised
          : _blinkOr(CritterPose.curious);
    }
    if (walking && !pausing) return CritterPose.walk[_frame];
    if (lookingAtCritter && shy) {
      return _glanceLeft > shyPeek ? CritterPose.hide : CritterPose.peek;
    }
    if (lookingAtCritter && _glanceWink) return CritterPose.wink;
    if (lookingAtPlant || lookingAtWindow || lookingAtCritter) {
      return _blinkOr(CritterPose.curious);
    }
    return reduceMotion ? CritterPose.rest : idle.pose;
  }

  /// [face], or a blink (or half of one) if its idle loop is blinking.
  CritterPose _blinkOr(CritterPose face) =>
      !reduceMotion &&
          (idle.pose == CritterPose.blink || idle.pose == CritterPose.blinkHalf)
      ? idle.pose
      : face;

  double _restLeft = 0;
  double _pauseLeft = 0;
  double _turnLeft = 0;
  double _swivelLeft = 0;
  Facing _turnTo = Facing.right;
  double _glanceLeft = 0;
  bool _glancing = false;
  late double _untilGlance = _between(glanceEvery);

  /// Where along this leg it turns round, and which way, worked out when it
  /// sets off along it (null until then).
  List<(double, Facing)>? _turns;

  /// The way it'd walk to [goal] from where it is now (mid-walk, from the
  /// stretch it's on: [_restartFrom]), unsmoothed; null if there's none.
  List<Offset>? wayTo(String goal) {
    final (start, lead) = travelling ? _restartFrom(goal) : (_node, null);
    final route = map.route(start, goal);
    if (route == null) return null;
    final path = map.pathOf(route);
    if (lead != null && lead.length > 1) return [...lead, ...path.skip(1)];
    return [_at, ...path];
  }

  /// The nodes of this walk, from where it set off to its goal.
  List<String> _route = const [];

  /// Where to set off afresh from toward [goal], mid-walk: the node behind
  /// it or ahead of it on the stretch of its route it's on ([_route]),
  /// whichever's the shorter way, and the way to it from where it is
  /// (along the stretch, bends and all, from [at]); just the node it left,
  /// if it's not on its route.
  (String, List<Offset>?) _restartFrom(String goal) {
    final route = _route;
    if (flying || route.length < 2 || !route.contains(_node)) {
      return (_node, null);
    }
    // The stretch it's nearest.
    var best = double.infinity;
    (String, List<Offset>, String, List<Offset>)? on;
    for (var i = 1; i < route.length; i++) {
      final pts = map.edgePoints(route[i - 1], route[i]);
      for (var j = 1; j < pts.length; j++) {
        final a = pts[j - 1], b = pts[j];
        final ab = b - a;
        final len2 = ab.distanceSquared;
        final k = len2 == 0
            ? 0.0
            : (((_at - a).dx * ab.dx + (_at - a).dy * ab.dy) / len2).clamp(
                0.0,
                1.0,
              );
        final p = a + ab * k;
        final d = (_at - p).distance;
        if (d < best) {
          best = d;
          on = (
            route[i - 1],
            [_at, p, ...pts.take(j).toList().reversed],
            route[i],
            [_at, p, ...pts.skip(j)],
          );
        }
      }
    }
    if (on == null) return (_node, null);
    final (back, toBack, ahead, toAhead) = on;
    double cost(String from, List<Offset> lead) {
      final r = map.route(from, goal);
      if (r == null) return double.infinity;
      return _lengthOf(lead) + _lengthOf(map.pathOf(r));
    }

    final (node, lead) = cost(ahead, toAhead) < cost(back, toBack)
        ? (ahead, toAhead)
        : (back, toBack);
    // Without the repeats (where it's just on a bend or a node).
    final way = [lead.first];
    for (final p in lead.skip(1)) {
      if ((p - way.last).distance > 0.02) way.add(p);
    }
    if (way.length == 1) way.add(lead.last);
    return (node, way);
  }

  /// The stretches of this walk, stop to stop, each a smoothed polyline.
  List<List<Offset>> _legs = const [];
  List<String> _legEnds = const [];
  int _leg = 0;
  double _along = 0;
  double _length = 0;
  double _v = 0;
  double _sinceStep = 0;
  int _frame = 0;
  int _steps = 0;
  double _feel = 1;
  double _stepHeight = 1;

  /// This walk's pace, a share of [speed] ([paceRange]).
  double _pace = 1;

  /// How much quicker than a walk this one is (scampering after the ball).
  double _hurry = 1;
  double get hurry => _hurry;

  double _between((double, double) range) =>
      range.$1 + (range.$2 - range.$1) * _random.nextDouble();

  /// Moves on by [dt] seconds.
  void update(double dt) {
    // A roll lasts only while it's free to go on its way.
    final rolled = _rolling;
    _rollOn = false;
    _update(dt);
    if (rolled && _rolling && !_rollOn) _endRoll();
  }

  void _update(double dt) {
    _untilVisit -= dt;
    if (_cheer == null) _sinceCheer += dt;
    _untilCritterGlance -= dt;
    _swivelLeft -= dt;
    _meet();
    if (_bounce case final b?) {
      b.update(dt);
      _at = b.at;
      if (b.done) {
        _bounce = null;
        _jumped = true;
        _restLeft = _between(restFor);
      }
      return;
    }
    if (_dance case final d?) {
      if (_turnLeft > 0) {
        _turnLeft -= dt;
        if (_turnLeft <= _turnFor / 2) _facing = _turnTo;
      }
      d.update(dt);
      _at = d.at;
      if (d.done) {
        _dance = null;
        _at = d.from;
        _danced = !_danceStopped;
        _danceStopped = false;
        _restLeft = _between(restFor);
        if (_danceSide case final side?) _facing = side;
        _danceSide = null;
      }
      return;
    }
    if (_tuck case final t?) {
      if (_turnLeft > 0) {
        _turnLeft -= dt;
        if (_turnLeft <= _turnFor / 2) _facing = _turnTo;
      }
      t.update(dt);
      _at = t.at;
      if (t.onBed) _facing = Facing.right;
      if (t.done) {
        _tuck = null;
        _restLeft = _between(restFor);
        if (_bedSide case final side?) _facing = side;
        _bedSide = null;
      }
      return;
    }
    if (_jump case final j?) {
      j.update(dt);
      _at = j.at;
      if (j.done) _landJump();
      idle.update(dt);
      return;
    }
    if (_hidingAt != null) {
      if (_tell case final t?) {
        t.update(dt);
        if (t.done) _tell = null;
      }
      return;
    }
    if (_turnLeft > 0) {
      _turnLeft -= dt;
      if (_turnLeft <= _turnFor / 2) _facing = _turnTo;
      return;
    }
    if (_gatherLeft > 0) {
      _gatherLeft -= dt;
      _trembleOn(dt);
      if (_gatherLeft > 0) return;
      _gatherLeft = 0;
      final goal = _firstGoal!;
      _firstGoal = null;
      _firstFlying = true;
      flyTo(goal, happy: true, circles: true);
      return;
    }
    if (_graze case final g?) {
      g.update(dt);
      if (g.done) {
        _graze = null;
        _grazeTo = null;
        _restLeft = _between(restFor);
      }
      return;
    }
    if (_greetLook > 0) {
      _v = 0;
      if (!reduceMotion) idle.update(dt, smiles: false);
      _greetLook -= dt;
      if (_greetLook <= 0) _greetSetOff();
      return;
    }
    if (_greetJoy case final g?) {
      _v = 0;
      g.update(dt);
      if (g.takeSpins().isOdd) {
        _facing = _facing == Facing.left ? Facing.right : Facing.left;
      }
      _greetBeats.addAll(g.takeBeats());
      if (g.done) {
        _greetJoy = null;
        _restLeft = _between(restFor);
        _sinceCheer = 0;
      }
      return;
    }
    if (_cheer case final cheer?) {
      cheer.update(dt);
      if (cheer.done) {
        _cheer = null;
        _sinceCheer = 0;
        // Back to what it was doing: walking, it faces its way again.
        if (walking && _facing != _cheerFrom) _turn(_cheerFrom);
      }
      return;
    }
    if (_inGame) {
      // Between rounds it stands where it was found, blinking.
      _v = 0;
      if (!reduceMotion) idle.update(dt, smiles: false);
      return;
    }
    if (_flutter case final flutter?) {
      flutter.update(dt);
      if (flutter.at case final at?) _at = at;
      if (flutter.done) {
        _flutter = null;
        if (_hopTo case final to?) _node = to;
        _hopTo = null;
      }
      return;
    }
    if (_flight != null) {
      _fly(dt);
      return;
    }
    if (holding) {
      _endGlance();
      _v = 0;
      if (!reduceMotion) idle.update(dt, smiles: false);
      return;
    }
    if (inviting) {
      _endGlance();
      _v = 0;
      _inviteTime += dt;
      return;
    }
    if (_noticeLeft > 0) {
      if (!reduceMotion) idle.update(dt, smiles: false);
      _noticeLeft -= dt;
      if (_noticeLeft > 0) return;
      if (walking && _facing != _noticeFrom) _turn(_noticeFrom);
      if (_noticeVisit && !travelling) visit(_noticed!);
      _noticeVisit = false;
      return;
    }
    if (_visitLeft > 0) {
      if (!reduceMotion) idle.update(dt, smiles: false);
      _visitLeft -= dt;
      if (_visitLeft <= 0) _visit = null;
      return;
    }
    if (!walking) {
      _still(dt);
      _restLeft -= dt;
      // Set off only from a still pose, never mid-blink, mid-glance or
      // trying its wings.
      if (_restLeft <= 0 &&
          idle.pose == CritterPose.rest &&
          !glancing &&
          _swivelLeft <= 0 &&
          _flutter == null) {
        _setOff();
      }
      return;
    }
    _rollOn = true;
    if (_rolling && _waitLeft > 0) {
      // Waiting for someone to move on, it sits there in its ball.
      _waitLeft -= dt;
      _waited += dt;
      return;
    }
    if (_pauseLeft > 0) {
      _still(dt);
      _pauseLeft -= dt;
      if (_pauseLeft <= 0) _endGlance();
      return;
    }
    if (_waitLeft > 0) {
      _still(dt);
      _waitLeft -= dt;
      _waited += dt;
      if (_waitLeft <= 0) _endGlance();
      return;
    }
    _walk(dt);
  }

  /// Resting or paused: its idle loop, and now and then a glance, the
  /// other way or (resting) up at the window.
  void _still(double dt) {
    if (reduceMotion) {
      // A glance under way when Reduce Motion came on ends at once (it
      // would never count down), facing back without the swivel.
      _endGlance(swivel: false);
      return;
    }
    idle.update(dt, smiles: !_glancing);
    if (_glancing) {
      _glanceLeft -= dt;
      if (_glanceLeft <= 0) _endGlance();
      return;
    }
    _untilGlance -= dt;
    if (!travelling) {
      _untilWindow -= dt;
      _untilFlutter -= dt;
    }
    // Only from a still pose, one habit at a time.
    if (idle.pose != CritterPose.rest) return;
    if (_passerBy() case final other?) {
      _lastLookedAt = other;
      _lookedAt.add(other);
      _untilCritterGlance = _between(critterGlanceEvery);
      _glance(
        up: false,
        to: other.at.dx < _at.dx ? Facing.left : Facing.right,
        seconds: _between(critterGlanceFor),
      );
      _glanceCritter = true;
      _glanceWink = !shy && _random.nextDouble() < winkChance;
    } else if (_untilWindow <= 0 && windowX != null) {
      _untilWindow = _between(windowGlanceEvery);
      _glance(
        up: true,
        to: windowX! < _at.dx ? Facing.left : Facing.right,
        seconds: _between(windowGlanceFor),
      );
    } else if (canFlutter &&
        !travelling &&
        (_untilFlutter <= 0 || _hopAfterTurn)) {
      _untilFlutter = _between(flutterEvery);
      _flutter = _tryWings();
    } else if (_untilGlance <= 0) {
      _untilGlance = _between(glanceEvery);
      _glance(up: false, to: _other(_facing), seconds: _between(glanceFor));
    }
  }

  void _glance({
    required bool up,
    required Facing to,
    required double seconds,
  }) {
    _glancing = true;
    _glanceUp = up;
    _glanceCritter = false;
    _glanceLeft = seconds;
    _glanceTurned = to != _facing;
    if (_glanceTurned) _swivelLeft = glanceSwivel;
    _facing = to;
  }

  /// Looks back the way it was facing, if it's glancing.
  void _endGlance({bool swivel = true}) {
    if (!_glancing) return;
    _glancing = false;
    _glanceUp = false;
    _glanceCritter = false;
    _glanceLeft = 0;
    if (_glanceTurned) {
      _facing = _other(_facing);
      if (swivel) _swivelLeft = glanceSwivel;
    }
    // Without the swivel back, nor the rest of the one into the glance.
    if (!swivel) _swivelLeft = 0;
    _glanceTurned = false;
  }

  /// Tapped: it stops, turns toward the finger ([toward]), hops once and
  /// beams ([Cheer]; with Reduce Motion, just the face), then goes back to
  /// what it was doing. Not in the air (flying or fluttering), nor while
  /// it's already beaming.
  /// Returns whether it did.
  bool cheer({required Facing toward}) => _startCheer(toward, null);

  /// Plays the ball back with [move] ([Cheer.strike]), facing [facing]
  /// (its back to the ball for a move that reaches behind it): it whips
  /// round at once, since the ball won't wait for a turn, so the move's
  /// strike frame lands on the ball. Not in the air, nor while it's
  /// already busy. Returns whether it did.
  bool strike(Facing facing, BallMove move) => _startCheer(facing, move);

  bool _startCheer(Facing toward, BallMove? move) {
    if (greeting ||
        flying ||
        _flutter != null ||
        _cheer != null ||
        _bounce != null ||
        _dance != null ||
        _tuck != null ||
        _graze != null) {
      return false;
    }
    if (_turnLeft > 0) {
      _turnLeft = 0;
      _facing = _turnTo;
    }
    _endGlance();
    if (_visitLeft > 0) {
      _visitLeft = 0;
      _visit = null;
    }
    _noticeLeft = 0;
    _noticeVisit = false;
    _cheerFrom = _facing;
    _cheer = move == null
        ? Cheer(hop: !reduceMotion, wink: _sinceCheer < winkWithin, shy: shy)
        : Cheer.strike(move, hop: !reduceMotion);
    idle.putOffSmile();
    _v = 0;
    if (move != null) {
      _facing = toward;
    } else if (toward != _facing) {
      _turn(toward);
    }
    return true;
  }

  /// Fed nectar: it stops, looks out at you and sips, then beams
  /// ([Cheer.sip]) and goes back to what it was doing. Not in the air
  /// (flying or fluttering), nor while it's already beaming. Returns
  /// whether it did.
  bool eat() {
    if (flying ||
        _flutter != null ||
        _cheer != null ||
        _bounce != null ||
        _dance != null ||
        _tuck != null ||
        _graze != null) {
      return false;
    }
    if (_turnLeft > 0) {
      _turnLeft = 0;
      _facing = _turnTo;
    }
    _endGlance();
    if (_visitLeft > 0) {
      _visitLeft = 0;
      _visit = null;
    }
    _noticeLeft = 0;
    _noticeVisit = false;
    _cheerFrom = _facing;
    _cheer = Cheer.sip(hop: !reduceMotion);
    idle.putOffSmile();
    _v = 0;
    return true;
  }

  /// Whether it's in a rally with the ball (`TerrariumGame.rallier`, set
  /// by the game): chasing it or waiting for the next throw, it keeps its
  /// mind on the game and doesn't [notice] the jar changing.
  bool playing = false;

  /// Something changed in the jar at [plant] (planted or grown there): if
  /// it's within [noticeRange], on the ground and not busy (in the air,
  /// mid-cheer, [playing] ball or already looking at a plant), it stops and turns
  /// to look with its curious face for [noticeFor]; resting, it may then
  /// walk over to see it ([noticeVisitChance], a [visit]); walking, it
  /// carries on. Not with Reduce Motion. Returns whether it noticed.
  bool notice(Offset plant) {
    if (reduceMotion ||
        playing ||
        flying ||
        _flutter != null ||
        _cheer != null ||
        _onAThing ||
        grazing) {
      return false;
    }
    if ((plant - _at).distance > noticeRange) return false;
    if (_visitLeft > 0 || _noticeLeft > 0) return false;
    _endGlance();
    if (_turnLeft > 0) {
      _turnLeft = 0;
      _facing = _turnTo;
    }
    _noticeFrom = _facing;
    _noticed = plant;
    _noticeLeft = _noticeTotal = _between(noticeFor);
    _noticeVisit = !travelling && _random.nextDouble() < noticeVisitChance;
    _v = 0;
    idle.putOffSmile();
    final want = plant.dx < _at.dx ? Facing.left : Facing.right;
    if ((plant.dx - _at.dx).abs() >= 2 && want != _facing) _turn(want);
    return true;
  }

  /// The way it faced when it noticed a plant: walking, it turns back.
  Facing _noticeFrom = Facing.right;

  /// The nodes the [others] rest on or are heading to, and any node nearer
  /// one of those than [keepGap] (two nodes can be that close: going to
  /// one, it would stop short of whoever rests on the other, closer than
  /// [restGap]): it never sets off for one of them.
  Set<String> get claimed {
    final held = [
      for (final o in _others) map.node(o._hopTo ?? o.goal ?? o.node).at,
    ];
    return {
      for (final n in map.nodes)
        if (held.any((p) => (p - n.at).distance < keepGap)) n.id,
    };
  }

  /// Keeps track of who's close by, for its glances: a passing lasts until
  /// they've parted ([critterParted]).
  void _meet() {
    _near.clear();
    for (final o in _others) {
      final d = (o.at - _at).distance;
      final both = _grounded && o._grounded;
      if (both && d <= critterGlanceNear) _near.add(o);
      if (!both || d > critterParted) _decided.remove(o);
    }
  }

  /// A critter passing close that it glances at now, or null: it decides
  /// once per passing (at its own pace and chance), and never glances at
  /// the same one on two passings in a row.
  Wander? _passerBy() {
    for (final o in _near) {
      if (!_decided.add(o)) continue;
      if (_lookedAt.remove(o)) continue;
      if (_untilCritterGlance <= 0 &&
          _random.nextDouble() <
              (shy ? shyGlanceChance : critterGlanceChance)) {
        return o;
      }
    }
    return null;
  }

  /// Standing still (resting, paused, waiting, turning or beaming), so a
  /// walker must get round it.
  bool get _standing =>
      !walking ||
      pausing ||
      turning ||
      _cheer != null ||
      _bounce != null ||
      _dance != null ||
      _tuck != null ||
      _graze != null ||
      _noticeLeft > 0 ||
      holding ||
      inviting;

  /// Which way it's walking now (a unit vector), or zero.
  Offset get heading {
    if (!walking || _legs.isEmpty) return Offset.zero;
    final path = _legs[_leg];
    final d =
        pointAlong(path, math.min(_length, _along + 2)) -
        pointAlong(path, math.max(0, math.min(_along, _length - 1)));
    return d.distance == 0 ? Offset.zero : d / d.distance;
  }

  /// The nearest of the [others] in its way along [path] within
  /// [lookAhead], and how far along the path it is; not the one it's
  /// getting by.
  (Wander, double)? _inTheWay(List<Offset> path) {
    final way = heading;
    (Wander, double)? best;
    for (final o in _others) {
      if (!o._grounded || identical(o, _passing)) continue;
      final to = o.at - _at;
      if (to.distance > lookAhead + laneWidth) continue;
      if (to.dx * way.dx + to.dy * way.dy <= 0) continue;
      // Where its way passes closest to them.
      final end = math.min(_length, _along + lookAhead);
      var closest = laneWidth, at = -1.0;
      for (var d = _along + 1; d <= end; d += 1) {
        final gap = (o.at - (pointAlong(path, d) + _aside)).distance;
        if (gap < closest) {
          closest = gap;
          at = d;
        }
      }
      if (at >= 0 && (best == null || at < best.$2)) best = (o, at);
    }
    return best;
  }

  /// Across [path] at [d], to its right (screen y is down).
  static Offset _normalAt(List<Offset> path, double d, double length) {
    final a = pointAlong(path, math.max(0, math.min(d, length - 1)));
    final b = pointAlong(path, math.min(length, math.max(d, 0) + 2));
    final t = b - a;
    if (t.distance == 0) return Offset.zero;
    return Offset(-t.dy, t.dx) / t.distance;
  }

  /// Whether a hill hides feet at [p]: inside its outline, behind it.
  static bool hiddenBy(Occluder o, Offset p) => p.dy < o.baseY && o.contains(p);

  /// How far it can step aside to [side] on [path] between [from] and
  /// [to] along it (the most of [stepAside], down to [minAside], or 0)
  /// with its feet hidden by exactly the hills its way's are, so it never
  /// slips behind a hill's face, or pops out of one.
  double _room(double side, List<Offset> path, double from, double to) {
    var room = stepAside;
    for (var d = math.max(0.0, from); d <= math.min(_length, to); d += 2) {
      final base = pointAlong(path, d);
      final n = _normalAt(path, d, _length) * side;
      while (room >= minAside) {
        final p = base + n * room;
        if (!map.occluders.any((o) => hiddenBy(o, p) != hiddenBy(o, base))) {
          break;
        }
        room -= 1;
      }
      if (room < minAside) return 0;
    }
    return room;
  }

  /// Starts stepping aside to get by [other] (where its way passes them,
  /// [past] along [path]): away from the way they're stepping to get by
  /// this one, or from the side of the way they stand on, or else to its
  /// right. Returns whether it could.
  bool _startPassing(Wander other, List<Offset> path, double past) {
    final n = _normalAt(path, _along, _length);
    var lean = 0.0;
    if (identical(other._passing, this)) {
      final theirs = _normalAt(
        other._legs[other._leg],
        other._along,
        other._length,
      );
      lean = -(theirs.dx * n.dx + theirs.dy * n.dy) * other._side;
    } else {
      final off = other.at - _at;
      lean = -(off.dx * n.dx + off.dy * n.dy) / 2;
    }
    final sides = lean < -0.25 ? const [-1.0, 1.0] : const [1.0, -1.0];
    final from = past - keepGap - asideRun, to = past + keepGap + asideRun;
    for (final side in sides) {
      if (_room(side, path, from, to) > 0) {
        _passing = other;
        _side = side;
        return true;
      }
    }
    return false;
  }

  /// The one it's getting by is behind it now, or gone.
  bool _gotBy(Wander other) {
    if (!other._grounded) return true;
    final to = other.at - _at;
    if (to.distance > lookAhead + keepGap) return true;
    final way = heading;
    return to.dx * way.dx + to.dy * way.dy < -keepGap / 2;
  }

  /// The path node nearest [point] that no other critter has ([claimed]),
  /// or the one it rests on.
  String _nearestFreeNode(Offset point) {
    final taken = claimed..remove(_node);
    final free = [
      for (final n in map.openNodes)
        if (!taken.contains(n.id)) n,
    ];
    if (free.isEmpty) return nearestNode(point);
    return free
        .reduce(
          (a, b) => (a.at - point).distance <= (b.at - point).distance ? a : b,
        )
        .id;
  }

  /// The path node on the dirt  nearest [point].
  String nearestNode(Offset point) {
    final nodes = map.openNodes.toList();
    var best = nodes.first;
    for (final n in nodes) {
      if ((n.at - point).distance < (best.at - point).distance) best = n;
    }
    return best.id;
  }

  /// Goes to see [plant] (where it stands): walks to the path node nearest
  /// it (or the first free one of [prefer]), then stands there looking at
  /// it ([visitFor], curious). Returns whether it could.
  bool visit(
    Offset plant, {
    (double, double)? stay,
    List<String> prefer = const [],
    double hurry = 1,
  }) {
    if (_inGame || inviting) return false;
    _visitStay = stay;
    _grazeTo = null;
    final taken = claimed..remove(_node);
    final node =
        prefer.where((id) => !taken.contains(id)).firstOrNull ??
        _nearestFreeNode(plant);
    _untilVisit = _between(visitEvery);
    _endGlance();
    _visit = plant;
    if (node == _node && !travelling) {
      _lookAt(plant);
      return true;
    }
    // Walking somewhere, it turns off its way (back to the node it left,
    // if that's where it's going now).
    final route = map.route(_node, node);
    if (route == null || (route.length < 2 && !travelling)) {
      _visit = null;
      return false;
    }
    walkTo(node, pauses: false, hurry: hurry);
    return true;
  }

  /// How long it stays looking on the visit it's on, if not [visitFor].
  (double, double)? _visitStay;

  /// Comes to watch a seed being sown at [at] (`TerrariumGame.startSowing`):
  /// a [visit] that stays [watchFor], long enough to see it dug, sown and
  /// patted down (a cheer when it's tucked in ends it), standing on the
  /// first free node of [from] (beside the hole, clear of the trowel's
  /// swing) if it can. Returns whether it could.
  bool watch(Offset at, {List<String> from = const []}) {
    if (flying || _flutter != null || _cheer != null || _onAThing || grazing) {
      return false;
    }
    _noticeLeft = 0;
    _noticeVisit = false;
    return visit(at, stay: watchFor, prefer: from);
  }

  /// Seconds it watches a seed being sown, at least and at most.
  static const watchFor = (9.0, 12.0);

  /// Standing about (not walking, flying, cheering or turning), turns to
  /// face [p] if it's plainly the other way (more than [facePast] off):
  /// watching a ball come down. Returns whether it turned.
  bool faceToward(Offset p) {
    if (travelling || _cheer != null || turning) return false;
    if ((p.dx - _at.dx).abs() < facePast) return false;
    final want = p.dx < _at.dx ? Facing.left : Facing.right;
    if (want == _facing) return false;
    _turn(want);
    return true;
  }

  /// How far the other way something has to be for [faceToward] to turn.
  static const facePast = 12.0;

  /// Stands looking at [plant], turning to it first.
  void _lookAt(Offset plant) {
    _visitLeft = _between(_visitStay ?? visitFor);
    _restLeft = _between(restFor);
    final want = plant.dx < _at.dx ? Facing.left : Facing.right;
    if ((plant.dx - _at.dx).abs() >= 2 && want != _facing) _turn(want);
  }

  static Facing _other(Facing f) =>
      f == Facing.right ? Facing.left : Facing.right;

  void _turn(Facing to) {
    _turnTo = to;
    _turnFor = turnTimeAt(_hurry);
    _turnLeft = _turnFor;
    _v = 0;
  }

  /// How long its turn round takes (quicker scampering: [turnTimeAt]).
  double _turnFor = turnTime;

  /// How long a turn round takes at [hurry]: quicker scampering after a
  /// ball, up to [quickestTurn] times as quick.
  static double turnTimeAt(double hurry) =>
      turnTime / hurry.clamp(1.0, quickestTurn);

  static const quickestTurn = 1.6;

  /// How quickly it gets going and stops at [hurry], in art pixels a
  /// second, a second: scampering after a ball, nimbler the faster it
  /// goes (so a sprint isn't all getting going).
  static double accelAt(double hurry) {
    final h = math.max(1.0, hurry);
    return accel * h * h;
  }

  void _setOff() {
    _hopAfterTurn = false;
    if (_untilVisit <= 0 && plants.isNotEmpty) {
      if (visit(plants[_random.nextInt(plants.length)])) return;
    }
    final taken = claimed;
    final reachable = [
      for (final n in map.openNodes)
        if (n.id != _node && map.route(_node, n.id) != null) n.id,
    ];
    final free = [
      for (final id in reachable)
        if (!taken.contains(id)) id,
    ];
    final others = free.isEmpty ? reachable : free;
    if (others.isEmpty) {
      _restLeft = _between(restFor);
      return;
    }
    final goal = others[_random.nextInt(others.length)];
    final route = map.route(_node, goal)!;
    final length = _lengthOf(map.pathOf(route));
    if (canFly &&
        !reduceMotion &&
        _random.nextDouble() < flyChanceFor(length)) {
      flyTo(goal);
    } else if (canRoll &&
        !reduceMotion &&
        length >= rollLeast &&
        _random.nextDouble() < rollChance) {
      _rollTo(goal);
    } else {
      walkTo(goal);
    }
  }

  /// Takes off and flies to node [goal] (from where it rests), turning
  /// round first if it faces the other way from the way it sets off: up
  /// into the jar and round its sights ([Flight]), turning in the air as it
  /// goes.
  void flyTo(String goal, {bool? happy, bool? circles}) {
    if (goal == _node) return;
    _endGlance();
    _goal = goal;
    _aside = Offset.zero;
    _shift = 0;
    final flight = Flight(
      from: _at,
      to: map.node(goal).at,
      facing: _facing,
      random: _random,
      hills: map.occluders,
      happy: happy ?? _random.nextDouble() < happyFlightChance,
      circles: circles,
    );
    _flight = flight;
    if (flight.facing != _facing) _turn(flight.facing);
  }

  void _fly(double dt) {
    final flight = _flight!;
    flight.update(dt);
    _at = flight.at;
    _facing = flight.facing;
    if (!flight.done) return;
    _flight = null;
    _firstFlying = false;
    _node = _goal!;
    _goal = null;
    _restLeft = _between(restFor);
    if (_greetTo) {
      _greetTo = false;
      _startJoy();
    }
  }

  /// Starts walking to node [goal] along the paths (from where it rests),
  /// [hurry] times its pace (scampering after the ball).
  void walkTo(String goal, {bool pauses = true, double hurry = 1}) {
    // Mid-walk, it sets off afresh from the stretch it's on: back to the
    // node behind it or on to the one ahead, whichever's shorter, not
    // from where this walk began.
    final (start, lead) = travelling ? _restartFrom(goal) : (_node, null);
    _node = start;
    final route = map.route(_node, goal);
    // Mid-walk, it may head back to the node it left.
    if (route == null ||
        route.isEmpty ||
        (route.length < 2 &&
            (!travelling || (map.pathOf(route).first - _at).distance < 0.02))) {
      return;
    }
    _rolling = false;
    _uncurl = null;
    _endGlance();
    // Split the route where it'll stop on the way.
    final legs = <List<String>>[
      [route.first],
    ];
    for (var i = 1; i < route.length; i++) {
      legs.last.add(route[i]);
      final last = i == route.length - 1;
      if (!last && pauses && _random.nextDouble() < pauseChance) {
        legs.add([route[i]]);
      }
    }
    _goal = goal;
    // From where it stands: a little off its node, if it rested short of
    // someone or stepped aside.
    final first = map.pathOf(legs.first);
    if (lead != null && lead.length > 1) {
      first.replaceRange(0, 1, lead);
    } else if ((_at - first.first).distance > 0.02) {
      first.insert(0, _at);
    }
    _route = route;
    _aside = Offset.zero;
    _shift = 0;
    _passing = null;
    _metAhead = null;
    _waited = 0;
    _legs = [
      smooth(first),
      for (final leg in legs.skip(1)) smooth(map.pathOf(leg)),
    ];
    _legEnds = [for (final leg in legs) leg.last];
    _hurry = hurry;
    _pace = _between(paceRange) * hurry;
    _startLeg(0);
    _feel = 1;
    _stepHeight = bounceSlowest;
  }

  /// How high this step bounces, a share of the drawn bounce (1 off foot).
  double get stepBounce => walking ? _stepHeight : 1;

  /// A steady pseudo-random number in 0 to 1 for [n], seeded by this walk.
  double _noise(int n) {
    final x = math.sin(n * 12.9898 + _pace * 7823.3) * 43758.5453;
    return x - x.floorToDouble();
  }

  /// A foot's just come down: pick the next step's bounce ([stepBounce]).
  void _nextStep() {
    _steps++;
    final r =
        bounceRange.$1 + (bounceRange.$2 - bounceRange.$1) * _noise(_steps);
    _feel = bounceKeep * _feel + (1 - bounceKeep) * r;
    final favor = (_noise(-1) * 2 - 1) * footFavor;
    final foot = _frame == 0 ? favor : -favor;
    final slow = (_v / (speed * paceMid)).clamp(bounceSlowest, 1.0);
    _stepHeight = (_feel + foot) * slow;
  }

  void _startLeg(int i) {
    _leg = i;
    _along = 0;
    _length = _lengthOf(_legs[i]);
    _v = 0;
    _sinceStep = 0;
    _turns = null;
  }

  /// Where along [path] (of [length]) it turns round, setting off facing
  /// [facing]: wherever its way ahead is plainly the other way sideways.
  static List<(double, Facing)> turnsAlong(
    List<Offset> path,
    double length,
    Facing facing,
  ) {
    final out = <(double, Facing)>[];
    var f = facing;
    for (var d = 0.0; d < length; d += 1) {
      final here = pointAlong(path, d);
      final ahead = pointAlong(path, math.min(length, d + turnLook)) - here;
      if (ahead.distance == 0 || ahead.dx.abs() < turnShare * ahead.distance) {
        continue;
      }
      final want = ahead.dx > 0 ? Facing.right : Facing.left;
      if (want == f) continue;
      // Not while it's still plainly going the way it faces: it turns
      // where its way bends round, not before.
      final step = pointAlong(path, math.min(length, d + 2)) - here;
      final still = f == Facing.right ? step.dx : -step.dx;
      if (still > turnShare * step.distance) continue;
      out.add((d, want));
      f = want;
    }
    return out;
  }

  void _walk(double dt) {
    if (_rolling) {
      if (_uncurl case final t?) {
        _uncurl = t + dt;
        if (t + dt >= curlTime + peekFor) {
          _rolling = false;
          _uncurl = null;
          _arrive();
        }
        return;
      }
      if (_curled < curlTime) {
        _curled += dt;
        return;
      }
    }
    final legPath = _legs[_leg];
    // Rolling, it never stops to turn round.
    final turns = _turns ??= _rolling
        ? []
        : turnsAlong(legPath, _length, _facing);
    // It stops at the next turn, or the leg's end.
    var stopAt = turns.isEmpty ? _length : turns.first.$1;
    if (_along >= stopAt && turns.isNotEmpty) {
      _turn(turns.removeAt(0).$2);
      return;
    }
    if (_passing case final p? when _gotBy(p)) _passing = null;
    final ahead = _inTheWay(legPath);
    if (ahead == null) {
      _metAhead = null;
      _waited = 0;
    } else {
      final (other, along) = ahead;
      if (!identical(other, _metAhead)) {
        _metAhead = other;
        _waited = 0;
        _waitTarget = _between(waitFor);
        // Coming the other way it steps aside without stopping; standing,
        // now and then too, rather than waiting first.
        final coming =
            other.walking &&
            !other._standing &&
            other.heading.dx * heading.dx + other.heading.dy * heading.dy < 0;
        _eager =
            coming || (other._standing && _random.nextDouble() >= waitChance);
      }
      final gapAt = along - keepGap;
      if (_eager && _along >= gapAt - asideRun) {
        _startPassing(other, legPath, along);
      }
      if (!identical(other, _passing)) {
        if (_along >= gapAt - 0.1) {
          // Stopped short of it.
          final last = _leg == _legs.length - 1;
          if (last &&
              !other.travelling &&
              (other.at - legPath.last).distance < keepGap &&
              (other.at - _at).distance >= restGap) {
            // Someone rests where it's going: it rests here, a little
            // short of them (unless they came down right in front of it,
            // closer than that: then it gets by them as usual).
            _node = _legEnds[_leg];
            _endWalk();
            return;
          }
          if (!other._standing) {
            // Walking on ahead of it: it waits a moment and follows.
            _waitLeft = 0.3;
            return;
          }
          if (_waited < _waitTarget) {
            _waitLeft = _waitTarget - _waited;
            return;
          }
          if (!_startPassing(other, legPath, along) && _waited < maxWait) {
            _waitLeft = 0.5;
            return;
          }
          // No room to get by: it goes on regardless.
          _passing ??= other;
        } else if (gapAt < stopAt) {
          stopAt = gapAt;
        }
      }
    }
    final top = speed * _pace * (_passing == null ? 1 : passPace);
    final left = stopAt - _along;
    // As fast as it can go and still slow down in time to stop.
    // Scampering, it gets going and stops quicker too.
    final a = _rolling ? rollAccel : accelAt(_hurry);
    final stopping = math.sqrt(2 * a * math.max(0, left));
    final cap = _v > top ? math.max(top, _v - a * dt) : top;
    _v = math.max(minSpeed, math.min(cap, math.min(_v + a * dt, stopping)));
    // Slowest as a foot comes down (each half of the cycle's start), quickest
    // between.
    final cycle = (_frame + _sinceStep / stride) / CritterPose.walk.length;
    final surge = _rolling ? 1 : 1 - stepSurge * math.cos(4 * math.pi * cycle);
    final moved = math.min(left, _v * surge * dt);
    _along += moved;
    if (_rolling) {
      _sinceRoll += moved;
      while (_sinceRoll >= rollStride) {
        _sinceRoll -= rollStride;
        _rollFrame = (_rollFrame + 1) % CritterPose.roll.length;
      }
      // It faces the way it's rolling, its ball turned as it was.
      final ahead =
          pointAlong(legPath, math.min(_length, _along + turnLook)) -
          pointAlong(legPath, math.min(_length, _along));
      if (ahead.dx.abs() > turnShare * ahead.distance) {
        final way = ahead.dx > 0 ? Facing.right : Facing.left;
        if (way != _facing) {
          _facing = way;
          _rollFrame =
              (CritterPose.roll.length - _rollFrame) % CritterPose.roll.length;
        }
      }
    } else {
      _sinceStep += moved;
    }
    while (_sinceStep >= stride) {
      _sinceStep -= stride;
      _frame = (_frame + 1) % CritterPose.walk.length;
      if (_frame % (CritterPose.walk.length ~/ 2) == 0) _nextStep();
    }
    // Stepping aside (or back), across its way, as far as there's room.
    final want = _passing == null
        ? 0.0
        : _side * _room(_side, legPath, _along, _along + asideRun);
    final step = asideRate * dt;
    _shift = (want - _shift).abs() <= step
        ? want
        : _shift + step * (want - _shift).sign;
    final base = _along < _length ? pointAlong(legPath, _along) : legPath.last;
    final across = _normalAt(legPath, _along, _length);
    // Never where a hill hides its feet differently from its way's.
    while (_shift != 0 &&
        map.occluders.any(
          (o) => hiddenBy(o, base + across * _shift) != hiddenBy(o, base),
        )) {
      _shift = _shift.abs() <= 0.25 ? 0 : _shift - 0.25 * _shift.sign;
    }
    _aside = across * _shift;
    _at = base + _aside;
    if (_along < _length) return;
    _node = _legEnds[_leg];
    _v = 0;
    if (_leg + 1 < _legs.length) {
      // Off its way still: the next stretch starts from where it stands.
      if (_shift != 0) {
        _legs[_leg + 1] = [_at, ..._legs[_leg + 1]];
        _shift = 0;
        _aside = Offset.zero;
      }
      _startLeg(_leg + 1);
      _pauseLeft = _between(pauseFor);
      return;
    }
    _endWalk();
  }

  /// At the end of its walk: it rests (or looks at the plant it came to
  /// see).
  void _arrive() {
    _goal = null;
    _v = 0;
    _passing = null;
    _metAhead = null;
    _waited = 0;
    _waitLeft = 0;
    _restLeft = _between(restFor);
    if (_greetTo) {
      _greetTo = false;
      _startJoy();
      return;
    }
    if (_jumpTo case final j?) {
      _startBounce(j.onto, j.surface);
      return;
    }
    if (_tuckTo case final start?) {
      _startTuck(start);
      return;
    }
    if (_danceTo case final start?) {
      _startDance(start);
      return;
    }
    if (_grazeTo case final g?) {
      _startGraze(g.plant);
      return;
    }
    if (_visit case final plant?) _lookAt(plant);
  }

  /// Goes to take a bite of the plant whose foot is [plant], on [plot],
  /// from its [side]: walks to its eating spot [node] (`TerrariumMap.
  /// spotNode`), faces the plant and takes a bite ([Graze]; [takeBite]
  /// says when). Walks, never flies. Only from rest, on the ground and not
  /// busy, like [jumpOn], and not if another critter has that spot
  /// ([claimed]). Returns whether it went.
  bool graze(
    Offset plant, {
    required String node,
    required String plot,
    required PlantSide side,
  }) {
    if (travelling ||
        _onAThing ||
        grazing ||
        _flutter != null ||
        _cheer != null ||
        _turnLeft > 0 ||
        _noticeLeft > 0 ||
        _visitLeft > 0 ||
        holding ||
        inviting) {
      return false;
    }
    if (node != _node && (claimed..remove(_node)).contains(node)) return false;
    _endGlance();
    _visit = null;
    _grazeTo = (plant: plant, plot: plot, side: side);
    if (node == _node) {
      _startGraze(plant);
      return true;
    }
    final route = map.route(_node, node);
    if (route == null || route.length < 2) {
      _grazeTo = null;
      return false;
    }
    walkTo(node, pauses: false);
    return true;
  }

  void _startGraze(Offset plant) {
    _visit = null;
    final want = plant.dx < _at.dx ? Facing.left : Facing.right;
    if (want != _facing) _turn(want);
    _graze = Graze();
    idle.putOffSmile();
  }

  /// Whether it's only just left its node on a walk, too near it still to
  /// turn off that walk back to it ([walkTo]).
  bool get _justSetOff =>
      travelling && (_at - map.node(_node).at).distance < 0.05;

  /// Goes for a go on the trampoline whose foot is [onto], its leaf
  /// [surface] art pixels above it: walks to the free path node nearest it
  /// (of [prefer], if one's free), hops on and bounces ([Bounce]), then
  /// hops back off and rests. Only from rest, on the ground and not busy
  /// (cheering, looking at something, held for feeding); [called] over by
  /// the player, it turns off a walk it's on too, [hurry] times its pace
  /// (quicker with a [rush] on, from far off: [_rushTo]). Returns whether
  /// it went.
  bool jumpOn(
    Offset onto,
    double surface, {
    List<String> prefer = const [],
    bool called = false,
    double hurry = 1,
    ({double within, double most})? rush,
  }) {
    if ((travelling && !called) ||
        _justSetOff ||
        _onAThing ||
        flying ||
        _flutter != null ||
        _cheer != null ||
        _turnLeft > 0 ||
        _noticeLeft > 0 ||
        _visitLeft > 0 ||
        holding ||
        inviting) {
      return false;
    }
    if (grazing) return false;
    final taken = claimed..remove(_node);
    final node =
        prefer.where((id) => !taken.contains(id)).firstOrNull ??
        _nearestFreeNode(onto);
    _endGlance();
    _visit = null;
    _jumpTo = (onto: onto, surface: surface);
    if (node == _node && !travelling) {
      _startBounce(onto, surface);
      return true;
    }
    final route = map.route(_node, node);
    if (route == null || (route.length < 2 && !travelling)) {
      _jumpTo = null;
      return false;
    }
    walkTo(node, pauses: false, hurry: _rushTo(node, hurry, rush));
    return true;
  }

  /// Goes for a nap in the bed whose foot is [bed]: walks to the free
  /// path node nearest it (of [prefer], if one's free), faces it and waits
  /// there sleepy to be tucked in ([TuckIn], made by [start] from where it
  /// stands). Only from rest, on the ground and not busy, like [jumpOn].
  /// Returns whether it went.
  bool tuckIn(
    Offset bed,
    TuckIn Function(Offset from) start, {
    List<String> prefer = const [],
    bool called = false,
    double hurry = 1,
    ({double within, double most})? rush,
  }) {
    if ((travelling && !called) ||
        _justSetOff ||
        _onAThing ||
        grazing ||
        flying ||
        _flutter != null ||
        _cheer != null ||
        _turnLeft > 0 ||
        _noticeLeft > 0 ||
        _visitLeft > 0 ||
        holding ||
        inviting) {
      return false;
    }
    final taken = claimed..remove(_node);
    final node =
        prefer.where((id) => !taken.contains(id)).firstOrNull ??
        _nearestFreeNode(bed);
    _endGlance();
    _visit = null;
    _tuckTo = start;
    _bedSide = bed.dx < map.node(node).at.dx ? Facing.left : Facing.right;
    if (node == _node && !travelling) {
      _startTuck(start);
      return true;
    }
    final route = map.route(_node, node);
    if (route == null || (route.length < 2 && !travelling)) {
      _tuckTo = null;
      return false;
    }
    walkTo(node, pauses: false, hurry: _rushTo(node, hurry, rush));
    return true;
  }

  void _startTuck(TuckIn Function(Offset from) start) {
    _tuckTo = null;
    _visit = null;
    final side = _bedSide;
    if (side != null && side != _facing) _turn(side);
    _tuck = start(_at);
    idle.putOffSmile();
  }

  /// Goes to dance by the boombox whose foot is [boombox]: walks to the
  /// free path node nearest it (of [prefer], if one's free), faces it and
  /// dances ([Dance], made by [start] from where it stands and the way it
  /// faces), then rests. It comes at once, [hurry] times its pace: it
  /// turns off a walk it's on and leaves whatever it's looking at or
  /// beaming about, but finishes a flight, a hop or a bite first. Returns
  /// whether it went.
  bool danceBy(
    Offset boombox,
    Dance Function(Offset from, Facing facing) start, {
    List<String> prefer = const [],
    double hurry = 1,
  }) {
    endCheer();
    if (_justSetOff ||
        _onAThing ||
        grazing ||
        flying ||
        _flutter != null ||
        _cheer != null ||
        _turnLeft > 0 ||
        holding ||
        inviting) {
      return false;
    }
    final taken = claimed..remove(_node);
    final node =
        prefer.where((id) => !taken.contains(id)).firstOrNull ??
        _nearestFreeNode(boombox);
    dropEverything();
    _visit = null;
    _danceTo = start;
    _danceSide = boombox.dx < map.node(node).at.dx ? Facing.left : Facing.right;
    if (node == _node && !travelling) {
      _startDance(start);
      return true;
    }
    final route = map.route(_node, node);
    if (route == null || (route.length < 2 && !travelling)) {
      _danceTo = null;
      _danceSide = null;
      return false;
    }
    walkTo(node, pauses: false, hurry: hurry);
    return true;
  }

  void _startDance(Dance Function(Offset from, Facing facing) start) {
    _danceTo = null;
    _visit = null;
    final side = _danceSide ?? _facing;
    if (side != _facing) _turn(side);
    _dance = start(_at, side);
    idle.putOffSmile();
  }

  /// The music stopped: on its way, it stops going; dancing, it stops
  /// where it is (and isn't [takeDanced]).
  void stopDancing() {
    if (_danceTo != null) {
      _danceTo = null;
      _danceSide = null;
    }
    if (_dance case final d?) {
      _danceStopped = true;
      d.stop();
    }
  }

  /// Whether it's just danced a song through ([danceBy]), once.
  bool takeDanced() {
    final was = _danced;
    _danced = false;
    return was;
  }

  bool _danced = false, _danceStopped = false;

  void _startBounce(Offset onto, double surface) {
    _jumpTo = null;
    _visit = null;
    _facing = onto.dx < _at.dx ? Facing.left : Facing.right;
    _bounce = Bounce(
      from: _at,
      onto: onto,
      surface: surface,
      gentle: reduceMotion,
      random: _random,
    );
  }

  static double _lengthOf(List<Offset> points) {
    var d = 0.0;
    for (var i = 1; i < points.length; i++) {
      d += (points[i] - points[i - 1]).distance;
    }
    return d;
  }

  /// The point [distance] along the polyline [points] (clamped to it).
  static Offset pointAlong(List<Offset> points, double distance) {
    var left = distance;
    for (var i = 1; i < points.length; i++) {
      final seg = points[i] - points[i - 1];
      final len = seg.distance;
      if (left <= len && len > 0) return points[i - 1] + seg * (left / len);
      left -= len;
    }
    return points.last;
  }

  /// [points] with its corners rounded (Chaikin's corner cutting, twice):
  /// it still starts and ends where they do.
  static List<Offset> smooth(List<Offset> points, {int passes = 2}) {
    var p = points;
    for (var k = 0; k < passes && p.length > 2; k++) {
      final out = <Offset>[p.first];
      for (var i = 0; i < p.length - 1; i++) {
        final a = p[i], b = p[i + 1];
        if (i > 0) out.add(a + (b - a) * 0.25);
        if (i < p.length - 2) out.add(a + (b - a) * 0.75);
      }
      out.add(p.last);
      p = out;
    }
    return p;
  }
}
