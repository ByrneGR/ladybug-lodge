import 'dart:async' as async;
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flame/components.dart';
import 'package:flame/game.dart';
import 'package:flutter/foundation.dart'
    show ValueNotifier, debugPrint, visibleForTesting;
import 'package:flutter/services.dart' show rootBundle;

import '../content/content.dart';

import '../art/palette.dart';
import '../art/terrarium_art.dart';
import '../world/bounce.dart';
import '../world/build_story.dart';
import '../world/build_visit.dart';
import '../world/move_in.dart';
import '../world/critter_names.dart';
import '../world/critters.dart';
import '../world/debris.dart';
import '../world/egg_warmth.dart';
import '../world/field_book.dart';
import '../world/ball.dart';
import '../world/ball_moves.dart';
import '../world/deliveries.dart';
import '../world/letters.dart';
import '../world/gathering.dart';
import '../world/ladder_trip.dart';
import '../world/litter.dart';
import '../world/long_wait.dart';
import '../world/rake.dart';
import '../world/saw.dart';
import '../world/garden.dart';
import '../world/moss_bed.dart';
import '../world/mist_zones.dart';
import '../world/terraces.dart';
import '../world/grazing.dart';
import '../world/greeting.dart';
import '../world/hide_and_seek.dart';
import '../world/hiding_spots.dart';
import '../world/nursery.dart';
import '../world/wallet.dart';
import '../world/plants.dart';
import '../world/quest_queue.dart';
import '../world/sowing.dart';
import '../world/stats.dart';
import '../world/terrain.dart';
import '../world/terrarium_map.dart';
import '../world/things.dart';
import '../world/away_report.dart';
import '../world/cat_visits.dart';
import '../world/tuck_in.dart';
import '../world/cds.dart';
import '../world/dance.dart';
import '../world/milestones.dart';
import '../sounds.dart';
import 'music_notes.dart';
import '../world/wander.dart';
import 'critter_sprite.dart';
import 'debris_heap.dart';
import 'debris_sprite.dart';
import 'build_show.dart';
import 'carpenter_ant.dart';
import 'ladder.dart';
import 'mover_ant.dart';
import 'depth.dart';
import 'dew_chain.dart';
import 'ball_drop_guide.dart';
import 'ball_aim_marker.dart';
import 'ball_sprite.dart';
import 'bed_covers.dart';
import 'bed_pulse.dart';
import 'nap_effects.dart';
import 'egg_letter.dart';
import 'hunger_bubble.dart';
import 'nectar_guide.dart';
import 'nectar_treat.dart';
import 'foot_shadows.dart';
import 'glow_and_grade.dart';
import 'grown_finale.dart';
import 'first_flight_sparks.dart';
import 'flight_spotlight.dart';
import 'bounce_combo.dart';
import 'found_burst.dart';
import 'misting.dart';
import 'mist_zone_guide.dart';
import 'layers/room_cat.dart';
import 'layers/rope_basket.dart';
import 'shooting_line.dart';
import 'pile_bundle.dart';
import 'celebration_rain.dart';
import 'layers/birds.dart';
import 'layers/roof_bird.dart';
import 'layers/tree_sway.dart';
import 'layers/after_rain.dart';
import 'layers/snowfall.dart';
import 'layers/stars.dart';
import 'layers/cloud_layer.dart';
import 'layers/dust_motes.dart';
import 'layers/light_beams.dart';
import 'layers/sea.dart';
import 'layers/sun_glow.dart';
import 'breeze.dart';
import 'grass.dart';
import 'layers/seed_fluff.dart';
import 'layers/teacup.dart';
import 'lighting.dart';
import 'room_bulbs.dart';
import 'light_pass.dart';
import 'lit_art.dart';
import 'map_debug.dart';
import 'occluders.dart';
import 'offscreen.dart';
import 'palette_index.dart';
import 'pile_glow.dart';
import 'cut_guide.dart';
import 'planting_guide.dart';
import 'terrace_opening.dart';
import 'pixel_fit.dart';
import 'plant_sprite.dart';
import 'rake_marks.dart';
import 'rake_sprite.dart';
import 'scene_light.dart';
import 'scout_visit.dart';
import 'seek_puff.dart';
import 'terrain_ground.dart';
import 'sowing_sprite.dart';
import 'soil_surprise.dart';
import 'sprout_burst.dart';
import 'tap_hint.dart';
import 'sprite_batch.dart';
import 'thing_sprite.dart';
import 'press_hint.dart';
import 'warm_ring.dart';
import 'watering.dart';
import 'window_days.dart';

/// The terrarium scene. World coordinates are art pixels (the background's
/// top-left is 0, 0); the camera scales them up by a whole number of
/// physical pixels ([PixelFit]) so the art stays crisp.
///
/// Layers, back to front ([Depth]): the room, the art, the window's sky
/// (drifting clouds and birds), the depth-sorted ground band (props, plants
/// and critters), then the light: glow and shade, beams and dust.
class TerrariumGame extends FlameGame {
  TerrariumGame({
    this.map = TerrariumMap.planter,
    List<Plant>? plants,
    List<Thing> things = const [],
    List<Critter> critters = startingCritters,
    Nursery? nursery,
    this.random,
    ContentRegistry? content,
    this.now = DateTime.now,
    this.onGardenChanged,
    this.onNurseryChanged,
    this.withLitter = true,
    LitterState litter = LitterState.none,
    Duration ahead = Duration.zero,
    this.playRate = 1,
    this.onClockChanged,
    this.lastOpen,
    this.onOpen,
    this.lastWindowDay,
    this.onWindowDay,
    this.catVisits = const CatVisits(),
    this.onCatVisits,
    this._dayRun,
    this._wallet,
    this.onWalletChanged,
    this.onEarned,
    this._book,
    this.onBookChanged,
    this.onCrossedOff,
    this._deliveries,
    this.onDeliveriesChanged,
    ui.Offset? ball,
    List<String> cds = const [],
    String? cd,
    Map<String, String> terrain = const {},
    this._bounceBest = 0,
  }) : _givenBall = ball,
       _terrain = {...terrain},
       _cdsBought = [...cds],
       _cdIn = cd,
       _givenThings = things,
       _ahead = ahead,
       _savedAhead = ahead,
       _givenPlants = plants,
       _givenLitter = litter,
       _givenCritters = critters,
       _givenNursery = nursery,
       _givenContent = content;

  final ContentRegistry? _givenContent;

  /// The bank ([Wallet]): what the jar's care has earned, to spend in the
  /// shop. Null for a jar with no money (the stress test's, most tests'):
  /// nothing pays and nothing costs.
  Wallet? get wallet => _wallet;
  Wallet? _wallet;

  /// Called with the bank whenever it changes, to save it.
  final void Function(Wallet wallet)? onWalletChanged;

  /// Called when something pays ([Earning]), with what and where in the
  /// jar (art pixels), for the screen to show.
  /// [dew] is how much it paid.
  void Function(Earning earning, int dew, ui.Offset at)? onEarned;

  /// Called when a drop of nectar is picked into the jar ([pickNectar]),
  /// with where it was (art pixels), for the screen to show.
  void Function(ui.Offset at)? onNectarPicked;

  /// Pays [earning] into the bank, if the jar has one: [dew], if given,
  /// else its own amount.
  void _earn(Earning earning, ui.Offset at, {int? dew}) {
    final w = _wallet;
    if (w == null) return;
    final amount = dew ?? earning.dew;
    _wallet = w.earned(amount);
    onWalletChanged?.call(_wallet!);
    onEarned?.call(earning, amount, at);
  }

  /// Pays a collected milestone's [dew] into the bank ([Earning.milestone]),
  /// floating up from [at] (art pixels). Nothing for a jar with no bank.
  void rewardMilestone(int dew, ui.Offset at) =>
      _earn(Earning.milestone, at, dew: dew);

  /// The field book ([FieldBook]): each kind of plant and bug, crossed off
  /// the first time one is grown all the way up. Null for a jar with no
  /// book (the stress test's, most tests').
  FieldBook? get book => _book;
  FieldBook? _book;

  /// Called with the book whenever a page is crossed off, to save it.
  final void Function(FieldBook book)? onBookChanged;

  /// Called when a page is crossed off as the player watches (a plant
  /// drawn reaching its last stage, a bug hatching or growing up a
  /// stage), for the screen's
  /// moment. Not for pages crossed off quietly at load.
  void Function(BookPage page)? onCrossedOff;

  /// Crosses [page] off the book, if the jar has one and it isn't
  /// already: saved, and the screen hears of it unless [quietly].
  void _crossOff(BookPage page, {bool quietly = false}) {
    final b = _book;
    if (b == null || b.has(page.id)) return;
    _book = b.crossOff(page.id, calendarTime);
    onBookChanged?.call(_book!);
    if (!quietly) onCrossedOff?.call(page);
  }

  /// Whether the screen will show the welcome-back summary
  /// ([welcomeBack]): if so, what the plants grew while away waits for it
  /// to close ([endWelcomeBack]) to play. Set before the jar loads.
  bool holdsWelcome = false;

  /// What happened while the jar was closed and what's waiting
  /// ([AwayReport]), made as it opens, if it's worth showing: none for a
  /// jar with no bank (which can't tell when it was last open), a first
  /// jar or a short absence.
  AwayReport? get welcomeBack => _welcomeBack;
  AwayReport? _welcomeBack;

  /// Whether the plants' reveal is waiting on the summary.
  bool _revealHeld = false;

  /// The welcome-back summary has closed: what grew while away plays.
  void endWelcomeBack() {
    _welcomeBack = null;
    if (!_revealHeld) return;
    _revealHeld = false;
    _reveal(gardenTime);
  }

  /// What's on its way into the summary while the jar loads.
  final _away = <AwayLine>[];

  /// Whether the bank holds [price] (always, for a jar with no money).
  bool canAfford(int? price) => _wallet?.canAfford(price ?? 0) ?? true;

  /// Takes [price] from the bank; false (and nothing taken) if it's short.
  /// Free for a jar with no money.
  bool _spend(int? price) {
    final w = _wallet;
    if (w == null || price == null || price == 0) return true;
    final left = w.spent(price);
    if (left == null) return false;
    _wallet = left;
    onWalletChanged?.call(left);
    return true;
  }

  /// The things the jar was given (the saved garden's).
  final List<Thing> _givenThings;

  /// The litter as saved ([LitterState]).
  final LitterState _givenLitter;

  /// The garden as it is now, to save ([onGardenChanged]): the plants,
  /// the things and the litter.
  Garden get gardenNow => Garden(
    plants,
    things: [for (final t in thingSprites) t.thing],
    litter: withLitter ? litter.state : LitterState.none,
    ball: ball?.at,
    cds: [..._cdsBought],
    cd: _cdIn,
    terrain: {..._terrain},
    bounceBest: _bounceBest,
  );

  /// Lays the litter due by now ([Litter.drift], on the calendar): off the
  /// patches of what's planted and the props. Each new piece drops in if
  /// [animate] (and not with Reduce Motion), and the garden is saved.
  void _drift({required bool animate}) {
    if (!withLitter || litter.next.isAfter(calendarTime)) return;
    final landed = litter.drift(keepOff: _keepOff());
    if (landed.isNotEmpty) {
      _syncDebris();
      if (animate) {
        _fallIn([for (final d in landed) d.id]);
        // It rides in on a gust from the window, rustling the moss.
        if (!reduceMotion && breeze.front == null) breeze.gust();
        onDrift?.call(landed.length);
      }
    }
    _litterSaved = litter.changes;
    onGardenChanged?.call(gardenNow);
  }

  /// Called as a drift falls in while the jar's open, with how many
  /// pieces it brought.
  void Function(int pieces)? onDrift;

  /// Calls the next drift in within [after] if the moss is bare and it
  /// was due later (on the calendar): the first jar's "tidy up" step
  /// (`docs/onboarding-plan.md`) has a breeze blow a few leaves in as it
  /// comes up, rather than waiting minutes for one. Whether it did.
  bool breezeSoon([Duration after = const Duration(seconds: 3)]) {
    if (!isLoaded || !withLitter || litter.pieces.isNotEmpty) return false;
    return litter.driftBy(calendarTime.add(after));
  }

  /// Where litter mustn't land: on what's planted's patches, or a prop.
  bool Function(ui.Offset) _keepOff() {
    final taken = [
      for (final id in takenPlots) ?map.bed.plotOrNull(id)?.patch.inflate(2),
    ];
    return (p) =>
        taken.any((r) => r.contains(p)) ||
        map.occluders.any((o) => o.contains(p));
  }

  // --- the mister ---

  /// The mist in the air and the bottle under the finger.
  late final MistCloud mistCloud;

  /// Whether the mister is out: a finger down sprays ([mistStart]).
  bool get misting => _misting;
  bool _misting = false;

  /// Whether any plant could be misted: one grown that makes nectar.
  bool get anyToMist =>
      isLoaded && plantSprites.any((s) => s.plant.canMist(s.type, gardenTime));

  /// Whether any grown plant wants misting: it isn't misted, so it makes
  /// no nectar.
  bool get anyWantsMisting =>
      isLoaded &&
      plantSprites.any((s) => s.plant.wantsMisting(s.type, gardenTime));

  /// A squeeze of the mister's trigger while the finger's down (the
  /// screen plays its "psst" and a light tap), counting from 0 each press.
  void Function(int puff)? onMistPuff;

  /// A plant misted: [refreshed] if it was misted already (its window
  /// starts over), else it starts making nectar.
  void Function(PlantSprite plant, {required bool refreshed, int link})?
  onMisted;

  /// Takes the mister out, if anything's grown to mist. Whether it did.
  bool startMisting() {
    if (!anyToMist) return false;
    _misting = true;
    return true;
  }

  /// Puts the mister away.
  void stopMisting() {
    mistEnd();
    _misting = false;
    mistFill.clear();
  }

  /// A zone of a plant's filled with mist: [filled] of its [count] are
  /// (the screen plays a plink and a light tap).
  void Function(PlantSprite plant, int filled, int count)? onMistZone;

  /// The mist passed over a plant still growing, which takes none yet.
  void Function(PlantSprite plant)? onMistGrowing;

  /// The mist zones of a grown [type], canvas pixels ([MistZones.of]).
  List<ui.Offset> mistZones(PlantType type) => _mistZones[type.id] ?? const [];
  final _mistZones = <String, List<ui.Offset>>{};

  /// Each mist zone's section of a grown [type] as a mask the size of its
  /// canvas, [MistZones.maskPad] wider each way ([MistZones.sectionMasks]),
  /// which `PlantSprite` lights its halo through.
  List<ui.Image> mistSections(PlantType type) =>
      _mistSections[type.id] ?? const [];
  final _mistSections = <String, List<ui.Image>>{};

  /// Where zone [zone] of [plant] is in the jar, art pixels.
  ui.Offset mistZoneAt(PlantSprite plant, int zone) =>
      plant.foot - plant.type.foot + mistZones(plant.type)[zone];

  /// Whether [plant] shows its mist zones: grown, and not glowing with
  /// dew (its glow lasts while the jar's open, till its misting wears off,
  /// [_dryDew]; then it wants mist again).
  bool wantsMistZones(PlantSprite plant) =>
      !plant.dewy &&
      mistZones(plant.type).isNotEmpty &&
      plant.plant.canMist(plant.type, gardenTime);

  /// Where the finger is while it sprays, art pixels, and where it was the
  /// frame before.
  ui.Offset? _mistAt, _mistWas;

  /// How far each grown plant's mist zones are filled while the mister's
  /// out, by plot ([MistFill]); a plant's goes once it glows.
  final mistFill = <String, MistFill>{};

  /// The plants still growing the mist passed over this press, by plot
  /// (each said once a press, [onMistGrowing]).
  final _mistGrowing = <String>{};

  /// Seconds since the press began, and how many squeezes so far.
  double _mistTime = 0;
  int _puffs = 0;

  /// The finger touches the jar at [screenPoint] with the mister out: it
  /// squeezes at once, and keeps squeezing while it's down.
  void mistStart(ui.Offset screenPoint) {
    final f = fit;
    if (!_misting || f == null) return;
    _mistAt = _mistWas = f.toArt(screenPoint);
    _mistGrowing.clear();
    _mistTime = 0;
    _puffs = 0;
    mistCloud.finger = _mistAt;
    _squeeze();
  }

  /// The finger moves on to [screenPoint], spraying as it goes.
  void mistMove(ui.Offset screenPoint) {
    final f = fit;
    if (_mistAt == null || f == null) return;
    _mistAt = f.toArt(screenPoint);
    mistCloud.finger = _mistAt;
  }

  /// The finger lifts: the spraying stops.
  void mistEnd() {
    _mistAt = _mistWas = null;
    mistCloud.finger = null;
  }

  /// Whether the finger's down with the mister.
  bool get spraying => _mistAt != null;

  void _squeeze() {
    mistCloud.puff(still: reduceMotion);
    onMistPuff?.call(_puffs++);
  }

  /// While the finger's down: squeezes every [Mister.puffEvery], and the
  /// mist settles on each plant near the finger ([sprayOn]).
  void _updateMisting(double dt) {
    final at = _mistAt;
    if (at == null) return;
    _mistTime += dt;
    if (_mistTime >= _puffs * Mister.puffEvery) _squeeze();
    final was = _mistWas ?? at;
    _mistWas = at;
    final dx = at.dx - was.dx;
    sprayOn(at + Mister.target, dt, way: dx.abs() < 0.2 ? 0 : dx.sign);
  }

  /// The plants mist settling at [at] (art pixels; [Mister.target] over
  /// the finger) reaches: those whose painted pixels come within
  /// [Mister.reach] of it.
  List<PlantSprite> mistReaches(ui.Offset at) => [
    for (final s in plantSprites)
      if (!s.plant.isSeed && _distanceTo(_drawnRect(s), at) <= Mister.reach) s,
  ];

  /// Where [s]'s painted pixels are now, art pixels.
  ui.Rect _drawnRect(PlantSprite s) =>
      (_stageBounds[s.type.id]?[s.stage] ?? ui.Offset.zero & s.type.size).shift(
        s.foot - s.type.foot,
      );

  static double _distanceTo(ui.Rect r, ui.Offset p) {
    final dx = math.max(0.0, math.max(r.left - p.dx, p.dx - r.right));
    final dy = math.max(0.0, math.max(r.top - p.dy, p.dy - r.bottom));
    return math.sqrt(dx * dx + dy * dy);
  }

  /// [dt] seconds of mist settling at [at] going [way]: each plant
  /// it reaches glistens and sways ([PlantSprite.mistOver]; droplets only
  /// on a grown one); on one grown that isn't glowing, the section of it
  /// it settles in fills ([MistZones.sectionOf], [MistFill]), and once all
  /// are it's misted ([mist]).
  void sprayOn(ui.Offset at, double dt, {double way = 0}) {
    final now = gardenTime;
    for (final s in mistReaches(at)) {
      final grown = s.plant.canMist(s.type, now);
      s.mistOver(dt, way: way, spots: grown ? mistSpots(s.type) : const []);
      if (!grown) {
        if (_mistGrowing.add(s.plant.plot)) onMistGrowing?.call(s);
        continue;
      }
      if (!wantsMistZones(s)) continue;
      final zones = mistZones(s.type);
      final fill = mistFill.putIfAbsent(
        s.plant.plot,
        () => MistFill(zones.length),
      );
      final zone = MistZones.sectionOf(zones, at - (s.foot - s.type.foot));
      if (fill.soak(zone, dt)) {
        s.sectionMisted(zone);
        mistZoneGuide.filled(s, zone);
        onMistZone?.call(s, fill.filled.length, fill.count);
      }
      if (fill.done) mist(s);
    }
  }

  /// Mists [sprite]'s plant just now (it must be `Plant.canMist`): it
  /// makes nectar for `Plant.mistTime` from now (misting it again only
  /// starts that over), critters near it turn to look, it pays if it
  /// wasn't misted, and the garden is saved.
  void mist(PlantSprite sprite) {
    final now = gardenTime;
    final refreshed = sprite.plant.isMisted(now);
    sprite.becomes(sprite.plant.misted(sprite.type, now));
    mistFill.remove(sprite.plant.plot);
    mistZoneGuide.burst(sprite);
    final link = _linkDewChain(sprite);
    for (final c in critterSprites) {
      if ((c.at - sprite.foot).distance <= Wander.noticeRange / 2) {
        c.wander.notice(sprite.foot);
      }
    }
    onGardenChanged?.call(gardenNow);
    if (!refreshed) _earn(Earning.misted, topOf(sprite));
    onMisted?.call(sprite, refreshed: refreshed, link: link);
  }

  /// The plants of the dew chain going now ([DewChain]), oldest first:
  /// each still glowing with dew.
  final _dewChain = <PlantSprite>[];

  /// The plants of the dew chain going now, oldest first, each still
  /// glowing.
  List<PlantSprite> get dewChain {
    _dewChain.removeWhere((s) => !s.dewBright || !s.isMounted);
    return List.unmodifiable(_dewChain);
  }

  /// How long the dew chain going now is: the plants in it still glowing.
  int get dewChainLength {
    _dewChain.removeWhere((s) => !s.dewBright || !s.isMounted);
    return _dewChain.length;
  }

  /// [sprite] was just misted: it joins the dew chain (one already in it
  /// moves to its end), glows as its link, and with others still glowing a
  /// bolt of dew lightning strikes it from the last one misted
  /// ([DewLightning]), the glow ripples
  /// back through the rest and a chain [DewChain.cheerAt] long has the
  /// nearest bugs cheer. Returns its link (1 alone).
  int _linkDewChain(PlantSprite sprite) {
    _dewChain
      ..remove(sprite)
      ..removeWhere((s) => !s.dewBright || !s.isMounted)
      ..add(sprite);
    final link = _dewChain.length;
    sprite.glowWithDew(link: link);
    if (link < 2) return link;
    final last = _dewChain[link - 2];
    dewLightning.strike(last, sprite, link: link);
    // The last one flares as the bolt leaves it, the rest in turn back
    // along the chain once it's struck, each bolt surging as they do.
    last.chainFlare(0);
    for (var k = link - 3; k >= 0; k--) {
      _dewChain[k].chainFlare(
        DewLightning.strikeTime + DewChain.rippleStagger * (link - 2 - k),
      );
    }
    if (link == DewChain.cheerAt) {
      final near = [...critterSprites]
        ..sort(
          (a, b) => (a.at - sprite.foot).distance.compareTo(
            (b.at - sprite.foot).distance,
          ),
        );
      for (final c in near.take(DewChain.cheerers)) {
        c.tap(sprite.foot);
      }
    }
    return link;
  }

  // --- the shears ---

  /// The shears ([Saw]): while they're out ([trimming]), a finger sawing
  /// back and forth across a whole dried piece's cut line saws it off.
  final saw = Saw();

  /// Whether the shears are out: a drag saws ([sawStart]).
  bool get trimming => _trimming;
  bool _trimming = false;

  /// Whether any plant has a whole dried piece to saw off.
  bool get anyToTrim =>
      isLoaded && plantSprites.any((s) => s.toTrim.isNotEmpty);

  /// How many whole dried pieces there are to saw off: the count on the
  /// Shears, after v1's.
  int get piecesToTrim =>
      isLoaded ? plantSprites.fold(0, (sum, s) => sum + s.toTrim.length) : 0;

  /// Takes the shears out, if there's anything to trim. Whether it did.
  bool startTrimming() {
    if (!anyToTrim) return false;
    _trimming = true;
    return true;
  }

  /// Puts the shears away.
  void stopTrimming() {
    _trimming = false;
    _sawAt = null;
  }

  /// Every whole dried piece's cut line, in art pixels.
  List<CutLine> get cutLines => [
    for (final s in plantSprites)
      if (s.type.overgrowth case final over?)
        for (final p in s.toTrim)
          (
            plot: s.plant.plot,
            piece: p,
            from: s.foot - s.type.foot + over.pieces[p].from,
            to: s.foot - s.type.foot + over.pieces[p].to,
          ),
  ];

  /// Where the finger was last, sawing.
  ui.Offset? _sawAt;

  /// The finger touches the jar at [screenPoint] with the shears out.
  void sawStart(ui.Offset screenPoint) {
    final f = fit;
    if (!_trimming || f == null) return;
    _sawAt = f.toArt(screenPoint);
  }

  /// The finger saws on to [screenPoint]: every line it crossed takes a
  /// stroke (its piece shakes, a few specks fly), and any sawn through
  /// is cut ([_snip]). What it did ([SawStep]).
  SawStep sawMove(ui.Offset screenPoint) {
    final f = fit, from = _sawAt;
    if (!_trimming || f == null || from == null) {
      return (cuts: const <CutLine>[], strokes: 0);
    }
    final to = f.toArt(screenPoint);
    if ((to - from).distance < Saw.leastMove) {
      return (cuts: const <CutLine>[], strokes: 0);
    }
    _sawAt = to;
    final lines = cutLines;
    saw.keepOnly(lines);
    final step = saw.move(from, to, _clockSeconds, lines);
    for (final line in lines) {
      if (saw.strokedAt(line) != _clockSeconds) continue;
      plantOnPlot(line.plot)?.shake(line.piece, saw.sideOf(line));
      cutGuide.dust(
        (line.from + line.to) / 2,
        saw.sideOf(line),
        random ?? math.Random(),
      );
    }
    for (final line in step.cuts) {
      final s = plantOnPlot(line.plot);
      if (s != null) _snip(s, line.piece);
    }
    return step;
  }

  /// The finger lifts off the shears.
  void sawEnd() => _sawAt = null;

  /// Whether a tap at [screenPoint] lands near a cut line.
  bool nearCut(ui.Offset screenPoint) {
    final f = fit;
    if (!_trimming || f == null) return false;
    return Saw.near(f.toArt(screenPoint), cutLines);
  }

  /// The shears' cut lines, drawn while they're out.
  late final CutGuide cutGuide;

  /// The mist zones of the plants wanting mist, drawn while the mister's
  /// out.
  late final MistZoneGuide mistZoneGuide;

  /// The dew chain's lightning between its plants ([DewChain]).
  late final DewLightning dewLightning;

  /// How far in front of a plant's foot a piece sawn off it lands, in art
  /// pixels: clear of its soil patch.
  static const clipFront = 12.0;

  /// Called when a piece is sawn off [plant]: the screen's haptic and
  /// note ([tidy]: it was the plant's last).
  void Function(PlantSprite plant, {required bool tidy})? onSnipped;

  /// Saws piece [piece] off [sprite] (`Overgrowing.trimmed`), after v1's:
  /// the piece itself flutters down from where it was onto the moss in
  /// front ([Litter.clip], its look of its kind's clipping debris, for
  /// the rake; just there with Reduce Motion; with no room, it drops and
  /// fades, [PlantSprite.snip]), critters nearby turn to look, it pays
  /// ([Earning.trimmed]) and the garden is saved.
  void _snip(PlantSprite sprite, int piece) {
    final over = sprite.type.overgrowth;
    if (over == null) return;
    final at = gardenTime;
    final plant = sprite.plant;
    if (!plant.toTrim(sprite.type, at).contains(piece)) {
      // Drawn whole but not yet, by the garden's clock: it waits.
      return;
    }
    final trimmed = plant.trimmed(sprite.type, piece, at);
    final topLeft = sprite.foot - sprite.type.foot;
    final cut = topLeft + over.pieces[piece].middle;
    final kind = content.debrisKind(over.clipping);
    final was = kind != null && piece < kind.from.length
        ? topLeft + kind.from[piece]
        : cut;
    final landed = withLitter && kind != null
        ? litter.clip(
            over.clipping,
            piece,
            ui.Offset(was.dx, sprite.foot.dy + clipFront),
            keepOff: _keepOff(),
          )
        : null;
    // The piece itself falls as its clipping; with nowhere to land it
    // drops and fades.
    sprite.snip(piece, trimmed, animate: !reduceMotion && landed == null);
    if (landed != null) {
      _syncDebris();
      if (!reduceMotion) {
        debrisSprites[landed.id]
          ?..onLanded = _debrisLanded
          ..fallIn(from: was);
      }
    }
    if (withLitter) _litterSaved = litter.changes;
    for (final c in critterSprites) {
      c.wander.notice(sprite.foot);
    }
    _earn(Earning.trimmed, cut);
    onGardenChanged?.call(gardenNow);
    final tidy = sprite.toTrim.isEmpty;
    if (!anyToTrim) _trimming = false;
    onSnipped?.call(sprite, tidy: tidy);
  }

  /// Shows each plant's overgrowth at [at] (`Overgrowing.overgrowthAt`).
  void _showOvergrowth(DateTime at) {
    for (final s in plantSprites) {
      s.showOvergrowth(s.plant.overgrowthAt(s.type, at));
    }
  }

  /// [Litter.changes] as last saved, to save again once the rake moves it.
  int? _litterSaved;

  /// Saves the garden if the rake has moved or swept the litter, once it's
  /// still (not on every frame of a pull).
  void _saveLitterIfMoved() {
    if (!withLitter || rake.finger != null || rake.sliding) return;
    if (litter.changes == _litterSaved) return;
    _litterSaved = litter.changes;
    onGardenChanged?.call(gardenNow);
  }

  /// Whether litter drifts onto the moss for the rake ([litter]): not in
  /// the stress test's jars.
  final bool withLitter;

  /// The debris on the moss. Set at load; it drifts in now and then
  /// ([Litter.drift]), unless not [withLitter].
  late final Litter litter;

  /// The rake ([Rake]): it pulls the debris on the moss while it's out
  /// ([raking]) and the finger is down, and what it flicked slides on
  /// after. Set at load.
  late final Rake rake;

  /// Whether the rake is out: a drag on the moss rakes ([rakeStart]).
  bool get raking => _raking;
  bool _raking = false;

  /// Whether there's any debris on the moss to rake.
  bool get anyToRake => isLoaded && litter.pieces.isNotEmpty;

  /// Takes the rake out, if there's anything to rake. Whether it did.
  bool startRaking() {
    if (!anyToRake) return false;
    _raking = true;
    return true;
  }

  /// Puts the rake away; what it flicked still slides to a stop.
  void stopRaking() {
    if (!isLoaded) return;
    rake.release();
    _raking = false;
  }

  /// The finger touches the moss at [screenPoint] with the rake out.
  void rakeStart(ui.Offset screenPoint) {
    final f = fit;
    if (!_raking || f == null) return;
    _drawShootLine();
    rake.start(f.toArt(screenPoint), _clockSeconds);
  }

  /// The finger pulls the rake to [screenPoint]: what it did ([RakeStep]).
  RakeStep rakeMove(ui.Offset screenPoint) {
    final f = fit;
    if (!_raking || f == null) return RakeStep.none;
    final before = rake.head;
    final step = _raked(rake.move(f.toArt(screenPoint), _clockSeconds));
    final after = rake.head;
    if (!reduceMotion && before != null && after != null) {
      final way = rake.way;
      final d = after - before;
      final went = d.dx * way.dx + d.dy * way.dy;
      if (went > 0 && rake.combs(after)) {
        rakeFlecks.kick(
          after,
          way,
          went,
          rake.speed,
          direction: rake.direction,
          colors: specksAt(after) ?? RakeFlecks.colors,
        );
      }
    }
    return step;
  }

  /// The finger lifts: a quick pull flicks what the rake holds on.
  void rakeEnd() {
    if (_raking) rake.release();
  }

  /// Called when the rake has pulled all the litter into one pile, which
  /// glows ([pileGlow]): the screen's haptic and hint.
  void Function()? onPiled;

  /// Called when the glowing pile is swept off: the screen's haptic, and
  /// the rake put away.
  void Function()? onPileSwept;

  /// Called when the litter's all in one pile but behind the shooting
  /// line ([Litter.shootLine]), so it can't be flung yet: the screen's
  /// hint says to pull it past ([ShootingLine]).
  void Function()? onPileBehindLine;

  /// The line a pile must be pulled past to fling at the basket.
  late final ShootingLine shootingLine;

  /// Sets the litter's shooting line: the front wall's ([Litter.frontLine]),
  /// or none with Reduce Motion, where no basket comes to aim at.
  void _drawShootLine() =>
      litter.shootLine = reduceMotion ? null : Litter.frontLine;

  /// Whether the whole litter lay in one pile behind the shooting line at
  /// the last look.
  bool _behindLine = false;

  /// The glow round the litter once it's all in one pile.
  late final PileGlow pileGlow;

  /// Whether the litter was in one pile at the last look.
  bool _piled = false;

  /// Shows what [step] moved. A pile swept off flies off the jar
  /// ([_sweptPile]).
  RakeStep _raked(RakeStep step) {
    if (step.swept.isNotEmpty) _sweptPile(step.swept, step.way!);
    if (litter.changes != _litterSeen) _syncDebris();
    return step;
  }

  /// The glowing pile [pieces] was swept off the moss its [way]: each
  /// piece whooshes off the jar one just after another
  /// ([DebrisSprite.sweepOff]), or, flung up, out the window at the
  /// basket, they go as one bundle ([PileBundle], [flungPile]); the glow
  /// bursts, the view thumps, critters near cheer, it pays
  /// ([Earning.raked]) and the garden is saved. With Reduce Motion the
  /// pieces are just gone.
  void _sweptPile(List<Debris> pieces, ui.Offset way) {
    final mid = Litter.pileMiddle(pieces);
    final gate = reduceMotion ? null : DebrisSprite.windowGate(mid, way);
    if (gate != null) {
      // Out the window, at the basket: the pile goes as one bundle.
      final riders = [for (final d in pieces) ?debrisSprites.remove(d.id)];
      world.add(
        flungPile = PileBundle(
          from: mid,
          gate: gate,
          pieces: riders,
          basket: basket,
        ),
      );
    }
    for (final (i, d) in pieces.indexed) {
      final sprite = debrisSprites.remove(d.id);
      if (sprite == null) continue;
      if (reduceMotion) {
        sprite.removeFromParent();
      } else {
        sprite.sweepOff(way, n: i, of: pieces.length, delay: i * sweepStagger);
      }
    }
    pileGlow
      ..at = null
      ..burst(mid);
    _piled = false;
    if (!reduceMotion) basket.flung();
    thump(pixels: 3);
    for (final c in critterSprites) {
      if ((c.at - mid).distance <= Wander.noticeRange) c.tap(mid);
    }
    _earn(Earning.raked, mid);
    mossTidied = true;
    _litterSaved = litter.changes;
    onGardenChanged?.call(gardenNow);
    onPileSwept?.call();
  }

  /// The pile last flung out the window as one bundle, while it flies
  /// (or its sparks fade).
  PileBundle? flungPile;

  /// Called when the flung pile drops into the basket
  /// ([basketHit]): the screen's haptic, note and exp.
  void Function()? onBasketHit;

  /// Called as each firework over the basket bursts after a hit: the
  /// screen's haptic pop.
  void Function()? onBasketFirework;

  /// Called as the basket pops down to the next leaf toss level's size:
  /// the screen's haptic.
  void Function()? onBasketPop;

  /// The confetti raining over the planter after the last hit.
  CelebrationRain? celebration;

  /// How many fireworks have burst since the hit; at [cheerAgainAt] the
  /// critters cheer toward the window again.
  int _fireworksPopped = 0;
  static const cheerAgainAt = 3;

  void _basketFirework() {
    _fireworksPopped++;
    if (_fireworksPopped == cheerAgainAt) {
      for (final c in critterSprites) {
        c.tap(basket.mouth);
      }
    }
    onBasketFirework?.call();
  }

  /// The flung pile dropped into the basket at [at] ([big]: as
  /// one bundle, the big moment): the view thumps, critters cheer toward
  /// it, it pays ([Earning.basket], on top of the rake's), its leaf toss
  /// level's cleared ([Litter.clearToss], saved at once) and the screen
  /// gives its exp ([onBasketHit]).
  void basketHit(ui.Offset at, {bool big = false}) {
    thump(pixels: big ? 4 : 2);
    if (big) {
      _fireworksPopped = 0;
      world.add(
        celebration = CelebrationRain(seed: ambientRandom(31).nextInt(1 << 20)),
      );
    }
    for (final c in critterSprites) {
      c.tap(at);
    }
    litter.clearToss();
    onGardenChanged?.call(gardenNow);
    _earn(Earning.basket, at);
    onBasketHit?.call();
  }

  /// How far apart a swept pile's pieces set off, in seconds.
  static const sweepStagger = 0.035;

  /// The pile as the rake gathers it, piece by piece.
  final gathering = Gathering();

  /// Called when pieces join the forming pile, with how many it holds
  /// now: the screen's haptic, firmer as it grows.
  void Function(int inPile)? onPileGrew;

  /// Has [pileGlow] follow the pile as it gathers ([gathering]): it shows
  /// from two pieces together and grows with each that joins (each hops
  /// and flashes, [DebrisSprite.joinPile], and the glow springs bigger,
  /// [PileGlow.gulp]), while the pieces still loose glow to be brought to
  /// it ([DebrisSprite.beckoning]). The whole litter in one pile flares
  /// ([onPiled]).
  void _glowPile() {
    final pieces = litter.pieces.toList();
    final joined = gathering.update(pieces);
    final pile = litter.ready;
    final behind = pile == null && litter.pile != null;
    final members = gathering.members;
    pileGlow
      ..whole = pile != null
      ..share = pieces.isEmpty ? 0 : members.length / pieces.length
      ..at = pile != null
          ? Litter.pileMiddle(pile)
          : gathering.middleOf(pieces);
    for (final id in joined) {
      debrisSprites[id]?.joinPile();
    }
    if (joined.isNotEmpty) {
      pileGlow.gulp();
      onPileGrew?.call(members.length);
    }
    for (final MapEntry(key: id, value: sprite) in debrisSprites.entries) {
      sprite
        ..reduceMotion = reduceMotion
        ..beckoning =
            pile == null && gathering.forming && !members.contains(id);
    }
    shootingLine.showing = behind;
    if (behind && !_behindLine) onPileBehindLine?.call();
    if (pile != null && !_piled) {
      if (_behindLine) shootingLine.crossed();
      _wholePile(pile);
    }
    _behindLine = behind;
    if (pile == null && _piled) {
      for (final sprite in debrisSprites.values) {
        sprite.readyDown();
      }
      basket.leave();
    }
    _piled = pile != null;
  }

  /// The whole litter just came together in one [pile], ready to fling
  /// off, and it's plainly a big moment, not just a few pieces together:
  /// the glow turns gold and bursts ([PileGlow.flare]), the pieces leap
  /// in a wave left to right and then bounce, glowing gold, till it's
  /// flung ([DebrisSprite.readyUp], [readyWave] apart), the view thumps,
  /// critters nearby turn to look, and the screen's haptic and hint
  /// ([onPiled]).
  void _wholePile(List<Debris> pile) {
    pileGlow.flare();
    final inOrder = [...pile]..sort((a, b) => a.at.dx.compareTo(b.at.dx));
    for (final (i, d) in inOrder.indexed) {
      debrisSprites[d.id]?.readyUp(delay: i * readyWave);
    }
    thump();
    final mid = Litter.pileMiddle(pile);
    for (final c in critterSprites) {
      c.wander.notice(mid);
    }
    if (!reduceMotion) basket.arrive(level: litter.tossLevel);
    onPiled?.call();
  }

  /// How far apart the whole pile's pieces leap, in seconds.
  static const readyWave = 0.06;

  /// Each piece of debris on the moss's sprite, by its id.
  final debrisSprites = <int, DebrisSprite>{};

  /// Every kind of plant and critter (`assets/content/`): the one given,
  /// or read from the app's assets at load.
  late final ContentRegistry content;

  final TerrariumMap map;

  /// The plants the jar was given (the saved garden), or null for a first
  /// jar ([Garden.starting]).
  final List<Plant>? _givenPlants;

  /// The plants in the jar now, each on its plot of the moss bed
  /// ([TerrariumMap.bed]) at the stage it's grown to: the garden it was
  /// given, settled onto the bed at load ([Garden.settled]; a first jar, or
  /// a garden none of whose plants fit, is [Garden.starting]). Empty
  /// before load.
  List<Plant> get plants => [for (final s in plantSprites) s.plant];

  /// The wall clock, for the plants' growth (tests move it on).
  final DateTime Function() now;

  /// Called with the garden whenever it changes: once it's settled at load
  /// (so a first jar's planting time is kept), and when a plant grows.
  final void Function(Garden garden)? onGardenChanged;

  /// Debug: how far the jar's clock has been moved ahead ([skipAhead]).
  Duration get skipped => _skipped;
  Duration _skipped = Duration.zero;

  /// The calendar's time: [now], plus any time [skipped]. Days run by it
  /// (the litter, its midnights), so playing fast never brings more chores.
  DateTime get calendarTime => now().add(_skipped);

  /// The time the plants and critters grow by: [calendarTime], plus what
  /// playing has run it [ahead].
  DateTime get gardenTime => calendarTime.add(_ahead);

  /// How far playing has run the garden's clock ahead of the calendar
  /// ([playRate]); saved, so it never runs back at the next load.
  Duration get ahead => _ahead;
  Duration _ahead;
  Duration _savedAhead;

  /// How fast the garden's clock runs while the jar is open: 1 is real
  /// time; at 6, a minute's play grows what six minutes away would. Away,
  /// it runs at 1. What a watering or a feeding grows is the same at any
  /// rate: only the waits shorten.
  double playRate;

  /// Called with [ahead] as it moves on, at each grow check, to save.
  final void Function(Duration ahead)? onClockChanged;

  /// When the jar was last open (wall-clock time, saved by [onOpen]), or
  /// null if it never has been: the welcome-back summary counts the time
  /// away from it ([welcomeBack]).
  final DateTime? lastOpen;

  /// Called with the time now as the jar opens and every [openEvery] of
  /// real time while it's open, to save as the next [lastOpen].
  final void Function(DateTime at)? onOpen;

  /// When the room's cat comes, as saved, and called as that changes, to
  /// save it ([RoomCat]).
  final CatVisits catVisits;
  final void Function(CatVisits visits)? onCatVisits;

  /// How often [onOpen] is called while the jar is open (real time; a long
  /// frame, as after the app was in the background, counts at most a
  /// second).
  static const openEvery = Duration(seconds: 20);
  double _sinceOpen = 0;

  void _tickOpen(double dt) {
    _sinceOpen += math.min(dt, 1.0);
    if (_sinceOpen < openEvery.inMicroseconds / 1e6) return;
    _sinceOpen = 0;
    onOpen?.call(now().toUtc());
  }

  /// The longest frame the garden's clock counts, so a stall (or a frame
  /// after the app comes back) never jumps it.
  static const clockFrameMost = 0.25;

  /// Runs the garden's clock [dt] of play on, at [playRate].
  void _runClock(double dt) {
    if (playRate <= 1) return;
    final extra = math.min(dt, clockFrameMost) * (playRate - 1);
    _ahead += Duration(microseconds: (extra * 1e6).round());
  }

  /// Debug: moves the jar's clock on by [by] (an hour a tap of the clock
  /// button), and grows the plants to it.
  Future<void> skipAhead(Duration by) {
    _skipped += by;
    return grow();
  }

  /// How often the open jar checks whether its plants have grown.
  static const growCheckEvery = 1.0;

  /// Whether each frame relights the scene ([relight]). Tests of what the
  /// jar does, not how it's lit, turn it off (`test/flutter_test_config.dart`):
  /// lighting is most of a frame's cost there, and they step thousands.
  @visibleForTesting
  static bool relightEachFrame = true;
  double _sinceGrowCheck = 0;

  /// The open jar's last check on its plants ([grow]): done once any
  /// growth's shadows are redrawn.
  Future<void> growing = Future.value();

  /// Where each of [plants] stands, in order: its plot's foot. Set at load,
  /// and anew when something's planted.
  List<ui.Offset> plantFeet = const [];

  /// The critters in the jar, each standing on a path node: the nursery's
  /// (the first on [firstNode], any more on the map's other nodes in
  /// turn, an egg only on an open terrace) if the jar was given one,
  /// else the ones it was given. Set at load.
  List<Critter> get critters => _critters ?? _givenCritters;
  List<Critter>? _critters;
  final List<Critter> _givenCritters;

  /// The critters being raised (the saved nursery), or null for a jar with
  /// no raising (the stress test's, most tests'): its critters are then
  /// the ones given, with no belly.
  final Nursery? _givenNursery;

  /// Each of [critterSprites]' nursling (its belly and growth), in order;
  /// null for a critter that isn't being raised.
  List<Nursling?> get nurslings => List.unmodifiable(_nurslings);
  final _nurslings = <Nursling?>[];

  /// Called with the nursery whenever it changes: once at load, when a
  /// critter is fed, and when one grows.
  final void Function(Nursery nursery)? onNurseryChanged;

  /// The nursery now, or null if the jar has none.
  Nursery? get nursery =>
      _givenNursery == null ? null : Nursery([for (final n in _nurslings) ?n]);

  /// Where critters' choices come from (seeded in tests).
  final math.Random? random;

  /// Where an ambient layer's chances come from (the breeze): its own, so it never shifts the critters' choices. Seeded
  /// by [seed] when [random] is (in tests), else not.
  math.Random ambientRandom(int seed) =>
      random == null ? math.Random() : math.Random(seed);

  /// Who lives in a jar given no nursery (the stress test, most tests): a
  /// ladybug on the path by the first plant.
  static const startingCritters = [Critter('ladybug', node: 'middleWest')];

  /// Where a nursery's first critter starts (a first jar's egg): the middle
  /// of the front terrace, the one open from the start.
  static const firstNode = 'lowLane';

  /// The light: the day's through the window ([windowDay]), the room's
  /// blended from one day's into the next's as it dissolves (by night's,
  /// [Lighting.night]) in [lightSteps] steps, the same object within a step
  /// so the shader relights only as it steps.
  Lighting get lighting {
    final shown = windowDay;
    final from = WindowDays.lightingOf(shown.from, bulbs);
    final to = WindowDays.lightingOf(shown.to, bulbs);
    if (shown.from == shown.to || from.sameRoom(to)) {
      return WindowDays.lightingOf(shown.shown, bulbs);
    }
    final step = (shown.share * lightSteps).round();
    if (step <= 0) return from;
    if (step >= lightSteps) return to;
    final key = (shown.from, shown.to, step, bulbs);
    if (key != _blendKey) {
      _blendKey = key;
      _blend = Lighting.lerp(from, to, step / lightSteps);
    }
    return _blend!;
  }

  /// How many steps the room's light takes from one day's to the next's.
  static const lightSteps = 40;

  (int, int, int, RoomBulbs)? _blendKey;
  Lighting? _blend;

  /// The day through the window, and how far it's dissolved into the next
  /// ([WindowDays.at]: by the calendar, cut with Reduce Motion). Set each
  /// frame.
  DayShown windowDay = const DayShown(0, 0, 1);

  /// What the room's bulbs are set to tonight, or were last night: a new
  /// mood each time a night comes in, never the last one again.
  late RoomBulbs bulbs =
      RoomBulbs.values[_bulbRandom.nextInt(RoomBulbs.values.length)];
  late final _bulbRandom = ambientRandom(41);
  bool _bulbsOn = false;

  void _setBulbs() {
    final night = WindowDays.all.indexOf(WindowDays.night);
    final on = windowDay.from == night || windowDay.to == night;
    if (on && !_bulbsOn) {
      final others = [
        for (final b in RoomBulbs.values)
          if (b != bulbs) b,
      ];
      bulbs = others[_bulbRandom.nextInt(others.length)];
    }
    _bulbsOn = on;
  }

  void _turnDay() {
    final run = _dayRun ??= DayRun.start(
      calendarTime,
      last: _dayIndexOf(lastWindowDay),
      random: ambientRandom(37),
    );
    windowDay = WindowDays.at(
      calendarTime,
      run,
      cut: reduceMotion,
      shift: _dayShift,
      shiftedAt: _dayShiftedAt,
    );
    _setBulbs();
    final name = WindowDays.all[windowDay.to].name;
    if (name != _toldDay) {
      _toldDay = name;
      onWindowDay?.call(name);
    }
  }

  static int? _dayIndexOf(String? name) {
    final i = WindowDays.all.indexWhere((d) => d.name == name);
    return i < 0 ? null : i;
  }

  /// The run of days through the window: picked as the jar opens, unless
  /// given (tests), and again by [freshWindowDay].
  DayRun? _dayRun;

  /// The name of the window's day when the jar was last open (saved by
  /// [onWindowDay]), so it opens on another.
  final String? lastWindowDay;

  /// Called with the window's day's name each time it turns to a new one,
  /// to save as the next [lastWindowDay].
  final void Function(String name)? onWindowDay;

  String? _toldDay;

  /// The jar's come back from the background: the window starts a new run
  /// on a random day, not the one it was showing, at once.
  void freshWindowDay() {
    _dayRun = DayRun.start(
      calendarTime,
      last: _dayIndexOf(_toldDay ?? lastWindowDay),
      random: ambientRandom(37),
    );
    _dayShift = 0;
    _dayShiftedAt = null;
    if (isLoaded) _turnDay();
  }

  /// Debug: days the window's been stepped on ([nextWindowDay]), and when
  /// it last was, so the new day dissolves in.
  int _dayShift = 0;
  DateTime? _dayShiftedAt;

  /// Debug (the sun button): the window turns to its next day now.
  void nextWindowDay() {
    _dayShift++;
    _dayShiftedAt = calendarTime;
    _turnDay();
  }

  /// Snow falling in the window's view, on a snowy day.
  late final Snowfall snowfall;

  /// Drips, glints and a kite in the window's view, on the rainbow day.
  late final AfterRain afterRain;

  /// Stars twinkling in the window's view, on a starry night.
  late final StarTwinkle stars;

  /// Set from the widget (MediaQuery) before layout.
  double devicePixelRatio = 1;

  /// Reduce Motion: the light holds still, the dust, clouds and water don't
  /// drift, and no birds fly.
  bool reduceMotion = false;

  /// A debug build in the iOS Simulator, which draws on the Mac's CPU: it
  /// can't keep up with the phone's frame rate, so it would run flat out
  /// (and loud). With this on it draws [devFrameRate] frames a second
  /// instead. Each frame looks the same, the motion is just less smooth.
  /// Never set in a release build or on a phone (`isDebugInIosSimulator`).
  bool get devSimulator => _devSimulator;
  bool _devSimulator = false;
  set devSimulator(bool on) {
    if (on == _devSimulator) return;
    _devSimulator = on;
    if (isLoaded) _applyDevTicker();
  }

  /// Frames a second with [devSimulator].
  static const devFrameRate = 20.0;

  async.Timer? _devTicker;

  PixelFit? fit;
  late final LitArt litArt;

  /// The clouds drifting in the window's sky.
  late final CloudLayer clouds;

  /// Far birds now and then crossing the window.
  late final BirdLayer birds;

  /// The near trees through the window leaning with the breeze.
  late final TreeSway treeSway;

  /// The robin now and then landing on a near roof.
  late final RoofBird roofBird;

  /// The basket the raked pile is flung at
  /// (`docs/rope-basket-plan.md`).
  late final RopeBasket basket;

  /// The cat that comes to nap on the window frame, in the room.
  late final RoomCat roomCat;

  /// What moves on the sea through the window: foam lapping the shore,
  /// sun glints and now and then a sailboat.
  late final SeaLayer sea;

  /// The lighthouse's lamp, flashing as its light turns.
  late final LighthouseLamp lamp;

  LightBeams? _beams;
  LightBeams get beams => _beams!;

  /// The sunbeams as the light shader sees them now (none before load).
  List<BeamLight> get beamLights => _beams?.lights ?? const [];

  /// The breeze through the window: gusts across the moss and the tree's
  /// leaf shadows in the light.
  Breeze? _breeze;
  Breeze get breeze => _breeze!;

  /// The breeze as the light shader sees it now (still before load).
  BreezeLight get breezeLight => _breeze?.light ?? BreezeLight.still;

  final occluderSprites = <OccluderSprite>[];
  final plantSprites = <PlantSprite>[];

  /// The things standing on plots ([ThingSprite]: the trampoline).
  final thingSprites = <ThingSprite>[];

  /// The carpenter ants in the jar, a pair to a thing being built
  /// ([BuildVisit]).
  final carpenterAnts = <CarpenterAnt>[];

  /// The carpenter ants moving light things in ([_sendMovers]): each
  /// move and the thing it brings.
  final moveIns = <({MoveIn move, ThingSprite thing})>[];

  /// The ants on them.
  final movers = <MoverAnt>[];

  /// A thing the carpenter ants are moving in, still on its way, or null.
  ThingSprite? get beingDelivered =>
      thingSprites.where((t) => t.arriving).firstOrNull;

  /// The ladder the carpenter ants climb in and out by, while they're
  /// here.
  LadderSprite? ladder;

  /// The build stories playing ([BuildShow]), one a thing being built
  /// whose kind has one.
  final buildShows = <BuildShow>[];
  final soilPatches = <SoilPatchSprite>[];
  final critterSprites = <CritterSprite>[];

  /// The grass along the walls and the rim, swaying in the breeze
  /// ([GrassTuft]).
  late final grassTufts = [for (final t in Tuft.place(map)) GrassTuft(t)];

  /// The cup of tea on the sill, steaming ([Teacup]).
  late final Teacup teacup;

  /// Seeds' fluff drifting in at the window ([SeedFluff]).
  late final SeedFluff seedFluff;
  final critterShadows = <CritterShadow>[];
  final hungerBubbles = <HungerBubble>[];

  static final crisp = ui.Paint()
    ..filterQuality = ui.FilterQuality.none
    ..isAntiAlias = false;

  @override
  ui.Color backgroundColor() => Palette.wood0;

  @override
  Future<void> onLoad() async {
    content = _givenContent ?? await ContentRegistry.load(rootBundle);
    final opened = gardenTime;
    final garden = _ownBeds(_settle(opened));
    // Each at the stage the player last saw: what it grew since plays once
    // the jar is open ([_reveal]).
    final plants = garden.plants;
    plantFeet = [for (final p in plants) map.bed.footOf(p.plot)];
    final art = await images.load(TerrariumArt.artFile);
    final normal = await images.load(TerrariumArt.normalFile);
    final ramps = await images.load(TerrariumArt.rampsFile);
    // The plants' shadows on the ground are drawn into the art's own
    // contact shadows, so the moss under them steps darker on its ramps.
    final ground = await images.load(TerrariumArt.occlusionFile);
    _groundWidth = ground.width;
    _ground = await rgbaOf(ground);
    final artRgba = await rgbaOf(art);
    final artIndex = PaletteIndex.indices(artRgba);
    // The Terrain tool's ground, laid over the moss as saved.
    _terrainGround = await _loadTerrain(artIndex, await rgbaOf(normal));
    var index = await PaletteIndex.fromPixels(artIndex, art.width, art.height);
    var groundNormal = normal;
    if (_terrainGround case final t? when _terrain.isNotEmpty) {
      index.dispose();
      index = await t.imageOf(t.index(_terrainAt));
      groundNormal = await t.imageOf(t.normal(_terrainAt));
      _ground = t.occlusion(_terrainAt);
      _terrainLaid = true;
    }
    final occlusion = await footShadowsOver(_ground, _groundWidth, [
      for (var i = 0; i < plants.length; i++)
        if (!plants[i].isSeed)
          (
            content.plant(plants[i].type).shadowAt(plants[i].stage),
            plantFeet[i],
          ),
    ]);
    final depth = await images.load(TerrariumArt.depthFile);
    for (final map in [normal, ground, depth]) {
      if (map.width != art.width || map.height != art.height) {
        throw StateError('the art\'s maps must be its own size');
      }
    }
    final room = await images.load(TerrariumArt.roomFile);
    final program = _program = await _loadProgram();
    camera.viewfinder.anchor = Anchor.topLeft;
    camera.postProcess = GlowAndGrade(this);
    _applyFit();

    world.add(
      SpriteComponent(
        sprite: Sprite(room),
        position: Vector2(
          TerrariumArt.roomOrigin.dx,
          TerrariumArt.roomOrigin.dy,
        ),
        paint: crisp,
        priority: Depth.room,
      ),
    );
    world.add(
      litArt = LitArt(
        albedo: art,
        index: index,
        normal: groundNormal,
        ramps: ramps,
        occlusion: occlusion,
        depth: depth,
        program: program,
      ),
    );
    final sky = await images.load(TerrariumArt.skyFile);
    final dissolve = await Dissolve.of(await images.load(Dissolve.file));
    final artClouds = await images.load(TerrariumArt.cloudsFile);
    final views = [
      for (final d in WindowDays.all)
        d.viewFile == null ? null : await images.load(d.viewFile!),
    ];
    final crowns = await images.load(TreeSway.crownsFile);
    _turnDay();
    world.addAll([
      WindowView(views: views, dissolve: dissolve),
      stars = StarTwinkle(random: ambientRandom(23)),
      clouds = CloudLayer(
        clouds: artClouds,
        sky: sky,
        days: [
          for (final d in WindowDays.all)
            d.cloudsFile == null ? artClouds : await images.load(d.cloudsFile!),
        ],
        dissolve: dissolve,
      ),
      birds = BirdLayer(sky: sky, random: random),
      treeSway = await TreeSway.load(
        crowns: crowns,
        views: views,
        art: await images.load(TerrariumArt.artFile),
        dissolve: dissolve,
      ),
      roofBird = RoofBird(random: ambientRandom(67)),
      basket = RopeBasket(random: ambientRandom(29))
        ..onFirework = _basketFirework
        ..onPop = () => onBasketPop?.call(),
      snowfall = Snowfall(random: ambientRandom(17)),
      afterRain = AfterRain(random: ambientRandom(19)),
      roomCat = RoomCat(
        sheet: await images.load(RoomCat.file),
        moves: await images.load(RoomCat.movesFile),
        visits: catVisits,
        onVisits: onCatVisits,
        random: ambientRandom(61),
      ),
      teacup = Teacup(random: ambientRandom(43)),
    ]);
    final seaMask = await images.load(TerrariumArt.seaFile);
    final seaBytes = (await seaMask.toByteData(
      format: ui.ImageByteFormat.rawRgba,
    ))!.buffer.asUint8List();
    world.addAll([
      sea = SeaLayer(
        sea: seaMask,
        sky: sky,
        cells: seaCellsOf(seaBytes, seaMask.width),
        fine: seaCellsOf(seaBytes, seaMask.width, c: 1),
        random: ambientRandom(13),
      ),
      lamp = LighthouseLamp(sea: seaMask, sky: sky),
    ]);

    final rgba = artRgba;
    for (final o in map.occluders) {
      final cut = OccluderCut.of(
        o,
        rgba,
        art.width,
        art.height,
        mossOnly: false,
      );
      final sprite = OccluderSprite(
        o,
        await cut.toImage(),
        position: Vector2(cut.left.toDouble(), cut.top.toDouble()),
        source: () => litArt.image,
      );
      occluderSprites.add(sprite);
    }
    world.addAll(occluderSprites);

    _spriteRamps = await images.load(LightPass.spriteRampsFile);
    // Back to front by foot, so where neighbors on one hill tie in depth,
    // the one in front draws over the other.
    for (var i = 0; i < plants.length; i++) {
      final plant = plants[i];
      final type = content.plant(plant.type);
      final sprite = PlantSprite(
        plant: plant,
        type: type,
        foot: plantFeet[i],
        slot: (await _plantBatch(type)).add(),
        bitten: plant.bittenAt(type, opened),
      );
      plantSprites.add(sprite);
      final patch = SoilPatchSprite(
        plant: sprite,
        slot: (await _patchBatch(type)).add(),
      );
      soilPatches.add(patch);
    }
    final order = [for (var i = 0; i < plants.length; i++) i]
      ..sort((a, b) => plantFeet[a].dy.compareTo(plantFeet[b].dy));
    world.addAll([for (final i in order) soilPatches[i]]);
    world.addAll([for (final i in order) plantSprites[i]]);
    for (final t in garden.things) {
      await _addThing(t, animate: false, arrive: false);
    }
    _closePools();
    world.addAll([
      for (final s in plantSprites)
        if (s.plant.isSeed) SowingSprite(s),
    ]);
    litter = Litter(
      now: () => calendarTime,
      saved: withLitter ? _givenLitter : LitterState.none,
      // Its own, so its drifts don't shift the critters' choices; seeded
      // when they are.
      random: random == null ? null : math.Random(2),
    );
    rake = Rake(
      litter,
      combs: (p) =>
          MossEdges.contains(p) && !map.occluders.any((o) => o.contains(p)),
      sandAt: (p) => terrainKindAt(p)?.id == 'sand',
    );
    debrisShadows = DebrisShadows(
      litter,
      (id) => content.debrisKind(id)?.size.width,
      shiftOf: (id) => debrisSprites[id]?.shift ?? ui.Offset.zero,
      shareOf: (id) => debrisSprites[id]?.shadowShare ?? 1,
    );
    rakeFurrows = RakeFurrows(rake, () => _clockSeconds);
    world.addAll([
      RakeSprite(),
      rakeFlecks = RakeFlecks(random: random),
      pileGlow = PileGlow(),
      shootingLine = ShootingLine(),
      BallAimMarker(),
      cutGuide = CutGuide(),
      mistZoneGuide = MistZoneGuide(),
      dewLightning = DewLightning(random: ambientRandom(41)),
      mistCloud = MistCloud(random: ambientRandom(31)),
    ]);
    if (withLitter) {
      for (final kind in content.debris) {
        await _debrisBatch(kind);
      }
    }
    _syncDebris();
    final lying = litter.pieces.length;
    _drift(animate: false);
    if (litter.pieces.length > lying) _away.add(AwayReport.litter);
    // What's already lying together at load is the pile, without a pop.
    gathering.update(litter.pieces);
    _litterSaved = litter.changes;
    // A kind already seen grown (a save from before the book) is crossed
    // off quietly; one that grew up while away is crossed off as it's
    // drawn reaching it ([plantGrew]).
    for (final s in plantSprites) {
      if (!s.plant.isSeed && s.plant.stage >= s.type.stages.length - 1) {
        _crossOff(BookPage.plant(s.type), quietly: true);
      }
    }
    dampen(opened);
    _showOvergrowth(opened);
    _away.addAll(_grewAway(opened));
    onGardenChanged?.call(gardenNow);

    if (_givenNursery case final given?) {
      final settled = given.settled(
        (id) => content.critters.where((c) => c.id == id).firstOrNull,
      );
      // The first on the starting node, any more on the map's other nodes;
      // an egg only on an open terrace ([eggMayRestOn]).
      final nodes = [
        firstNode,
        for (final n in map.nodes)
          if (n.id != firstNode) n.id,
      ];
      final used = <String>{};
      String nodeFor(bool egg) {
        final free = nodes.where((n) => !used.contains(n));
        final node =
            (egg ? free.where((n) => eggMayRestOn(map.node(n))) : free)
                .firstOrNull ??
            (egg ? nodes.where((n) => eggMayRestOn(map.node(n))) : nodes)
                .firstOrNull ??
            nodes.first;
        used.add(node);
        return node;
      }

      // While the jar was closed, a bug with a trampoline kept having goes
      // on it (`Nursling.playedAway`), if it was out of its egg.
      // Only from when it was built, if it's built yet.
      final placed = garden.things
          .map((t) => (t, content.thing(t.kind)))
          .where((p) => p.$2?.bounces ?? false)
          .firstOrNull;
      ThingKind? thing;
      DateTime? ready;
      if (placed case (final t, final k?)) {
        thing = k;
        ready = t.readyAt(k);
      }
      // And napped in its own bed, the same way.
      (Thing, ThingKind?)? bedOf(int i) => garden.things
          .map((t) => (t, content.thing(t.kind)))
          .where((p) => (p.$2?.isBed ?? false) && p.$1.owner == i)
          .firstOrNull;
      DateTime? since(Nursling n, DateTime? ready) {
        if (ready != null && !ready.isBefore(opened)) return null;
        return ready != null && ready.isAfter(n.checkedAt)
            ? ready
            : n.checkedAt;
      }

      final played = <String>[], napped = <String>[];
      Nursling away(Nursling n, int i) {
        final type = content.critter(n.kind);
        if (n.isEggIn(type)) return n;
        final name = n.name ?? type.name;
        if (thing != null) {
          if (since(n, ready) case final from?) {
            final before = n.stats.of(thing.fills);
            n = n.playedAway(from, opened, thing.fills, thing.rest);
            if (n.stats.of(thing.fills) > before) played.add(name);
          }
        }
        if (bedOf(i) case (final t, final k?)) {
          if (since(n, t.readyAt(k)) case final from?) {
            final before = n.stats.of(k.fills);
            n = n.nappedAway(from, opened, k.fills, k.rest);
            if (n.stats.of(k.fills) > before) napped.add(name);
          }
        }
        return n;
      }

      // Not brought up to [opened] yet: what each ate while the jar was
      // closed has to count toward its growing first ([_grazeAway]).
      final raised = [
        for (final (i, n) in settled.critters.indexed) away(n, i),
      ];
      if (played.isNotEmpty && thing != null) {
        _away.add(AwayReport.played(played, thing.name));
      }
      if (napped.isNotEmpty) _away.add(AwayReport.napped(napped));
      // A stage already reached (a save from before the book, or from
      // before its pages a stage) is crossed off quietly.
      for (final n in raised) {
        final type = content.critter(n.kind);
        for (var s = type.firstAfterEgg; s <= n.stage; s++) {
          _crossOff(BookPage.bug(type, type.stages[s]), quietly: true);
        }
      }
      _critters = [
        for (final n in raised)
          Critter(
            n.kind,
            node: nodeFor(n.isEggIn(content.critter(n.kind))),
            stage: content.critter(n.kind).stages[n.stage].name,
          ),
      ];
      // A bug out of its egg from before names is given one.
      for (final (i, n) in raised.indexed) {
        final type = content.critter(n.kind);
        if (n.name != null || n.isEggIn(type)) continue;
        raised[i] = n.named(
          suggestName(type, taken: _takenNames(raised), random: _nameRandom),
        );
      }
      _nurslings.addAll(raised);
    } else {
      _nurslings.addAll([for (final _ in critters) null]);
    }
    for (final critter in critters) {
      final type = content.critter(critter.type);
      critterSprites.add(
        CritterSprite(
          critter: critter,
          type: type,
          map: walkMap,
          slot: (await _critterBatch(critter.stageOf(type))).add(),
          plants: plantFeet,
          random: random,
        ),
      );
    }
    // They know each other, to keep their distance and glance at each
    // other.
    final wanders = [for (final c in critterSprites) c.wander];
    for (final w in wanders) {
      w.others = wanders;
    }
    world.addAll(critterSprites);
    // Critters' shadows move with them: they're added to the art's contact
    // shadows as they go ([LitArt.relight]).
    critterShadows.addAll([
      for (final sprite in critterSprites) CritterShadow(critter: sprite),
    ]);
    world.addAll(critterShadows);
    hungerBubbles.addAll([
      for (final (i, sprite) in critterSprites.indexed)
        if (_nurslings[i] != null) HungerBubble(critter: sprite),
    ]);
    world.addAll(hungerBubbles);
    world.addAll([
      for (final (i, sprite) in critterSprites.indexed)
        if (_nurslings[i] != null && sprite.egg != null)
          WarmRing(critter: sprite),
    ]);
    eggLetters.addAll([
      for (final (i, sprite) in critterSprites.indexed)
        if (_nurslings[i]?.letter != null) EggLetter(critter: sprite),
    ]);
    world.addAll(eggLetters);
    if (_givenBall case final at?) _addBall(Ball(at));
    world.addAll([
      for (final (i, sprite) in critterSprites.indexed)
        if (_nurslings[i] != null) NectarTreat(critter: sprite),
    ]);
    _grazeAway(opened);
    // A bug ready to grow up while the jar was closed waits for a tap.
    for (var i = 0; i < _nurslings.length; i++) {
      _nurslings[i] = _nurslings[i]?.checked(opened);
    }
    if (nursery case final n?) onNurseryChanged?.call(n);
    _readyCritters(opened);
    await _scout(opening: true);
    _welcomeBack = _report(lastOpen, opened);
    _revealHeld = holdsWelcome && _welcomeBack != null;
    if (!_revealHeld) _reveal(opened);
    if (lastOpen case final last?) greetAfter(now().toUtc().difference(last));
    roomCat.open(
      away: lastOpen == null ? null : now().toUtc().difference(lastOpen!),
    );
    onOpen?.call(now().toUtc());

    world.add(WateringGuide());
    world.add(_nectarGuide = NectarGuide());
    world.add(TapHint());
    world.add(bounceCombo);
    world.addAll([
      SunGlow(),
      _beams = LightBeams(),
      _breeze = Breeze(random: ambientRandom(12)),
      DustMotes(),
      seedFluff = SeedFluff(random: ambientRandom(13)),
    ]);
    world.addAll(grassTufts);
    _bareTufts();
    _applyDevTicker();
  }

  ui.FragmentProgram? _program;
  late final ui.Image _spriteRamps;

  /// Every kind of sprite's batch ([SpriteBatch]), by kind: everything of
  /// one kind is lit in one pass.
  final batches = <String, SpriteBatch>{};

  Future<SpriteBatch> _batch(
    String key,
    Future<SpriteSheet> Function() sheet,
  ) async => batches[key] ??= SpriteBatch(
    await sheet(),
    ramps: _spriteRamps,
    program: _program,
  );

  /// A kind of debris's looks, then a row of them mirrored, side by side
  /// ([DebrisKind.cellOf]).
  Future<SpriteBatch> _debrisBatch(DebrisKind kind) =>
      _batch('debris:${kind.id}', () async {
        final colors = await images.load(kind.sheet);
        return SpriteSheet(
          colors: colors,
          index: await PaletteIndex.of(colors),
          normal: await images.load(kind.normal),
          occlusion: await images.load(kind.occlusion),
          haze: await images.load(kind.haze),
          cell: kind.size,
          columns: kind.looks,
        );
      });

  /// Gives each piece of debris on the moss a sprite where it lies, and
  /// takes away those of pieces that are gone. A kind with no manifest
  /// isn't drawn.
  void _syncDebris() {
    _litterSeen = litter.changes;
    final pieces = {for (final d in litter.pieces) d.id: d};
    final moved = <int>{};
    for (final id in debrisSprites.keys.toList()) {
      final piece = pieces[id];
      if (piece == null) {
        debrisSprites.remove(id)!.removeFromParent();
      } else if (piece.at != debrisSprites[id]!.debris.at) {
        debrisSprites[id]!.moveTo(piece);
        moved.add(id);
      }
    }
    final added = <int>[];
    for (final d in pieces.values) {
      if (debrisSprites.containsKey(d.id)) continue;
      final kind = content.debrisKind(d.kind);
      final batch = kind == null ? null : batches['debris:${kind.id}'];
      if (kind == null || batch == null) continue;
      final sprite = DebrisSprite(debris: d, kind: kind, slot: batch.add());
      debrisSprites[d.id] = sprite;
      world.add(sprite);
      added.add(d.id);
    }
    _heapDebris(moved, added);
  }

  /// The debris's ids bottom first: the order the pieces came to rest in,
  /// so what the rake moves lands on top of what it's pulled onto
  /// ([DebrisHeap]).
  final heapOrder = <int>[];

  /// Heaps the debris up where it lies on each other ([DebrisHeap]): the
  /// pieces just [moved] go on top (in the order they were), then those
  /// just [added]. Each climbs to its height, or is there at once with
  /// Reduce Motion or when it's only just been laid.
  void _heapDebris(Set<int> moved, List<int> added) {
    final kept = [
      for (final id in heapOrder)
        if (debrisSprites.containsKey(id)) id,
    ];
    heapOrder
      ..clear()
      ..addAll(kept.where((id) => !moved.contains(id)))
      ..addAll(kept.where(moved.contains))
      ..addAll(added);
    final heap = DebrisHeap.of([
      for (final id in heapOrder) (id, debrisSprites[id]!.debris.at),
    ]);
    for (final id in heapOrder) {
      debrisSprites[id]!.heapAt(
        heap.lifts[id]!,
        heap.rows[id]!,
        now: reduceMotion || added.contains(id),
      );
    }
  }

  /// How far apart pieces appearing together start falling in
  /// ([_fallIn]), in seconds: one after another, not all at once.
  static const fallStagger = (0.4, 1.1);

  /// The pieces [ids] just appeared on the moss while the jar's open: each
  /// falls in ([DebrisSprite.fallIn]), staggered by [fallStagger] in a
  /// shuffled order, and the critters nearby turn to look where it lands
  /// (the first of them to land in their sight). Not with Reduce Motion:
  /// then they're just there.
  void _fallIn(Iterable<int> ids) {
    if (reduceMotion) return;
    final rand = random ?? math.Random();
    final order = ids.toList()..shuffle(rand);
    var delay = 0.0;
    for (final id in order) {
      final sprite = debrisSprites[id];
      if (sprite == null) continue;
      sprite
        ..onLanded = _debrisLanded
        ..fallIn(delay: delay);
      delay +=
          fallStagger.$1 +
          (fallStagger.$2 - fallStagger.$1) * rand.nextDouble();
    }
  }

  void _debrisLanded(ui.Offset at) {
    for (final c in critterSprites) {
      c.wander.notice(at);
    }
  }

  /// Lays a drift that's come due ([_drift]), falling in, then shows the
  /// debris as it lies now, if anything moved it.
  void _updateLitter(double dt) {
    _drawShootLine();
    _drift(animate: true);
    _raked(rake.update(dt));
    if (litter.changes != _litterSeen) _syncDebris();
    _glowPile();
    rake.fluff(_clockSeconds);
    _dragPile(dt);
    _saveLitterIfMoved();
  }

  /// The debris's shadows on the moss, drawn into the art's contact
  /// shadows ([LitArt.relight]).
  late final DebrisShadows debrisShadows;

  /// The rake's furrows in the moss, drawn into the contact shadows.
  late final RakeFurrows rakeFurrows;

  /// The moss the rake's tines kick up.
  late final RakeFlecks rakeFlecks;

  /// How far (art pixels) the heap the rake carries lags behind its head
  /// as it pulls ([pileLagMost] at [pileLagSpeed] with a full heap), so it
  /// feels heavy; it catches up when the rake slows. None with Reduce
  /// Motion.
  double pileLag = 0;

  static const pileLagMost = 4.0, pileLagSpeed = 120.0, pileLagFull = 4;

  /// How fast the rake's head moves its way, art pixels a second,
  /// smoothed over frames (it slows to nothing when the finger stops).
  double _headSpeed = 0;
  ui.Offset? _lastHead;

  void _dragPile(double dt) {
    final head = rake.head;
    final last = _lastHead;
    _lastHead = head;
    final way = rake.way;
    if (head != null && last != null && dt > 0) {
      final d = head - last;
      final v = (d.dx * way.dx + d.dy * way.dy) / dt;
      _headSpeed += (v - _headSpeed) * math.min(1.0, dt * 12);
    } else {
      _headSpeed = 0;
    }
    final held = rake.held;
    final target = reduceMotion || head == null
        ? 0.0
        : pileLagMost *
              math.min(held.length, pileLagFull) /
              pileLagFull *
              (_headSpeed / pileLagSpeed).clamp(0.0, 1.0);
    pileLag += (target - pileLag) * math.min(1.0, dt * 10);
    if (reduceMotion || (pileLag - target).abs() < 0.01) pileLag = target;
    final shift = -way * pileLag;
    for (final MapEntry(key: id, value: sprite) in debrisSprites.entries) {
      sprite.shift = held.contains(id) ? shift : ui.Offset.zero;
    }
  }

  /// The scene's seconds, for things that change over time.
  double get seconds => _clockSeconds;

  /// [Litter.changes] when the debris's sprites were last synced.
  int _litterSeen = -1;

  /// A plant kind's looks (its stages, then grown and bitten:
  /// [PlantType.looks]), side by side, a row for each color it comes in
  /// ([PlantType.cellOf]): each row past the first is the painted row
  /// with that color's tones swapped in ([recolored]). The maps are the
  /// same for every color.
  Future<SpriteBatch> _plantBatch(PlantType type) => _batch(
    'plant:${type.id}',
    () async {
      final looks = type.looks;
      final cell = type.size;
      // Its looks, then each color's, wrapped onto rows no wider than
      // [sheetWidth], so a kind drawn in many frames still fits a texture.
      final columns = math.max(
        1,
        math.min(looks.length, sheetWidth ~/ cell.width),
      );
      final colorCount = type.colors.length;
      ui.Rect rectOf(int n) => _gridOrigin(n, columns, cell) & cell;
      Future<ui.Image> grid(String Function(PlantStage) file) async => _grid(
        [for (final s in looks) (await images.load(file(s)), null)],
        columns,
        cell,
      );
      // Each color's sheet holds the same look at cell color × looks + l.
      ui.Image everyColor(List<ui.Image> perColor) => _grid(
        [
          for (final g in perColor)
            for (var l = 0; l < looks.length; l++) (g, rectOf(l)),
        ],
        columns,
        cell,
      );
      Future<ui.Image> each(String Function(PlantStage) file) async {
        final one = await grid(file);
        return colorCount == 1 ? one : everyColor(List.filled(colorCount, one));
      }

      final painted = await grid((s) => s.sprite);
      final rgba = await _rgba(painted);
      _stageBounds[type.id] = [
        for (var i = 0; i < looks.length; i++)
          _opaqueBounds(rgba, painted.width, rectOf(i)),
      ];
      _mistSpots[type.id] = mistSpotsOf(rgba, painted.width, [
        for (final b in [Bitten.none, ...?type.bites?.looks])
          rectOf(type.lookOf(type.stages.length - 1, b)),
      ]);
      final last = type.lookOf(type.stages.length - 1, Bitten.none);
      final zones = _mistZones[type.id] = MistZones.of(
        _mistSpots[type.id]!,
        _stageBounds[type.id]![last],
      );
      _mistSections[type.id] = [
        for (final m in MistZones.sectionMasks(zones, type.size))
          await PaletteIndex.fromPixels(
            m,
            type.size.width.toInt() + 2 * MistZones.maskPad,
            type.size.height.toInt() + 2 * MistZones.maskPad,
          ),
      ];
      final colors = colorCount == 1
          ? painted
          : everyColor([
              painted,
              for (final c in type.colors.skip(1))
                await PaletteIndex.fromPixels(
                  recolored(rgba, c.swaps),
                  painted.width,
                  painted.height,
                ),
            ]);
      return SpriteSheet(
        colors: colors,
        index: await PaletteIndex.of(colors),
        normal: await each((s) => s.normal),
        occlusion: await each((s) => s.occlusion),
        haze: await each((s) => s.haze),
        cell: cell,
        columns: columns,
        footRow: type.foot.dy,
      );
    },
  );

  /// The widest a plant's sheet gets, in pixels: its cells wrap onto more
  /// rows past it, well inside any GPU's largest texture.
  static const sheetWidth = 4096;

  /// Where cell [n] of a grid [columns] wide of [cell]-sized cells starts.
  static ui.Offset _gridOrigin(int n, int columns, ui.Size cell) =>
      ui.Offset((n % columns) * cell.width, (n ~/ columns) * cell.height);

  /// [cells] (an image and the part of it to draw, or all of it if null)
  /// laid out [columns] to a row, each [cell] in size, in one image.
  static ui.Image _grid(
    List<(ui.Image, ui.Rect?)> cells,
    int columns,
    ui.Size cell,
  ) {
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    for (var n = 0; n < cells.length; n++) {
      final (image, from) = cells[n];
      final at = _gridOrigin(n, columns, cell);
      canvas.drawImageRect(
        image,
        from ??
            ui.Rect.fromLTWH(
              0,
              0,
              image.width.toDouble(),
              image.height.toDouble(),
            ),
        at & (from?.size ?? cell),
        crisp,
      );
    }
    final picture = recorder.endRecording();
    final rows = (cells.length + columns - 1) ~/ columns;
    final out = Offscreen.image(
      picture,
      (math.min(cells.length, columns) * cell.width).round(),
      (rows * cell.height).round(),
    );
    picture.dispose();
    return out;
  }

  /// Where each stage of a kind of plant has painted pixels on its canvas,
  /// by kind ([PlantSprite.hitBox]).
  final _stageBounds = <String, List<ui.Rect>>{};

  /// Where mist settles on each kind of plant grown, by kind ([mistSpots]).
  final _mistSpots = <String, List<math.Point<int>>>{};

  /// Where droplets of mist may rest on a grown [type]'s canvas: its
  /// foliage inside its outline, on every look it has grown (whole or
  /// bitten), so none hangs in the air where a bite is.
  List<math.Point<int>> mistSpots(PlantType type) =>
      _mistSpots[type.id] ?? const [];

  /// The pixels opaque in every one of [cells] of [rgba] ([width] wide)
  /// with their neighbors all round (so off the outline, and room for a
  /// bead two pixels square), relative to a cell's top-left; failing
  /// enough of those (a slender plant), those with their right and lower
  /// neighbors.
  static List<math.Point<int>> mistSpotsOf(
    Uint8List rgba,
    int width,
    List<ui.Rect> cells,
  ) {
    if (cells.isEmpty) return const [];
    final w = cells.first.width.toInt(), h = cells.first.height.toInt();
    bool opaque(int x, int y) {
      if (x < 0 || y < 0 || x >= w || y >= h) return false;
      for (final c in cells) {
        final i = ((c.top.toInt() + y) * width + c.left.toInt() + x) * 4;
        if (rgba[i + 3] == 0) return false;
      }
      return true;
    }

    final inside = <math.Point<int>>[], loose = <math.Point<int>>[];
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        if (!opaque(x, y) || !opaque(x + 1, y) || !opaque(x, y + 1)) continue;
        if (!opaque(x + 1, y + 1)) continue;
        loose.add(math.Point(x, y));
        if (opaque(x - 1, y) && opaque(x, y - 1) && opaque(x + 2, y)) {
          if (opaque(x, y + 2)) inside.add(math.Point(x, y));
        }
      }
    }
    return inside.length >= minMistSpots ? inside : loose;
  }

  /// The fewest spots inside a plant's outline before [mistSpotsOf] uses
  /// its edges too.
  static const minMistSpots = 40;

  /// [rgba] with each color in [swaps] (0xRRGGBB to 0xRRGGBB) swapped for
  /// its own; clear pixels and other colors as they are.
  static Uint8List recolored(Uint8List rgba, Map<int, int> swaps) {
    final out = Uint8List.fromList(rgba);
    for (var i = 0; i < out.length; i += 4) {
      if (out[i + 3] == 0) continue;
      final to = swaps[(out[i] << 16) | (out[i + 1] << 8) | out[i + 2]];
      if (to == null) continue;
      out[i] = (to >> 16) & 0xFF;
      out[i + 1] = (to >> 8) & 0xFF;
      out[i + 2] = to & 0xFF;
    }
    return out;
  }

  static Future<Uint8List> _rgba(ui.Image image) async =>
      (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!.buffer
          .asUint8List();

  /// The smallest rect inside [area] holding every opaque pixel of [rgba]
  /// ([width] wide), relative to [area]'s top-left; empty if none.
  static ui.Rect _opaqueBounds(Uint8List rgba, int width, ui.Rect area) {
    var l = 1 << 30, t = 1 << 30, r = -1, b = -1;
    for (var y = area.top.toInt(); y < area.bottom; y++) {
      for (var x = area.left.toInt(); x < area.right; x++) {
        if (rgba[(y * width + x) * 4 + 3] == 0) continue;
        l = math.min(l, x);
        t = math.min(t, y);
        r = math.max(r, x + 1);
        b = math.max(b, y + 1);
      }
    }
    if (r < 0) return ui.Rect.zero;
    return ui.Rect.fromLTRB(
      l - area.left,
      t - area.top,
      r - area.left,
      b - area.top,
    );
  }

  /// A plant kind's soil patch, a cell per stage of the plant, side by
  /// side, each with the plant's shadow at that stage drawn in; then a row
  /// of the same wet ([SoilPatch.wet] drawn in too).
  Future<SpriteBatch> _patchBatch(PlantType type) =>
      _batch('patch:${type.patch.id}:${type.id}', () async {
        final patch = type.patch;
        final stages = type.stages.length;
        Future<ui.Image> row(String file) async {
          final image = await images.load(file);
          final one = _sideBySide([for (var i = 0; i < stages; i++) image]);
          return _rows([one, one]);
        }

        final colors = await row(patch.maps.sprite);
        final occlusion = await images.load(patch.maps.occlusion);
        return SpriteSheet(
          colors: colors,
          index: await PaletteIndex.of(colors),
          normal: await row(patch.maps.normal),
          // The plant's shadow falls on its own soil too, and wet soil is
          // darker.
          occlusion: _rows([
            for (final wet in [false, true])
              _sideBySide([
                for (var i = 0; i < stages; i++)
                  await withFootShadows(occlusion, [
                    (type.shadowAt(i), patch.foot),
                    if (wet) (SoilPatch.wet, patch.foot),
                  ]),
              ]),
          ]),
          haze: await row(patch.maps.haze),
          cell: patch.size,
          columns: stages,
        );
      });

  /// The garden as given (or a first jar's), settled onto the bed: a
  /// garden none of whose plants fit starts over as a first jar's.
  Garden _settle(DateTime opened) {
    PlantType? kindOf(String id) =>
        content.plants.where((p) => p.id == id).firstOrNull;
    final given = _givenPlants;
    if (given != null) {
      final settled = Garden(
        given,
        things: _givenThings,
      ).settled(map.bed, kindOf, thingOf: content.thing);
      if (settled.plants.isNotEmpty || given.isEmpty) return settled;
    }
    return Garden.starting.settled(map.bed, kindOf, thingOf: content.thing);
  }

  /// [garden] with each bed whose bug it is that has none (saved before
  /// beds were one bug's, or by a test) given to the first bug being
  /// raised without one, and a bed of a bug the nursery hasn't left as
  /// is (it's no one's).
  Garden _ownBeds(Garden garden) {
    final bugs = _givenNursery?.critters.length ?? 0;
    final owned = {
      for (final t in garden.things)
        if (t.owner case final o? when o < bugs) o,
    };
    var next = 0;
    final things = <Thing>[];
    for (final t in garden.things) {
      if (t.owner != null || !(content.thing(t.kind)?.isBed ?? false)) {
        things.add(t);
        continue;
      }
      while (owned.contains(next)) {
        next++;
      }
      things.add(t.ownedBy(next < bugs ? next : null));
      owned.add(next);
    }
    return Garden(
      garden.plants,
      litter: garden.litter,
      things: things,
      ball: garden.ball,
    );
  }

  /// The art's occlusion map as painted (raw RGBA, [_groundWidth] wide):
  /// the plants' shadows are drawn over a copy of it.
  late Uint8List _ground;
  late final int _groundWidth;

  /// Bumped each time the ground's shadows are redrawn, so an older redraw
  /// that finishes late is dropped.
  int _groundDraws = 0;

  /// Redraws the plants' shadows on the ground (at their stages now) into
  /// the art's contact shadows. Only when a plant grows, never per frame.
  Future<void> _redrawGround() async {
    final draw = ++_groundDraws;
    final image = await footShadowsOver(_ground, _groundWidth, [
      for (var i = 0; i < plantSprites.length; i++)
        if (!plantSprites[i].plant.isSeed)
          (plantSprites[i].type.shadowAt(plantSprites[i].stage), plantFeet[i]),
      for (final t in thingSprites)
        if (!t.arriving) (t.kind.shadow, t.foot),
    ]);
    if (draw != _groundDraws || !litArt.isMounted) {
      image.dispose();
      return;
    }
    final old = litArt.occlusion;
    litArt.occlusion = image;
    old.dispose();
  }

  /// Grows each plant to its stage at [gardenTime] (never back: a plant
  /// only ever grows). One that grows shows its new stage and pops (not
  /// with Reduce Motion), critters near it turn to look
  /// (`Wander.notice`), its shadow on the ground and its soil patch
  /// follow, and the garden is saved ([onGardenChanged]). One that has
  /// grown a bite back shows it, with a pop (`Plant.bittenAt`).
  /// Done when the shadows are redrawn.
  Future<void> grow() async {
    if (!isLoaded) return;
    final at = gardenTime;
    dampen(at);
    for (final sprite in plantSprites) {
      if (sprite.plant.isSeed) continue;
      // What grew while away waits for the welcome-back summary.
      if (!_revealHeld) {
        sprite.growToward(sprite.plant.positionAt(sprite.type, at));
      }
      sprite.showBites(
        sprite.plant.bittenAt(sprite.type, at),
        animate: !reduceMotion,
      );
    }
    _showOvergrowth(at);
    _dryDew(at);
    _growCritters(at);
    _sendJumpers(at);
    _sendSleepers(at);
    _sendGrazers(at);
  }

  /// Plants whose misting has worn off ([Plant.wantsMisting]) let their
  /// lingering dew glow fade, so they want misting again.
  void _dryDew(DateTime at) {
    for (final sprite in plantSprites) {
      if (sprite.dewy && sprite.plant.wantsMisting(sprite.type, at)) {
        sprite.dryDew();
      }
    }
  }

  /// What each kind of plant grew while the jar was closed, from where the
  /// player last saw it to [at], for the welcome-back summary.
  List<AwayLine> _grewAway(DateTime at) {
    final grew = <String, List<int>>{}, grownUp = <String, int>{};
    for (final s in plantSprites) {
      if (s.plant.isSeed) continue;
      final from = s.shown.floor(), to = s.plant.positionAt(s.type, at).floor();
      if (to <= from) continue;
      if (to >= s.type.stages.length - 1) {
        grownUp.update(s.type.id, (n) => n + 1, ifAbsent: () => 1);
      } else {
        (grew[s.type.id] ??= []).add(to);
      }
    }
    String name(String id) => content.plant(id).name;
    return [
      for (final MapEntry(:key, :value) in grownUp.entries)
        AwayReport.grownUp(key, name(key), value),
      for (final MapEntry(:key, :value) in grew.entries)
        AwayReport.grew(
          key,
          name(key),
          value.length,
          stage: value.length == 1
              ? 'stage ${value.first + 1} of ${content.plant(key).stages.length}'
              : null,
        ),
    ];
  }

  /// The welcome-back summary, from what [_away] gathered as the jar
  /// loaded and what's waiting now, since [lastOpen]; null if it isn't
  /// worth showing ([AwayReport.worthShowing]).
  AwayReport? _report(DateTime? lastOpen, DateTime opened) {
    final happened = [..._away];
    _away.clear();
    if (lastOpen == null) return null;
    final away = now().toUtc().difference(lastOpen);
    if (away < AwayReport.least) return null;
    for (final t in thingSprites) {
      final ready = t.thing.readyAt(t.kind);
      if (ready != null && ready.isAfter(lastOpen) && !ready.isAfter(opened)) {
        happened.add(AwayReport.built(t.kind.name));
      }
    }
    final waiting = <AwayLine>[];
    var eggs = 0;
    for (final (i, c) in critterSprites.indexed) {
      if (_nurslings[i] == null) continue;
      if (c.ready) waiting.add(AwayReport.readyToGrow(nameOf(c)));
      if (c.egg?.ready ?? false) eggs++;
    }
    if (eggs > 0) waiting.add(AwayReport.readyToHatch(eggs));
    if (_scoutCame) waiting.add(AwayReport.scoutCame);
    if (noteWaiting) waiting.add(AwayReport.scoutWrote);
    ({String id, String name}) of(PlantSprite s) =>
        (id: s.type.id, name: s.type.name);
    final thirsty = [
      for (final s in plantSprites)
        if (s.plant.canWater(s.type, opened)) of(s),
    ];
    if (thirsty.isNotEmpty) waiting.add(AwayReport.water(thirsty));
    final shaggy = [
      for (final s in plantSprites)
        if (s.toTrim.isNotEmpty) of(s),
    ];
    if (shaggy.isNotEmpty) waiting.add(AwayReport.trim(shaggy));
    final report = AwayReport(
      away: away,
      happened: happened,
      waiting: waiting,
      quote: AwayReport.quoteFor(ambientRandom(53)),
    );
    return report.worthShowing ? report : null;
  }

  /// Plays the growth each plant did while the jar was closed, from where
  /// the player last saw it (`Plant.seen`) to [at]: after a beat
  /// ([PlantSprite.revealDelay]), one after another from left to right
  /// ([PlantSprite.revealStagger]), each gliding through its frames and
  /// popping at each stage it reaches. With Reduce Motion, at once.
  void _reveal(DateTime at) {
    final behind = [
      for (final s in plantSprites)
        if (!s.plant.isSeed && s.plant.positionAt(s.type, at) > s.shown) s,
    ]..sort((a, b) => a.foot.dx.compareTo(b.foot.dx));
    for (final (i, s) in behind.indexed) {
      s.growToward(
        s.plant.positionAt(s.type, at),
        delay: reduceMotion
            ? 0
            : PlantSprite.revealDelay + i * PlantSprite.revealStagger,
      );
    }
  }

  /// Whether any plant is still to be drawn as grown as it is
  /// ([PlantSprite.gliding]) or is having its grown-up finale.
  bool get revealing =>
      plantSprites.any((s) => s.gliding || s.finaleTime != null);

  /// [sprite] has just been drawn reaching a new stage
  /// ([PlantSprite.growTo]): its soil patch shows that stage, critters
  /// close by turn to look (`Wander.notice`), the garden is saved and the
  /// ground's shadows are redrawn ([growing]).
  void plantGrew(PlantSprite sprite) {
    final i = plantSprites.indexOf(sprite);
    if (i < 0) return;
    soilPatches[i].follow();
    for (final c in critterSprites) {
      c.wander.notice(plantFeet[i]);
    }
    final grown = sprite.stage >= sprite.type.stages.length - 1;
    _earn(grown ? Earning.grown : Earning.stage, topOf(sprite));
    if (grown) {
      final page = BookPage.plant(sprite.type);
      onGrownUp?.call(
        sprite.type.name,
        firstTime: _book != null && !_book!.has(page.id),
      );
      if (sprite.finaleTime != null) {
        // Its finale's burst: the view thumps and the nearest cheer; it's
        // crossed off as the finale ends ([plantGrownUp]).
        thump(pixels: 3);
        final near = [...critterSprites]
          ..sort(
            (a, b) => (a.at - sprite.foot).distance.compareTo(
              (b.at - sprite.foot).distance,
            ),
          );
        for (final c in near.take(Finale.cheerers)) {
          if (c.egg == null) c.tap(sprite.foot);
        }
      } else {
        _crossOff(page);
      }
    }
    onGardenChanged?.call(gardenNow);
    growing = growing.then((_) => _redrawGround());
  }

  /// Called as a plant is drawn reaching its last stage, with its kind's
  /// name and whether it's the first of its kind grown (the field book's
  /// moment follows): the screen's haptic and note.
  void Function(String name, {required bool firstTime})? onGrownUp;

  /// [sprite] has reached the end of its last-but-one stage and starts its
  /// grown-up finale ([Finale], [GrownFinale]).
  void plantGrowingUp(PlantSprite sprite) {
    final last = sprite.type.stages.length - 1;
    final top = _stageBounds[sprite.type.id]?[last].top ?? 0;
    world.add(
      GrownFinale(
        sprite,
        top: ui.Offset(
          sprite.foot.dx,
          sprite.foot.dy - sprite.type.foot.dy + top,
        ),
      ),
    );
  }

  /// [sprite]'s grown-up finale is over: its kind is crossed off the field
  /// book, if it's the first, and the book's moment plays.
  void plantGrownUp(PlantSprite sprite) {
    if (!plantSprites.contains(sprite)) return;
    _crossOff(BookPage.plant(sprite.type));
  }

  /// [sprite] has been drawn as grown as it is: the garden is saved, so
  /// the next opening plays only what it grows after this.
  void plantShowed(PlantSprite sprite) => onGardenChanged?.call(gardenNow);

  /// Brings each nursling up to [at] ([Nursling.checked]). One fed long
  /// enough for its next stage, with its stats met, doesn't grow by
  /// itself: it glows ([CritterSprite.ready]) until the player helps it
  /// grow up from its card ([growUp]), and what it grows into starts
  /// loading.
  void _growCritters(DateTime at) {
    for (var i = 0; i < _nurslings.length; i++) {
      _nurslings[i] = _nurslings[i]?.checked(at);
    }
    _readyCritters(at);
  }

  /// Whether [critter] is being raised and ready to grow up, glowing, its
  /// card offering to help it ([Nursling.readyToGrow]).
  bool readyToGrow(CritterSprite critter) {
    final i = critterSprites.indexOf(critter);
    if (i < 0) return false;
    final n = _nurslings[i]?.checked(gardenTime);
    return n?.readyToGrow(critter.type) ?? false;
  }

  /// Called when a bug grows up a stage ([growUp]): the screen's haptic
  /// and note.
  void Function(CritterSprite bug)? onGrewUp;

  /// The last bug to grow up ([growUp]): done once it's in its new stage
  /// and the nursery is saved.
  Future<void> grewUp = Future.value();

  /// The card's grow-up button for [critter], [readyToGrow]: it grows into
  /// its next stage
  /// ([CritterSprite.growTo]) with a pop (not with Reduce Motion), hops
  /// for joy, critters near it turn to look, it pays and the nursery is
  /// saved ([onNurseryChanged], [onGrewUp]). Grown up into a grazer, it
  /// arrives full. Returns whether it grew: not in the air or mid-move
  /// ([CritterSprite.canGrow]).
  bool growUp(CritterSprite critter) {
    if (!readyToGrow(critter) || !critter.canGrow) return false;
    final i = critterSprites.indexOf(critter);
    final type = critter.type;
    final up = _nurslings[i]!.checked(gardenTime).grownUp(type);
    _nurslings[i] = up;
    critter.ready = false;
    final stage = up.stageIn(type);
    final next = type.stages[stage];
    // Grown up for good, a grazer arrives full; a stage still growing
    // arrives hungry, to be seen eating its meals.
    if (stage == type.stages.length - 1 && Grazing.grazes(type, next)) {
      _nurslings[i] = up.ate(gardenTime, lasts: next.mealTime);
    }
    final first =
        next.flight == CritterFlight.fly &&
        type.stages[stage - 1].flight != CritterFlight.fly;
    grewUp = _grewUp(critter, next, firstFlight: first);
    return true;
  }

  /// Bugs that have just grown their wings and will take their first
  /// flight ([Wander.firstFlight]) as soon as [firstFlightWaits] lets
  /// them (the grow-up's intro, book moment and book are done) and they're
  /// free to. With Reduce Motion there's none.
  final _firstFlightsDue = <CritterSprite>{};

  /// Whether a bug's first flight waits (the screen: while its grow-up's
  /// screens are up).
  bool Function() firstFlightWaits = () => false;

  /// Called as a bug sets off on its first flight: the screen's note.
  void Function(CritterSprite bug)? onFirstFlight;

  /// Whether [critter] has a first flight still to take.
  bool firstFlightDue(CritterSprite critter) =>
      _firstFlightsDue.contains(critter);

  /// Starts each first flight that's due, once nothing waits and its bug
  /// can ([Wander.firstFlight]), with its sparkles ([FirstFlightSparks]).
  void _updateFirstFlights() {
    if (_firstFlightsDue.isEmpty || firstFlightWaits()) return;
    for (final c in [..._firstFlightsDue]) {
      if (!critterSprites.contains(c) || !c.wander.canFly || reduceMotion) {
        _firstFlightsDue.remove(c);
        continue;
      }
      if (!c.wander.firstFlight()) continue;
      _firstFlightsDue.remove(c);
      world
        ..add(FlightSpotlight(critter: c))
        ..add(FirstFlightSparks(critter: c));
      onFirstFlight?.call(c);
    }
  }

  /// Bugs about to say hello to the player ([greetAfter]), each with
  /// how long till it notices (seconds; below zero, how long it's waited
  /// to be free), and how big a hello it is.
  final _greetsDue = <CritterSprite, double>{};
  GreetSize _greetSize = GreetSize.small;

  /// The bugs saying hello this time, for the screen's note: told once
  /// the first has started.
  final _greeters = <CritterSprite>[];
  bool _greetTold = false;

  /// Whether a hello waits (the screen: while a card or sheet is up over
  /// the jar). The welcome-back card holds it too ([welcomeBack]).
  bool Function() greetingWaits = () => false;

  /// Called as the bugs start saying hello ([greetAfter]), with them and
  /// how big it is: the screen's note and haptic.
  void Function(List<CritterSprite> bugs, GreetSize size)? onGreeting;

  /// Called as a bug's hello springs and lands ([GreetBeat]): haptics.
  void Function(CritterSprite bug, GreetBeat beat)? onGreetBeat;

  /// The player's back after [away] (the jar opening, or the app back from
  /// the background): each bug out of its egg says hello in turn
  /// ([Wander.greet], [Greeting.stagger] apart), as big as [away] is worth
  /// ([Greeting.sizeFor]), coming to the front of the moss; an egg
  /// rocks. Nothing for a short time away.
  void greetAfter(Duration away) {
    if (!Greeting.enabled) return;
    final size = Greeting.sizeFor(away);
    if (size == null) return;
    _greetSize = size;
    _greetsDue.clear();
    _greeters.clear();
    _greetTold = false;
    var i = 0;
    for (final c in critterSprites) {
      _greetsDue[c] = Greeting.startAfter + Greeting.stagger * i++;
    }
  }

  void _updateGreetings(double dt) {
    for (final c in critterSprites) {
      for (final beat in c.wander.takeGreetBeats()) {
        if (beat == GreetBeat.landedLast &&
            _greetSize != GreetSize.small &&
            !reduceMotion) {
          world.add(
            FoundBurst(
              c.at - ui.Offset(0, c.stage.size.height * 0.3),
              c,
              random: _puffRandom,
            ),
          );
        }
        onGreetBeat?.call(c, beat);
      }
    }
    if (_greetsDue.isEmpty) return;
    if ((holdsWelcome && _welcomeBack != null) || greetingWaits()) return;
    for (final c in [..._greetsDue.keys]) {
      if (!critterSprites.contains(c)) {
        _greetsDue.remove(c);
        continue;
      }
      final left = _greetsDue[c]! - dt;
      _greetsDue[c] = left;
      if (left > 0) continue;
      if (left < -Greeting.waitMost) {
        _greetsDue.remove(c);
        continue;
      }
      if (c.egg case final egg?) {
        if (!reduceMotion) egg.nudge();
        _greetsDue.remove(c);
        continue;
      }
      if (_greet(c)) {
        _greetsDue.remove(c);
        _greeters.add(c);
      }
    }
    if (!_greetTold && _greeters.isNotEmpty) {
      _greetTold = true;
      // The rest coming after are counted in as they start.
      onGreeting?.call([
        ..._greeters,
        for (final c in _greetsDue.keys)
          if (c.egg == null) c,
      ], _greetSize);
    }
  }

  /// Starts [c]'s hello: a small one where it stands; else at the first
  /// free spot of [Greeting.spots] that's on screen, flying there for a
  /// huge one if it can. Returns whether it started.
  bool _greet(CritterSprite c) {
    final w = c.wander;
    final faceX = fit?.visible.center.dx ?? TerrariumArt.core.center.dx;
    if (_greetSize == GreetSize.small) {
      return w.greet(_greetSize, faceX: faceX);
    }
    final taken = w.claimed..remove(w.node);
    final f = fit;
    String? spot;
    for (final id in Greeting.spots) {
      if (taken.contains(id) ||
          !map.nodes.any((n) => n.id == id) ||
          !walkMap.isOpen(id)) {
        continue;
      }
      final at = map.node(id).at;
      if (f != null &&
          (at.dy > f.visible.bottom - Greeting.bottomKeep / f.zoom ||
              at.dx < f.visible.left ||
              at.dx > f.visible.right)) {
        continue;
      }
      spot = id;
      break;
    }
    return w.greet(
      _greetSize,
      to: spot,
      faceX: faceX,
      fly: _greetSize == GreetSize.huge,
    );
  }

  Future<void> _grewUp(
    CritterSprite critter,
    CritterStage next, {
    bool firstFlight = false,
  }) async {
    final slot = (await _critterBatch(next)).add();
    critter.growTo(next, slot, animate: !reduceMotion);
    if (firstFlight && !reduceMotion) _firstFlightsDue.add(critter);
    critter.wander.cheer(toward: critter.wander.facing);
    _earn(Earning.critterGrew, critter.at);
    _crossOff(BookPage.bug(critter.type, next));
    for (final c in critterSprites) {
      if (!identical(c, critter)) c.wander.notice(critter.at);
    }
    if (nursery case final n?) onNurseryChanged?.call(n);
    if (identical(next, critter.type.stages.last)) {
      _sinceGrewUp = 0;
      if (_deliveries case final d?) _deliver(d.grewUp());
    }
    onGrewUp?.call(critter);
  }

  /// Brings each egg's warmings up from its nursling ([Nursling.warmed],
  /// [EggWarmth.done]), marks one warmed enough ready to hatch
  /// ([Nursling.readyToHatch]: it glows and rocks more) and each bug ready
  /// to grow up ([Nursling.readyToGrow]: it glows), and starts loading
  /// what each comes out or grows into, so it does at once.
  void _readyCritters(DateTime at) {
    for (var i = 0; i < _nurslings.length; i++) {
      final n = _nurslings[i];
      if (n == null) continue;
      final sprite = critterSprites[i];
      final type = sprite.type;
      // A bug ready to grow up glows for its tap, and what it grows into
      // starts loading.
      sprite.ready = n.checked(at).readyToGrow(type);
      if (sprite.ready) _critterBatch(type.stages[n.stageIn(type) + 1]);
      final egg = sprite.egg;
      if (egg == null) continue;
      egg.warmth.done = n.warmed;
      egg.ready = n.readyToHatch(type);
      // What it hatches into loads while it's warmed, so it comes out at
      // once.
      _critterBatch(type.stages[type.firstAfterEgg]);
    }
  }

  /// The thing a bug jumps on (the trampoline), or null if the jar has
  /// none built yet.
  ThingSprite? get trampoline =>
      thingSprites.where((t) => t.ready && t.kind.bounces).firstOrNull;

  /// The jar's boombox, built, or null if it has none built yet.
  ThingSprite? get boombox =>
      thingSprites.where((t) => t.ready && t.kind.isBoombox).firstOrNull;

  /// Whether the jar has a boombox, built or not.
  bool get hasBoombox => thingSprites.any((t) => t.kind.isBoombox);

  /// The CDs bought for the boombox (ids, in the order bought), and the
  /// one in it.
  final List<String> _cdsBought;
  String? _cdIn;

  /// The jar's CDs: those that come with the boombox (once it has one)
  /// and those bought, in the content's order.
  List<CdKind> get ownedCds => [
    for (final cd in content.cds)
      if ((cd.bundled && hasBoombox) || _cdsBought.contains(cd.id)) cd,
  ];

  /// Whether the jar has [cd].
  bool ownsCd(CdKind cd) => ownedCds.any((c) => c.id == cd.id);

  /// The CD in the boombox: the last played, else the first it has.
  CdKind? get cdIn =>
      ownedCds.where((c) => c.id == _cdIn).firstOrNull ?? ownedCds.firstOrNull;

  /// Why [cd] can't be bought now ("Needs the boombox", "Yours", "Need 5
  /// more"), or null if it can.
  String? whyNoCd(CdKind cd) {
    if (!hasBoombox) return 'Needs the boombox';
    if (ownsCd(cd)) return 'Yours';
    if (!canAfford(cd.price)) {
      return Wallet.needMore(_wallet!.shortOf(cd.price!));
    }
    return null;
  }

  /// Buys [cd] for the boombox: it's paid for and the garden is saved;
  /// else why not ([whyNoCd]).
  String? buyCd(CdKind cd) {
    if (!isLoaded) return null;
    if (whyNoCd(cd) case final why?) return why;
    if (!_spend(cd.price)) return Wallet.needMore(_wallet!.shortOf(cd.price!));
    _cdsBought.add(cd.id);
    onGardenChanged?.call(gardenNow);
    return null;
  }

  /// The music playing, or null: its CD and how far into the song it is,
  /// in seconds (real ones: play speed doesn't hurry the band).
  ({CdKind cd, double time})? get party => _party;
  ({CdKind cd, double time})? _party;

  /// How many bugs have joined this song so far, for its canon.
  int _partyDancers = 0;
  double _sinceRecruit = 0;
  MusicNotes? _notes;

  /// How often the boombox calls bugs over to dance while it plays, and
  /// how much faster than a walk they come: a dash, so the dance starts
  /// soon.
  static const recruitEvery = 0.2, danceHurry = 3.0;

  /// Called when the music starts (its CD) or stops (null).
  void Function(CdKind? cd)? onMusic;

  /// A bug danced a song through (the dance party's milestone).
  void Function(CritterSprite bug)? onDanced;

  /// Plays [cd] in the boombox, if it has one built and the jar has [cd]:
  /// its song plays (`Sounds.playSong`), notes float up out of it, and
  /// every bug that's free comes over to dance its dance ([Dance]). Whatever
  /// was playing stops first. Returns whether it plays.
  bool playCd(CdKind cd) {
    final b = boombox;
    if (!isLoaded || b == null || !ownsCd(cd)) return false;
    if (_party != null) stopMusic();
    _party = (cd: cd, time: 0);
    _partyDancers = 0;
    _sinceRecruit = recruitEvery;
    if (_cdIn != cd.id) {
      _cdIn = cd.id;
      onGardenChanged?.call(gardenNow);
    }
    final tones = content.cds.toList().indexOf(cd);
    world.add(
      _notes = MusicNotes(
        from: b.topLeft + b.kind.music!.notes,
        beat: cd.beat,
        color: _noteColors[tones % _noteColors.length],
        still: () => reduceMotion,
        random: ambientRandom(29),
      ),
    );
    async.unawaited(Sounds.instance.playSong(cd.song));
    onMusic?.call(cd);
    return true;
  }

  /// The notes' colors, a CD each in turn.
  static const _noteColors = [
    Palette.shell3,
    Palette.dusk4,
    Palette.lacquer4,
    Palette.glow3,
  ];

  /// Stops the music: the song stops, the notes go and every dancer stops
  /// where it is.
  void stopMusic() {
    if (_party == null) return;
    _party = null;
    _notes?.removeFromParent();
    _notes = null;
    boombox?.pumping = false;
    for (final c in critterSprites) {
      c.wander.stopDancing();
    }
    async.unawaited(Sounds.instance.stopSong());
    onMusic?.call(null);
  }

  /// Whether [i]'s critter can come over to dance: out of its egg, not
  /// napping or due its first flight; a bug being raised needn't be fed.
  bool _canDance(int i) {
    final c = critterSprites[i];
    if (c.egg != null || identical(c, sleeper)) return false;
    if (_firstFlightsDue.contains(c)) return false;
    final n = _nurslings[i];
    return n == null || !n.isEggIn(c.type);
  }

  /// Each frame while the music plays: the song moves on, the boombox
  /// pumps on the beat, bugs that are free dash over to dance (checked
  /// every [recruitEvery], at [danceHurry]), and one that's danced a song through fills a
  /// block of the stat the boombox fills, once it's rested ([_danced]).
  /// At the song's end the music stops.
  void _updateParty(double dt) {
    for (var i = 0; i < critterSprites.length; i++) {
      if (critterSprites[i].wander.takeDanced()) _danced(i);
    }
    final p = _party, b = boombox;
    if (p == null) return;
    if (b == null) return stopMusic();
    final time = p.time + dt;
    if (time >= p.cd.length) {
      _notes?.removeFromParent();
      _notes = null;
      b.pumping = false;
      _party = null;
      for (final c in critterSprites) {
        // Still on its way: it never got to dance.
        if (c.wander.dancing == null) c.wander.stopDancing();
      }
      async.unawaited(Sounds.instance.stopSong());
      onMusic?.call(null);
      return;
    }
    _party = (cd: p.cd, time: time);
    b.pumping = !reduceMotion && Dance.onBeat(time, p.cd.beat);
    _sinceRecruit += dt;
    if (_sinceRecruit < recruitEvery || _feeding || sowing != null) return;
    _sinceRecruit = 0;
    final spots = [
      for (final side in PlantSide.values)
        ?map.spotNode(b.thing.plot, side)?.id,
    ];
    for (var i = 0; i < critterSprites.length; i++) {
      final w = critterSprites[i].wander;
      if (w.dancer || !_canDance(i)) continue;
      final cd = p.cd;
      final order = _partyDancers;
      if (w.danceBy(
        b.foot,
        (from, facing) => Dance(
          from: from,
          facing: facing,
          steps: cd.dance,
          beat: cd.beat,
          length: cd.length,
          start: _party?.time ?? cd.length,
          lag: cd.canon * cd.beat * order,
          gentle: reduceMotion,
        ),
        prefer: spots,
        hurry: reduceMotion ? 1 : danceHurry,
      )) {
        _partyDancers++;
      }
    }
  }

  /// The critter at [i] danced a song through: rested since its last go,
  /// it fills a block of the boombox's stat ([_jumped]); else it just
  /// beams.
  void _danced(int i) {
    onDanced?.call(critterSprites[i]);
    final kind = content.things.where((k) => k.isBoombox).firstOrNull;
    final n = _nurslings[i];
    final c = critterSprites[i];
    if (kind != null &&
        n != null &&
        n.rested(gardenTime, kind.rest) &&
        !n.stats.full(kind.fills)) {
      _jumped(i, kind);
      return;
    }
    c.wander.cheer(toward: c.wander.facing);
  }

  /// Whether [screenPoint] is on the built boombox.
  bool boomboxAtScreen(ui.Offset screenPoint) {
    final f = fit, b = boombox;
    if (f == null || b == null) return false;
    final box = (b.topLeft & b.kind.size).inflate(4);
    return box.contains(f.toArt(screenPoint));
  }

  /// Whether the jar has a thing of [kind] (built or not).
  bool hasThing(ThingKind kind) =>
      thingSprites.any((t) => t.kind.id == kind.id);

  /// The things the jar has, in the order they were got (the ball last),
  /// with the quests done with each and whether they could be done now
  /// (`QuestQueue`).
  List<ItemQuests> get itemQuests => !isLoaded
      ? const []
      : [
          for (final t in thingSprites)
            (quests: t.kind.quests, usable: t.ready && _usable(t.kind)),
          if (_ball != null) (quests: Ball.quests, usable: _anyHatched),
        ];

  /// The quests besides the things' that can be done now, whatever's next
  /// (`QuestQueue.aside`): misting and trimming while a plant wants it, and
  /// laying a new ground.
  List<Milestone> get openQuests => !isLoaded
      ? const []
      : [
          if (anyWantsMisting) Milestone.mist,
          if (anyToTrim) Milestone.trim,
          Milestone.terrain,
        ];

  /// Whether a bug could have a go on a built [kind] now: any out of its
  /// egg, rested or not, as the player can call one over ([callTo]).
  bool _usable(ThingKind kind) => kind.playable && _anyHatched;

  /// The built thing at [screenPoint] a bug can be called over to
  /// ([callTo]: the trampoline, a bed), or null; not one behind a plant
  /// there.
  ThingSprite? callableAt(ui.Offset screenPoint) {
    final f = fit;
    if (f == null || !isLoaded) return null;
    final at = f.toArt(screenPoint);
    final thing = thingAt(at), plant = plantAt(at);
    if (thing == null || !canCallTo(thing)) return null;
    return plant == null || thing.footY >= plant.footY ? thing : null;
  }

  /// Whether [thing] is one bugs are called over to, built and in the jar.
  bool canCallTo(ThingSprite thing) =>
      thing.ready &&
      (thing.kind.bounces || thing.kind.isBed) &&
      thingSprites.contains(thing);

  /// The bug called over and still to set off: it finishes what it can't
  /// drop (a flight, a bite) first, for at most [callFor] seconds.
  ({CritterSprite bug, ThingSprite thing, double left})? _called;
  static const callFor = 20.0;

  /// The bugs having a go the player called them over for that they weren't
  /// due: just for fun, it fills nothing.
  final _forFun = <CritterSprite>{};

  /// Calls a bug over to [thing] to play: to the trampoline, one that wants
  /// a go if any does, else the nearest that's free; to a bed, the bug
  /// whose it is. It comes even if it's resting, hungry or full of what
  /// [thing] fills, but then just for fun. Returns the bug, or why none
  /// can come.
  ({CritterSprite? bug, String? why}) callTo(ThingSprite thing) {
    ({CritterSprite? bug, String? why}) no(String why) => (bug: null, why: why);
    if (!isLoaded || !canCallTo(thing)) return no('Nobody can play just now');
    if (_called case final c? when identical(c.thing, thing)) {
      return (bug: c.bug, why: null);
    }
    final bed = thing.kind.isBed;
    final hatched = [
      for (final (i, n) in _nurslings.indexed)
        if (n != null &&
            critterSprites[i].egg == null &&
            !n.isEggIn(critterSprites[i].type) &&
            (!bed || thing.thing.owner == i))
          i,
    ];
    if (hatched.isEmpty) return no('Hatch your egg first');
    if (bed && sleeper != null) return no('Someone is napping');
    if (!bed && critterSprites.any((c) => c.wander.jumping)) {
      return no('Someone is already on the way');
    }
    bool free(int i) {
      final c = critterSprites[i], w = c.wander;
      return !w.inGame &&
          !w.jumping &&
          !w.tucking &&
          !w.dancer &&
          !_firstFlightsDue.contains(c);
    }

    final at = gardenTime;
    bool wants(int i) => bed ? _wantsANap(i, at) : _wantsToJump(i, at);
    final can = hatched.where(free).toList()
      ..sort((a, b) {
        if (wants(a) != wants(b)) return wants(a) ? -1 : 1;
        double far(int i) => (critterSprites[i].at - thing.foot).distance;
        return far(a).compareTo(far(b));
      });
    if (can.isEmpty) {
      return no(
        hatched.length == 1
            ? '${nameOf(critterSprites[hatched.single])} is busy just now'
            : 'Everyone is busy just now',
      );
    }
    final bug = critterSprites[can.first];
    if (identical(_inviter, bug)) _endInvite();
    _called = (bug: bug, thing: thing, left: callFor);
    return (bug: bug, why: null);
  }

  /// Each frame: the bug called over ([callTo]) sets off as soon as it can.
  void _updateCalled(double dt) {
    final call = _called;
    if (call == null) return;
    final (:bug, :thing, :left) = call;
    final i = critterSprites.indexOf(bug), w = bug.wander;
    if (i < 0 ||
        left <= 0 ||
        !canCallTo(thing) ||
        thing.lifted ||
        w.jumping ||
        w.tucking ||
        _feeding ||
        _seek != null ||
        sowing != null) {
      _called = null;
      return;
    }
    _called = (bug: bug, thing: thing, left: left - dt);
    if (!w.canJoinGame) return;
    w
      ..dropEverything()
      ..endCheer();
    final at = gardenTime;
    final bed = thing.kind.isBed;
    final due = bed ? _wantsANap(i, at) : _wantsToJump(i, at);
    if (!(bed
        ? _sendToBed(i, thing, called: true)
        : _sendToJump(i, thing, called: true))) {
      return;
    }
    _called = null;
    if (!due) _forFun.add(bug);
  }

  /// The nodes beside [t]'s plot, to use it from.
  List<String> _besides(ThingSprite t) => [
    for (final side in PlantSide.values) ?_nodeBeside(t, side)?.id,
  ];

  /// The node beside [t] on its [side]: of its plot, or of the one it
  /// takes on that side if it takes two (`MossBed.plotsFor`).
  PathNode? _nodeBeside(ThingSprite t, PlantSide side) {
    final on = map.bed.plotsFor(t.kind, t.thing.plot);
    return map.spotNode(side == PlantSide.left ? on.first : on.last, side);
  }

  /// How much faster a bug the player [called] comes, at least: a scamper.
  double _callHurry(bool called) =>
      called && !reduceMotion ? BallGame.scamper : 1;

  /// A bug the player [called] is there within [callWithin] seconds if it
  /// can be, sprinting up to [callSprint] times its pace from far off, so
  /// the player isn't left waiting on it (`Wander.jumpOn`'s `rush`).
  ({double within, double most})? _callRush(bool called) =>
      called && !reduceMotion ? (within: callWithin, most: callSprint) : null;
  static const callWithin = 2.5, callSprint = BallGame.headerSprint;

  /// Sends the critter at [i] for a go on [t] (`Wander.jumpOn`). Returns
  /// whether it went.
  bool _sendToJump(int i, ThingSprite t, {bool called = false}) {
    final c = critterSprites[i];
    final went = c.wander.jumpOn(
      t.foot,
      t.kind.bounceHeight,
      prefer: _besides(t),
      called: called,
      hurry: _callHurry(called),
      rush: _callRush(called),
    );
    if (went) _forFun.remove(c);
    return went;
  }

  /// Sends the critter at [i] for a nap in [b] (`Wander.tuckIn`). Returns
  /// whether it went.
  bool _sendToBed(int i, ThingSprite b, {bool called = false}) {
    final c = critterSprites[i];
    final went = c.wander.tuckIn(
      b.foot,
      (from) => _tuckFor(c, b, from),
      prefer: _besides(b),
      called: called,
      hurry: _callHurry(called),
      rush: _callRush(called),
    );
    if (went) _forFun.remove(c);
    return went;
  }

  /// Whether any bug being raised is out of its egg.
  bool get _anyHatched {
    for (final (i, n) in _nurslings.indexed) {
      final c = critterSprites[i];
      if (n != null && c.egg == null && !n.isEggIn(c.type)) return true;
    }
    return false;
  }

  /// A thing the carpenter ants are still building, or null.
  ThingSprite? get beingBuilt =>
      thingSprites.where((t) => t.building != null).firstOrNull;

  /// Called when the carpenter ants finish building a thing.
  void Function(ThingKind kind)? onThingBuilt;

  /// Each frame: a thing being built shows how far along it is (its
  /// kind's build frames); once it's built it pops (not with Reduce
  /// Motion), its carpenter ants cheer and go, critters near it turn to
  /// look and the screen hears of it ([onThingBuilt]). Ants that have gone
  /// are let go once they've carried the ladder off, which they do once
  /// they're all back down it.
  void _updateBuilding() {
    carpenterAnts.removeWhere((a) => a.gone);
    final up = ladder;
    if (up != null) {
      if (carpenterAnts.every((a) => a.visit.done)) up.trip.takeDown();
      if (up.trip.gone) ladder = null;
    }
    final at = gardenTime;
    for (final t in thingSprites) {
      if (t.building == null) continue;
      final show = buildShows.where((s) => s.thing == t).firstOrNull;
      if (!t.thing.builtAt(t.kind, at)) {
        if (show == null) {
          t.building = t.kind.buildFrameAt(t.thing.buildShare(t.kind, at));
        }
        continue;
      }
      if (show != null) {
        buildShows.remove(show);
        for (final p in show.parts) {
          p.removeFromParent();
        }
        t.wobble = 0;
      }
      t.building = null;
      if (!reduceMotion) {
        t
          ..pop()
          ..fill();
      }
      _closePools();
      for (final a in carpenterAnts) {
        if (a.thing == t.thing) a.visit.finish();
      }
      for (final c in critterSprites) {
        c.wander.notice(t.foot);
      }
      onThingBuilt?.call(t.kind);
    }
  }

  /// Whether a bug being raised needs a stat that a thing the jar doesn't
  /// have yet fills, and there's room and dew for one: the nudge points
  /// at the shop.
  bool get wantsAThing => bugWantingAThing != null;

  /// The first bug being raised that needs a stat a thing the jar doesn't
  /// have yet fills, with room and dew for one ([wantsAThing]).
  CritterSprite? get bugWantingAThing {
    if (!isLoaded) return null;
    for (final k in content.things) {
      if (bugWanting(k) case final c?) return c;
    }
    return null;
  }

  /// The first bug being raised that needs the stat [kind] fills, if the
  /// jar has none of it yet and has room and dew for one. A bed is one
  /// bug's, so one with no bed of its own wants one.
  CritterSprite? bugWanting(ThingKind kind) {
    for (var i = 0; i < _nurslings.length; i++) {
      if (_wants(i, kind)) return critterSprites[i];
    }
    return null;
  }

  /// Whether [critter] wants a thing it could have now ([bugWanting]),
  /// for its card's Get one.
  bool wantsAThingNow(CritterSprite critter) {
    final i = critterSprites.indexOf(critter);
    return i >= 0 && content.things.any((k) => _wants(i, k));
  }

  /// Whether the bug at [i] needs the stat [kind] fills and could have one.
  bool _wants(int i, ThingKind kind) {
    if (!isLoaded || !kind.playable) return false;
    if (!kind.isBed && hasThing(kind)) return false;
    if (!canAfford(kind.price) || openSpotsFor(kind).isEmpty) return false;
    final n = _nurslings[i], c = critterSprites[i];
    if (n == null || n.isEggIn(c.type)) return false;
    if (kind.isBed && hasBed(c)) return false;
    return n.needsIn(c.type).containsKey(kind.fills);
  }

  /// Where the idle nudge's finger taps ([TapHint]), set by the screen;
  /// null for none.
  JarSpot? tapHint;

  /// Where [spot]'s finger taps now, in art pixels, or null if there's
  /// nothing there to tap: the middle of a bug that wants a thing
  /// ([bugWantingAThing]) or of one glowing ready to grow up (on the
  /// ground), or the first drop of nectar ([nectarDrops]).
  ui.Offset? tapHintAt(JarSpot spot) {
    if (!isLoaded) return null;
    ui.Offset middle(CritterSprite c) => (c.topLeft & c.stage.size).center;
    switch (spot) {
      case JarSpot.ball:
        final b = _ball;
        return b?.middle;
      case JarSpot.letter:
        for (final l in eggLetters) {
          if (letterOf(l.critter) != null) return l.box.center;
        }
        return noteWaiting ? _note?.box.center : null;
      case JarSpot.wantsBug:
        final bug = bugWantingAThing;
        return bug == null ? null : middle(bug);
      case JarSpot.readyBug:
        for (final c in critterSprites) {
          if (c.ready && c.canGrow) return middle(c);
        }
        return null;
      case JarSpot.nectar:
        final drop = nectarDrops().firstOrNull;
        return drop == null ? null : drop.at - const ui.Offset(0, 3);
    }
  }

  /// Whether a bug glows ready to grow up and could now ([JarSpot.readyBug]).
  bool get anyReadyToGrow => critterSprites.any((c) => c.ready && c.canGrow);

  /// Whether the critter at [i] could go for a go on the trampoline at
  /// [at]: being raised, out of its egg, fed, rested since its last go
  /// ([ThingKind.rest]) and with room in the stat it fills.
  bool _wantsToJump(int i, DateTime at) {
    final t = trampoline, n = _nurslings[i];
    if (t == null || n == null) return false;
    final sprite = critterSprites[i];
    return sprite.egg == null &&
        !n.isEggIn(sprite.type) &&
        !n.hungry(at) &&
        n.rested(at, t.kind.rest) &&
        !n.stats.full(t.kind.fills);
  }

  /// Sends one bug that [_wantsToJump] over to the trampoline
  /// (`Wander.jumpOn`), one at a time, and not while a tool's out that
  /// wants them still (feeding, sowing).
  void _sendJumpers(DateTime at) {
    final t = trampoline;
    if (t == null || _feeding || sowing != null) return;
    if (critterSprites.any((c) => c.wander.jumping) || _called != null) return;
    for (var i = 0; i < critterSprites.length; i++) {
      if (!_wantsToJump(i, at)) continue;
      if (_firstFlightsDue.contains(critterSprites[i])) continue;
      if (_sendToJump(i, t)) return;
    }
  }

  /// Each frame: the trampoline's leaf sags under a bug landing on it,
  /// and a bug that's finished its go fills a block ([_jumped]).
  void _updateJumping() {
    final t = trampoline;
    if (t == null) return;
    t.sag = critterSprites.any((c) => c.wander.bouncing?.sag ?? false);
    _updateCombo(t);
    for (var i = 0; i < critterSprites.length; i++) {
      final c = critterSprites[i];
      if (!c.wander.takeJumped()) continue;
      if (_forFun.remove(c)) {
        c.wander.cheer(toward: c.wander.facing);
      } else {
        _jumped(i, t.kind);
      }
    }
  }

  /// The trampoline's combo ([BounceCombo]): it follows the bug on the
  /// leaf and plays what its bounce reports. A trick's tap thumps the
  /// view; landing its flip off, the bugs nearby cheer. The screen hears of each
  /// ([onBounceCombo]) for its haptics.
  void _updateCombo(ThingSprite t) {
    final bouncer = this.bouncer;
    bounceLive.value = bouncer != null && !reduceMotion;
    if (bouncer == null) _bounceBeaten = false;
    bounceCombo
      ..bouncer = bouncer
      ..leaf = t.foot - ui.Offset(0, t.kind.bounceHeight);
    for (final c in critterSprites) {
      final bounce = c.wander.bouncing;
      if (bounce == null) continue;
      for (final e in bounce.takeEvents()) {
        if (!reduceMotion) {
          bounceCombo.play(e, at: ui.Offset(c.at.dx, c.physicalAt.dy));
        }
        if (e.kind == BounceEventKind.good && e.streak > _bounceBest) {
          _bounceBest = e.streak;
          _bounceBeaten = true;
          _bounceBestSaved = false;
        }
        onBounceCombo?.call(c, e);
        if (e.kind == BounceEventKind.lost && !_bounceBestSaved) {
          // A new high score is saved as its streak ends.
          _bounceBestSaved = true;
          onGardenChanged?.call(gardenNow);
        }
        if (e.kind == BounceEventKind.good) {
          // A trick thumps the view, a later one harder; once a streak's
          // had one, so does each perfect press, lightly.
          if (e.level >= Bounce.streakForFlip) {
            thump(pixels: e.tier >= 2 ? 4 : 3);
          } else if (e.perfect && e.tier >= 1) {
            thump(pixels: 1);
          }
        }
        if (e.kind == BounceEventKind.landed) {
          // Flipped off and stuck the landing on the moss: the big thump.
          thump(pixels: 4);
          final near =
              critterSprites
                  .where((o) => !identical(o, c) && o.egg == null)
                  .where((o) => (o.at - c.at).distance < flipCheerReach)
                  .toList()
                ..sort(
                  (a, b) =>
                      (a.at - c.at).distance.compareTo((b.at - c.at).distance),
                );
          for (final o in near.take(flipCheerers)) {
            o.tap(c.at);
          }
        }
      }
    }
  }

  /// The jar's high score on the trampoline: the most hits in a row
  /// anyone's had ([Bounce.best]), saved with the garden. [bounceBeaten]
  /// is whether the go that's on has beaten the one before it.
  int get bounceBest => _bounceBest;
  int _bounceBest;
  bool get bounceBeaten => _bounceBeaten;
  bool _bounceBeaten = false, _bounceBestSaved = true;

  /// The trampoline's combo effects.
  late final bounceCombo = BounceCombo(ambientRandom(29));

  /// How many bugs nearby cheer a flip landed, and how near.
  static const flipCheerers = 3, flipCheerReach = 140.0;

  /// Called as a bouncing bug's combo moves on: a good tap, a streak
  /// lost, a flip landed ([BounceEvent]).
  void Function(CritterSprite bug, BounceEvent event)? onBounceCombo;

  /// The critter at [i] has had its go on [kind]: the stat it fills goes
  /// up a block, it hops for joy, the screen hears of it ([onStatFilled])
  /// and the nursery is saved. It may grow up now ([grow]).
  void _jumped(int i, ThingKind kind) {
    final n = _nurslings[i];
    if (n == null) return;
    final sprite = critterSprites[i];
    final before = n.stats.blocks(kind.fills);
    _nurslings[i] = n.jumped(gardenTime, kind.fills);
    sprite.wander.cheer(toward: sprite.wander.facing);
    if (_nurslings[i]!.stats.blocks(kind.fills) > before) {
      onStatFilled?.call(sprite, kind.fills);
    }
    onNurseryChanged?.call(nursery!);
  }

  /// The bed of the bug napping in or by one ([sleeper]), or null if none
  /// is. A bed is one bug's ([Thing.owner]): picked as it's bought, only
  /// that bug naps in it ([bedOf]).
  ThingSprite? get bed => switch (sleeper) {
    final c? => bedOf(c),
    null => null,
  };

  /// [critter]'s own bed, built, or null if it has none built yet.
  ThingSprite? bedOf(CritterSprite critter) {
    final i = critterSprites.indexOf(critter);
    return i < 0 ? null : _bedAt(i);
  }

  /// The built bed of the bug at [i] in the nursery, or null.
  ThingSprite? _bedAt(int i) => thingSprites
      .where((t) => t.ready && t.kind.isBed && t.thing.owner == i)
      .firstOrNull;

  /// Whether [critter] has a bed of its own, built or not.
  bool hasBed(CritterSprite critter) {
    final i = critterSprites.indexOf(critter);
    return thingSprites.any((t) => t.kind.isBed && t.thing.owner == i);
  }

  /// The bugs a bed could be bought for: out of their egg, being raised,
  /// with no bed of their own yet.
  List<CritterSprite> get bugsWithoutABed => [
    for (final (i, n) in _nurslings.indexed)
      if (n != null &&
          critterSprites[i].egg == null &&
          !n.isEggIn(critterSprites[i].type) &&
          !hasBed(critterSprites[i]))
        critterSprites[i],
  ];

  /// Why no bed can be bought now, for the shop: every bug has one, or
  /// none is out of its egg yet; null if one can.
  String? get whyNoBed {
    if (!isLoaded || bugsWithoutABed.isNotEmpty) return null;
    final hatched = [
      for (final (i, n) in _nurslings.indexed)
        if (n != null && !n.isEggIn(critterSprites[i].type)) n,
    ];
    return hatched.isEmpty ? 'No bugs yet' : 'Everyone has one';
  }

  /// The bed's covers while a bug naps in it ([BedCovers]).
  BedCovers? _covers;

  /// The nap's effects (`NapEffects`), with [_covers].
  NapEffects? _napEffects;

  /// The bug napping in or by the bed (or on its way to it), if any.
  CritterSprite? get sleeper =>
      critterSprites.where((c) => c.wander.tucking).firstOrNull;

  /// Its nap, once it's by the bed ([TuckIn]); null if none.
  TuckIn? get tuckIn => sleeper?.wander.tuck;

  /// Whether the critter at [i] wants a nap at [at]: being raised, out of
  /// its egg, fed, rested since its last nap ([ThingKind.rest]) and with
  /// room in the stat the bed fills.
  bool _wantsANap(int i, DateTime at) {
    final b = _bedAt(i), n = _nurslings[i];
    if (b == null || n == null) return false;
    final sprite = critterSprites[i];
    return sprite.egg == null &&
        !n.isEggIn(sprite.type) &&
        !n.hungry(at) &&
        n.napRested(at, b.kind.rest) &&
        !n.stats.full(b.kind.fills);
  }

  /// Sends one bug that [_wantsANap] to the bed to wait, sleepy, to be
  /// tucked in (`Wander.tuckIn`), one at a time, and not while a tool's
  /// out that wants them still (feeding, sowing).
  void _sendSleepers(DateTime at) {
    if (_feeding || sowing != null || sleeper != null || _called != null) {
      return;
    }
    for (var i = 0; i < critterSprites.length; i++) {
      if (!_wantsANap(i, at)) continue;
      if (_firstFlightsDue.contains(critterSprites[i])) continue;
      if (_sendToBed(i, _bedAt(i)!)) return;
    }
  }

  /// [c]'s nap in [b], waiting at [from]: where it steps on, walks up to
  /// and lies (its mouth on the pillow, [BedNap.mouth]).
  TuckIn _tuckFor(CritterSprite c, ThingSprite b, ui.Offset from) {
    final nap = b.kind.nap!, top = b.topLeft;
    final mouth = c.stage.mouthFacing(Facing.right);
    final foot = c.stage.footFacing(Facing.right);
    return TuckIn(
      from: from,
      bedFoot: b.foot,
      climbOn: top + nap.climbOn,
      climbTo: top + nap.climbTo,
      lying: top + nap.mouth - mouth + foot,
      napTime: nap.napTime,
      sleepyTime: nap.sleepyTime,
      gentle: reduceMotion,
    );
  }

  /// Each frame: the bed shows its covers off with [BedCovers] over it
  /// while a bug naps in it, the nap runs at the garden's pace, and what
  /// happens in it is paid ([_napped]) and told ([onTuck]).
  void _updateNapping() {
    final b = bed, c = sleeper, t = c?.wander.tuck;
    for (final other in thingSprites) {
      if (other == b || !other.kind.isBed) continue;
      other
        ..covered = false
        ..beckoning = false;
    }
    if (_covers case final old? when b == null) {
      old.removeFromParent();
      _napEffects?.removeFromParent();
      _covers = null;
      _napEffects = null;
    }
    if (b != null) {
      b
        ..covered = t != null
        ..beckoning = t?.beckons ?? false;
      if (_covers case final old? when old.tuck != t) {
        old.removeFromParent();
        _napEffects?.removeFromParent();
        _covers = null;
        _napEffects = null;
      }
      if (c != null && t != null && _covers == null) {
        final covers = BedCovers(bed: b, slot: b.slot.batch.add(), tuck: t);
        _covers = covers;
        _napEffects = NapEffects(bed: b, critter: c, tuck: t);
        world
          ..add(covers)
          ..add(_napEffects!);
      }
    }
    _pulseBed(b, c, t);
    if (c == null || t == null) return;
    t.rate = playRate;
    for (var e = t.takeEvent(); e != null; e = t.takeEvent()) {
      final i = critterSprites.indexOf(c);
      if (b != null && i >= 0 && !_forFun.contains(c)) {
        if (e == TuckEvent.asleep) _napped(i, b.kind, 1);
        if (e == TuckEvent.dozed) _napped(i, b.kind, Nursling.dozeShare);
      }
      onTuck?.call(c, e);
    }
  }

  /// The bed [b], and [c] in it, pulse just after it's tucked in
  /// ([BedPulse]; not with Reduce Motion); every other bed and bug is
  /// still.
  void _pulseBed(ThingSprite? b, CritterSprite? c, TuckIn? t) {
    final since = t?.phase == TuckPhase.tucked ? t!.phaseTime : null;
    final f = since == null || reduceMotion ? null : BedPulse.at(since);
    final BedShake? shake = f == null || b == null
        ? null
        : (grow: f.grow, dx: f.dx, about: b.foot);
    for (final other in thingSprites) {
      other.shake = other == b ? shake : null;
    }
    for (final other in critterSprites) {
      other.bedShake = other == c ? shake : null;
    }
  }

  /// The critter at [i] fell asleep (or dozed off) in [kind]: the stat it
  /// fills goes up [amount] blocks, the screen hears of a whole one
  /// ([onStatFilled]) and the nursery is saved.
  void _napped(int i, ThingKind kind, double amount) {
    final n = _nurslings[i];
    if (n == null) return;
    final before = n.stats.blocks(kind.fills);
    _nurslings[i] = n.napped(gardenTime, kind.fills, amount: amount);
    if (_nurslings[i]!.stats.blocks(kind.fills) > before) {
      onStatFilled?.call(critterSprites[i], kind.fills);
    }
    onNurseryChanged?.call(nursery!);
  }

  /// Called as a nap goes ([TuckEvent]), for the screen's haptics and
  /// notes.
  void Function(CritterSprite critter, TuckEvent event)? onTuck;

  /// Where the finger on the covers was last, on screen; null when none
  /// is.
  double? _tuckY;

  /// How far round the bed a finger takes its covers, in art pixels:
  /// generous, so a swipe over the bug's head counts.
  static const tuckReach = 14.0;

  /// A finger down at [screenPoint]: on or near the bed while a bug waits
  /// to be tucked in or lies in it, it takes the covers ([TuckIn.grab]).
  /// Returns whether it did.
  bool tuckStart(ui.Offset screenPoint) {
    final f = fit, b = bed, t = tuckIn;
    if (f == null || b == null || t == null) return false;
    final at = f.toArt(screenPoint);
    final box = (b.topLeft & b.kind.size).inflate(tuckReach);
    if (!box.contains(at) || !t.grab()) return false;
    _tuckY = screenPoint.dy;
    return true;
  }

  /// Whether [screenPoint] is on or near the bed while its covers want
  /// pulling ([TuckIn.grabbable]).
  bool bedAtScreen(ui.Offset screenPoint) {
    final f = fit, b = bed, t = tuckIn;
    if (f == null || b == null || t == null || !t.grabbable) return false;
    final box = (b.topLeft & b.kind.size).inflate(tuckReach);
    return box.contains(f.toArt(screenPoint));
  }

  /// The finger on the covers moved to [screenPoint]: they follow it.
  void tuckMove(ui.Offset screenPoint) {
    final y = _tuckY, f = fit, t = tuckIn;
    if (y == null || f == null || t == null) return;
    final now = screenPoint.dy;
    t.drag((now - y) / f.zoom);
    _tuckY = now;
  }

  /// The finger let go of the covers.
  void tuckEnd() {
    _tuckY = null;
    tuckIn?.release();
  }

  /// Called when a critter's stat goes up a block ([_jumped]), for the
  /// screen to show.
  void Function(CritterSprite critter, Stat stat)? onStatFilled;

  /// The bug on the trampoline (null: nobody's on it).
  CritterSprite? get bouncer =>
      critterSprites.where((c) => c.wander.bouncing?.onIt ?? false).firstOrNull;

  /// Whether the trampoline's game is on: a bug is on it and its buttons
  /// are up (never with Reduce Motion, where presses do nothing). Set each
  /// frame ([_updateCombo]), for the screen to listen to.
  final bounceLive = ValueNotifier<bool>(false);

  /// A press of one of the trampoline's buttons (-1 left, 0 middle, 1
  /// right) while a bug is on it ([Bounce.hit]). Null if no bug is
  /// bouncing; otherwise whether it was a good one.
  bool? bounceHit(int button) {
    final bouncer = this.bouncer;
    if (bouncer == null || !isLoaded) return null;
    final bounce = bouncer.wander.bouncing!;
    final good = bounce.hit(button);
    if (good && bounce.flipComing) onFlip?.call(bouncer);
    return good;
  }

  /// Whether [screenPoint] is on the bug on the trampoline, or on or over
  /// the trampoline while one is: a tap there does nothing (its game is
  /// played on its buttons), so the screen swallows it.
  bool onBounce(ui.Offset screenPoint) {
    final f = fit, t = trampoline;
    if (f == null || t == null || !isLoaded) return false;
    final bouncer = this.bouncer;
    if (bouncer == null) return false;
    final at = f.toArt(screenPoint);
    final over = ui.Rect.fromLTRB(
      t.topLeft.dx - 8,
      t.topLeft.dy - Bounce.topHeight - bouncer.size.y,
      t.topLeft.dx + t.kind.size.width + 8,
      t.foot.dy + 4,
    );
    return over.contains(at) || critterAt(at) == bouncer;
  }

  /// Called as a streak of good taps sends a bouncing bug into a flip (or
  /// a later trick).
  void Function(CritterSprite bug)? onFlip;

  /// Whether [critter] is an egg being raised that's ready to hatch now.
  bool readyToHatch(CritterSprite critter) {
    final i = critterSprites.indexOf(critter);
    if (i < 0) return false;
    return _nurslings[i]?.readyToHatch(critter.type) ?? false;
  }

  /// The egg a finger is warming ([warmStart]), or null.
  CritterSprite? get warming => _warming;
  CritterSprite? _warming;

  /// A finger down at [screenPoint] (logical pixels on the game's widget):
  /// on an egg being raised, not hatching, it starts warming it
  /// ([EggWarmth.press]; it wiggles toward the touch). Returns whether it
  /// did.
  bool warmStart(ui.Offset screenPoint) {
    final f = fit;
    if (f == null || !isLoaded) return false;
    final critter = critterAt(f.toArt(screenPoint));
    final egg = critter?.egg;
    if (critter == null || egg == null || egg.hatching) return false;
    if (nurslingOf(critter) == null) return false;
    // Its letter first: a finger on it reads it ([letterAt]).
    if (letterOf(critter) != null) return false;
    warmEnd();
    _warming = critter;
    egg
      ..reduceMotion = reduceMotion
      ..nudge();
    egg.warmth.press();
    return true;
  }

  /// The finger moved to [screenPoint]: slid off the egg, it lets go.
  void warmMove(ui.Offset screenPoint) {
    final critter = _warming;
    final f = fit;
    if (critter == null || f == null) return;
    if (!identical(critterAt(f.toArt(screenPoint)), critter)) warmEnd();
  }

  /// The finger's lifted: the egg's ring eases back down ([EggWarmth.lift]).
  void warmEnd() {
    _warming?.egg?.warmth.lift();
    _warming = null;
  }

  /// Called on each heartbeat while an egg is held, with how full its ring
  /// is (0 to 1), for a haptic tap.
  void Function(double fill)? onEggBeat;

  /// Called as an egg is warmed all the way once, with its warmings so far
  /// (the last of [EggWarmth.warmingsToHatch] hatches it).
  void Function(CritterSprite egg, int warmed)? onEggWarmed;

  /// Whether [critter] is an egg being raised that wants warming now
  /// ([EggWarmth.wantsWarming]: rested since its last warming, not held):
  /// its ring shows as a faint hint of itself ([WarmRing.hinting]) and it
  /// glows and shivers.
  bool wantsWarming(CritterSprite critter) {
    final egg = critter.egg;
    if (egg == null || egg.hatching || egg.ready) return false;
    if (nurslingOf(critter) == null) return false;
    return egg.warmth.wantsWarming;
  }

  /// Whether [critter]'s hint shows a finger pressing on it
  /// ([PressHint]): it wants warming, has never been warmed, and no other
  /// bug being raised has been warmed or hatched, so the player has never
  /// done it.
  bool showsPressHint(CritterSprite critter) {
    if (!wantsWarming(critter) || critter.egg!.warmth.done > 0) return false;
    for (final other in critterSprites) {
      if (identical(other, critter) || nurslingOf(other) == null) continue;
      final egg = other.egg;
      if (egg == null || egg.warmth.done > 0) return false;
    }
    return true;
  }

  /// How long [critter], an egg, rests toasty before it wants warming
  /// again ([Nursling.warmRestLeft]); none if it wants it now.
  Duration warmRestLeft(CritterSprite critter) =>
      nurslingOf(critter)?.warmRestLeft(gardenTime) ?? Duration.zero;

  /// Each frame: each egg's rest is brought up from garden time
  /// ([EggWarmth.restLeft]); a held egg's heartbeat is felt
  /// ([onEggBeat]); a warming landed is saved ([Nursling.warmedOnce], which
  /// starts its rest) and the egg wiggles happily, and the last one hatches
  /// it ([EggRock.hatch]).
  void _updateWarming() {
    for (var i = 0; i < critterSprites.length; i++) {
      final critter = critterSprites[i];
      final egg = critter.egg;
      if (egg == null) continue;
      final warmth = egg.warmth;
      warmth.restLeft = _restOf(_nurslings[i]);
      final incubating = _incubating(_nurslings[i]);
      // Its home just got ready (or it's waited long enough): it stirs.
      if (warmth.incubating && !incubating && _stirSeen.contains(critter)) {
        onEggStirred?.call(critter);
      }
      warmth.incubating = incubating;
      _stirSeen.add(critter);
      if (warmth.takeBeat()) onEggBeat?.call(warmth.fill);
      if (!warmth.takeWarmed()) continue;
      if (_nurslings[i] case final n?) {
        final warmed = n.warmedOnce(gardenTime);
        _nurslings[i] = warmed;
        warmth.restLeft = _restOf(warmed);
        if (nursery case final all?) onNurseryChanged?.call(all);
      }
      onEggWarmed?.call(critter, warmth.done);
      egg.reduceMotion = reduceMotion;
      if (readyToHatch(critter)) {
        if (identical(_warming, critter)) _warming = null;
        egg.ready = true;
        egg.hatch();
      } else {
        egg.nudge();
      }
    }
  }

  /// Eggs whose incubating has been set once, so one already stirred when
  /// the jar opens doesn't say so.
  final _stirSeen = <CritterSprite>{};

  /// Called as an incubating egg stirs, its home ready ([incubating]): it
  /// wants warming from now on.
  void Function(CritterSprite egg)? onEggStirred;

  /// Whether the moss has been tidied: a pile swept off, this visit or
  /// before (the screen sets it from the rake's milestone as the jar
  /// opens).
  bool mossTidied = false;

  /// Whether the jar's home is ready for a baby: the moss is tidied
  /// ([mossTidied]) or a thing is placed (built, or being built).
  bool get homeReady => mossTidied || thingSprites.isNotEmpty;

  /// Whether [n], an egg, is still incubating: snug in its shell, not
  /// wanting warming. A new egg takes its first warming at once (the
  /// first milestone), then incubates until its [homeReady] or it's been
  /// in the jar [EggWarmth.incubateFor] (so a jar never tidied still
  /// hatches). A nursling with no arrival time is never incubating.
  bool _incubating(Nursling? n) {
    // Its letter unread, it waits for that first.
    if (n?.letter != null) return true;
    final arrived = n?.arrivedAt;
    if (n == null || arrived == null || n.warmed == 0 || homeReady) {
      return false;
    }
    return gardenTime.difference(arrived) < EggWarmth.incubateFor;
  }

  /// The letters tied to eggs ([EggLetter]), one an egg that came with one.
  final eggLetters = <EggLetter>[];

  /// The id of [critter]'s unread letter ([Nursling.letter]), or null.
  String? letterOf(CritterSprite critter) =>
      critter.egg == null ? null : nurslingOf(critter)?.letter;

  /// The egg whose unread letter a finger at [at] (art pixels) is on: the
  /// letter itself (with a little room round it, [letterReach]) or its
  /// egg, which takes no warming till it's read. Null for none.
  CritterSprite? letterAt(ui.Offset at) {
    for (final l in eggLetters) {
      if (letterOf(l.critter) == null) continue;
      if (l.box.inflate(letterReach).contains(at)) return l.critter;
    }
    final c = critterAt(at);
    if (c != null && letterOf(c) != null) return c;
    return null;
  }

  /// How far round the letter a finger still lands on it, in art pixels.
  static const letterReach = 6.0;

  /// [letterAt] for a point on the game's widget.
  CritterSprite? letterAtScreen(ui.Offset screenPoint) {
    final f = fit;
    if (f == null || !isLoaded) return null;
    return letterAt(f.toArt(screenPoint));
  }

  /// [critter]'s letter read: it comes off the egg ([EggLetter.read]) and
  /// is kept in the book ([FieldBook.keep]); the nursery and book are
  /// saved. The egg wants warming from now on (it stirs, [onEggStirred]).
  void readLetter(CritterSprite critter) {
    final i = critterSprites.indexOf(critter);
    final n = i < 0 ? null : _nurslings[i];
    final letter = n?.letter;
    if (n == null || letter == null) return;
    _nurslings[i] = n.letterRead();
    for (final l in eggLetters) {
      if (identical(l.critter, critter)) l.read();
    }
    if (_book case final b?) {
      _book = b.keep(
        Keepsake(letter: letter, egg: n.arrivedAt, readAt: calendarTime),
      );
      onBookChanged?.call(_book!);
    }
    onNurseryChanged?.call(nursery!);
  }

  /// The name of the food [critter]'s kind loves most (its first
  /// [CritterType.eats]), as its letter names it.
  String foodOf(CritterSprite critter) {
    final eats = critter.type.eats;
    if (eats.isEmpty) return 'leaves';
    return content.plant(eats.first).name;
  }

  final ui.Offset? _givenBall;

  /// The ball ([Ball]), or null if the jar has none yet ([giveBall]).
  Ball? get ball => _ball;
  Ball? _ball;
  BallSprite? _ballSprite;

  void _addBall(Ball b) {
    _ball = b;
    _ballSprite = BallSprite(b, stillNow: () => reduceMotion);
    world.add(_ballSprite!);
  }

  /// Buys the jar its ball from the shop ([Ball.price]): the jar shows
  /// where it can be dropped in ([startDroppingBall]) and it's paid for
  /// as it's let go ([dropBallOn]); else why not ("In the jar", "Need 5
  /// more dewdrops").
  String? buyBall() {
    if (!isLoaded) return null;
    if (_ball != null) return 'In the jar';
    if (!canAfford(Ball.price)) {
      return Wallet.needMore(_wallet!.shortOf(Ball.price));
    }
    startDroppingBall();
    return null;
  }

  /// Whether the jar is showing where the bought ball can be dropped in
  /// ([startDroppingBall]).
  bool get droppingBall => _guide is BallDropGuide;

  /// Shows every plot nothing stands on ([BallDropGuide]): a tap picks
  /// one, the ball hanging over it, and a tap there lets it go
  /// ([plantingTapAt], [dropBallOn]); [stopPlanting] puts it away unbought.
  void startDroppingBall() {
    if (!isLoaded || _ball != null || droppingBall) return;
    _guide?.removeFromParent();
    world.add(_guide = BallDropGuide());
  }

  /// Pays for the ball and lets it go over the plot called [plot]: it
  /// falls onto it and bounces lower and lower to a stop ([Ball.drop];
  /// with Reduce Motion it's just there). Else why not.
  String? dropBallOn(String plot) {
    if (!isLoaded) return null;
    if (_ball != null) return 'In the jar';
    if (takenPlots.contains(plot)) return 'Something stands there';
    if (!_spend(Ball.price)) {
      return Wallet.needMore(_wallet!.shortOf(Ball.price));
    }
    stopPlanting();
    _dropBall(map.bed.footOf(plot));
    return null;
  }

  /// Gives the jar its ball (tests): dropped onto the middle of the moss.
  void giveBall() {
    if (_ball != null || !isLoaded) return;
    final y = (MossEdges.back + MossEdges.front) / 2 + 20;
    final x = (MossEdges.leftAt(y) + MossEdges.rightAt(y)) / 2 - 30;
    _dropBall(ui.Offset(x, y));
  }

  /// The ball let go over [at] (not with Reduce Motion: it's just there),
  /// critters look, and the garden is saved.
  void _dropBall(ui.Offset at) {
    final b = Ball(at);
    if (!reduceMotion) b.drop();
    _addBall(b);
    for (final c in critterSprites) {
      c.wander.notice(b.at);
    }
    onGardenChanged?.call(gardenNow);
  }

  /// The ball's own chances (where a throw lands, where it's knocked back to), apart
  /// from the critters' ([ambientRandom]).
  late final math.Random _ballRandom = ambientRandom(41);

  /// The bug in the rally (`docs/ball-rally-plan.md`): going after the
  /// ball or waiting for it to be thrown again; null when nobody's playing.
  CritterSprite? get rallier => _rallier;
  CritterSprite? _rallier;

  /// Where the ball's going for [_rallier] to head it: the node it stands
  /// on, whether it's been sent there yet, and when it was thrown.
  String? _rallyNode;
  bool _rallySent = false;

  /// A ball thrown while every bug was up in the air: the bug that'll go
  /// after it once it's down ([_playsLater]), the node to play it from,
  /// and when it's left lying ([_clockSeconds]).
  ({CritterSprite bug, String node, double until})? _rallyLater;

  /// When the bug gives up getting to it ([_clockSeconds]).
  double _rallyUntil = 0;

  /// How fast the bug scampers after this throw, the spot in front of it
  /// it faces the ball from, and whether it's sprung for the ball yet.
  double _rallyHurry = BallGame.scamper;
  ui.Offset _rallyLook = ui.Offset.zero;
  bool _sprung = false;

  /// The move it'll play this throw back with ([BallMove]: a kick, a tail
  /// smack, a header), and the way it faces to (its back to the ball for
  /// a tail).
  BallMove? _rallyMove;
  Facing _rallyFacing = Facing.right;

  /// How the bug met the ball (a header, a volley, a kick on the bounce or
  /// the roll) and with which of its moves.
  void Function(BallTouch touch, BallMove move)? onBallTouched;

  /// How far [c] walks to node [to] from where it is now (mid-walk, from
  /// the stretch it's on), or infinity if it can't.
  double _walkFrom(CritterSprite c, String to) {
    final way = c.wander.wayTo(to);
    return way == null ? double.infinity : Wander.lengthOf(way);
  }

  /// Seconds till the bug's header meets the ball, or null.
  double? _headerIn;

  /// Each bug's returns this game ([BallGame.returns] fill a block of
  /// Happy).
  final _returns = <CritterSprite, int>{};

  /// Called as the player throws the ball, with the throw's power.
  void Function(double power)? onBallThrown;

  /// Called as a bug heads the ball back.
  void Function(CritterSprite bug)? onBallReturned;

  /// Called as a ball a bug knocked back comes to rest uncaught: the
  /// rally's over.
  void Function()? onBallRested;

  /// The ball touched down on the moss: [first], a shot landing; else a
  /// bounce after.
  void Function(bool first)? onBallBounced;

  /// Called as a bug's game of ball ends ([BallGame.returns] returns),
  /// whether or not it filled a block of Happy.
  void Function(CritterSprite bug)? onBallGame;

  /// Each frame: the ball moves; the bug in the rally scampers to it once
  /// it's free to, and heads or kicks it back.
  void _updateBall(double dt) {
    final b = _ball;
    if (b == null) return;
    switch (b.update(dt, still: reduceMotion)) {
      case BallEvent.settled:
        onGardenChanged?.call(gardenNow);
        if (b.hit) {
          // Not caught: the rally's over; the bug watches it stop.
          final c = _rallier;
          _endRally();
          c?.wander.notice(b.at);
          onBallRested?.call();
        }
      case BallEvent.landed:
        onBallBounced?.call(true);
      case BallEvent.bounced:
        onBallBounced?.call(false);
      case BallEvent.contact:
        _meet(b);
      case null:
        break;
    }
    if (_rallyLater case final later?) {
      if (_clockSeconds > later.until) {
        _rallyLater = null;
      } else if (b.mode == BallMode.lying &&
          !b.charging &&
          _canPlay(later.bug)) {
        // Down again: off it goes after it.
        _rallyLater = null;
        later.bug.wander
          ..endCheer()
          ..dropEverything()
          ..playing = true;
        _rallier = later.bug;
        _rallyNode = later.node;
        _rallyHurry = BallGame.scamper;
        _rallyUntil =
            _clockSeconds + _chaseTime(_walkFrom(later.bug, later.node));
      }
    }
    final c = _rallier;
    if (c == null) return;
    if (!_canPlay(c)) return _endRally();
    if (_headerIn case final left?) {
      _headerIn = left - dt;
      if (_headerIn! <= 0) {
        _headerIn = null;
        _header(c, b);
      }
      return;
    }
    // Knocked back, it waits for the player.
    if (b.hit) return;
    final w = c.wander;
    if (!_rallySent) {
      // Off on a walk of its own, it turns to go after the ball at once.
      if (w.cheering != null) return;
      _rallySent = true;
      final node = _rallyNode;
      if (!w.visit(
        b.mode == BallMode.shot ? _rallyLook : b.at,
        stay: (BallGame.chaseFor, BallGame.chaseFor),
        prefer: [?node],
        hurry: reduceMotion ? 1 : _rallyHurry,
      )) {
        return _endRally();
      }
      return;
    }
    if (_clockSeconds > _rallyUntil) return _endRally();
    if (b.contactIn case final left?) {
      // On its way to meet it: the ball runs a touch quicker or slower so
      // they get there together, and the bug springs for it just in time.
      final move = _rallyMove ?? _defaultMove(c, b.touch);
      final lead = move.contactAt;
      // Held up on the way (someone to get by), it runs faster to make it.
      if (w.travelling &&
          !reduceMotion &&
          w.arrivesIn + lead + BallGame.settleFor >
              left / BallGame.planSlack(b.touch)) {
        w.hurryUp(1 + BallGame.catchUp * dt, most: BallGame.sprintFor(b.touch));
      }
      // (There but still beaming at something else, it holds back.)
      // (There and waiting, it comes on a little quicker, so the bug isn't
      // left standing about under it.)
      final want = w.travelling
          ? left / math.max(0.01, w.arrivesIn + lead + BallGame.settleFor / 2)
          : !_sprung && w.cheering != null
          ? b.paceFloor
          : !_sprung
          ? left / math.max(0.01, lead + BallGame.settleFor)
          : 1.0;
      final goal = want.clamp(b.paceFloor, Ball.paceMost);
      b.pace += (goal - b.pace) * math.min(1.0, dt * BallGame.paceEase);
      final node = _rallyNode == null ? null : map.node(_rallyNode!);
      final there =
          !w.travelling ||
          (node != null && (w.at - node.at).distance <= BallGame.standSlack);
      // Waiting for it, it watches it come.
      if (!_sprung && there && !w.travelling && w.cheering == null) {
        w.faceToward(b.at);
      }
      if (!_sprung && there && w.cheering == null && left / b.pace <= lead) {
        _sprung = true;
        _rallyMove = move;
        c.strike(_rallyFacing, move);
      }
      return;
    }
    if (b.mode == BallMode.shot || w.travelling || w.cheering != null) return;
    // There: it knocks it up from the moss with the move that reaches it
    // best from where it stands (a kick in front, a tail smack behind).
    final gap = (w.at - b.at).distance;
    final moves = c.stage.ballMovesFor(BallTouch.rest);
    if (moves.isEmpty) return _endRally();
    final near = [
      for (final m in moves)
        if (gap <= _reachOf(c, m).abs() + BallGame.reachSlack) m,
    ];
    if (near.isEmpty) return _endRally();
    // The one that reaches nearest where it lies (or, within a little of
    // that, any of them by their weights).
    double off(BallMove m) => (_reachOf(c, m).abs() - gap).abs();
    final best = near.map(off).reduce(math.min);
    final move = _pickMove([
      for (final m in near)
        if (off(m) <= best + BallGame.reachSlack) m,
    ]);
    final toward = b.at.dx < w.at.dx ? Facing.left : Facing.right;
    _rallyMove = move;
    c.strike(move.backwardOn(c.stage) ? _otherWay(toward) : toward, move);
    _headerIn = reduceMotion && move.steps.isEmpty ? 0 : move.contactAt;
  }

  static Facing _otherWay(Facing f) =>
      f == Facing.right ? Facing.left : Facing.right;

  /// One of [moves], by their weights.
  BallMove _pickMove(List<BallMove> moves) {
    var at = _ballRandom.nextDouble() * moves.fold(0.0, (t, m) => t + m.weight);
    for (final m in moves) {
      at -= m.weight;
      if (at <= 0) return m;
    }
    return moves.last;
  }

  /// The move [c] plays [touch] with when none was planned: its first
  /// that reaches in front of it (a kick), else its first.
  BallMove _defaultMove(CritterSprite c, BallTouch touch) {
    final moves = c.stage.ballMovesFor(touch);
    if (moves.isEmpty) return c.stage.ballMoves.last;
    return moves.firstWhere(
      (m) => !m.backwardOn(c.stage),
      orElse: () => moves.first,
    );
  }

  void _endRally() {
    _rallyLater = null;
    _rallier?.wander.playing = false;
    _rallier = null;
    _rallyNode = null;
    _rallySent = false;
    _headerIn = null;
    _sprung = false;
    _rallyMove = null;
  }

  /// The ball's got to where it meets the bug: if the bug's there and has
  /// sprung for it, it's played (headed or kicked up); if not, it stops
  /// there, for the bug to knock up from the moss once it comes.
  void _meet(Ball b) {
    final c = _rallier;
    final sprung = _sprung;
    _sprung = false;
    final node = _rallyNode == null ? null : map.node(_rallyNode!);
    if (c != null &&
        sprung &&
        c.wander.cheering != null &&
        node != null &&
        (c.wander.at - node.at).distance <= BallGame.standSlack) {
      final touch = b.touch;
      final move = _rallyMove ?? _defaultMove(c, touch);
      _header(c, b, kick: touch != BallTouch.header || move.steps.isNotEmpty);
      onBallTouched?.call(touch, move);
      return;
    }
    b.stopHere();
    if (b.mode == BallMode.lying) onGardenChanged?.call(gardenNow);
    if (c != null) {
      // Not there in time: it goes after it where it lies, at its own pace.
      _rallySent = false;
      _rallyHurry = BallGame.scamper;
      _rallyUntil = math.max(
        _rallyUntil,
        _clockSeconds +
            BallGame.chaseSlack +
            math.max(
              BallGame.chaseFor,
              (c.wander.at - b.at).distance *
                  BallGame.detour /
                  (Wander.speed * BallGame.scamper * BallGame.chasePace),
            ),
      );
    }
  }

  /// [c] heads or kicks the ball back ([Ball.knock]): it flies off and
  /// comes to rest by a path node nearby ([kick]: toward the front), and
  /// the return counts toward a game.
  void _header(CritterSprite c, Ball b, {bool kick = true}) {
    c.wander.cheering?.strikeNow();
    double off(PathNode n) {
      final d = (n.at - b.at).distance;
      return d < BallGame.hitNear
          ? BallGame.hitNear - d
          : math.max(0.0, d - BallGame.hitFar);
    }

    // Where the bug can walk to it straight (not round by the stairs),
    // unless there's nowhere like that.
    var all = [
      for (final n in _ballSpots)
        if (_walkFrom(c, n.id) <=
            (n.at - c.wander.at).distance * BallGame.detour +
                BallGame.detourSlack)
          n,
    ];
    // (Back where it was thrown from, it's gone over any wall once
    // already.)
    final home = _thrownFrom;
    if (all.isEmpty || home != null) all = _ballSpots;
    // Back to where it was thrown from, if it was; else as far as it
    // should go (with none that far, the nearest to it).
    final best = all.isEmpty ? 0.0 : all.map(off).reduce(math.min);
    var spots = [
      for (final n in all)
        if (home != null
            ? (n.at - b.at).distance >= BallGame.backLeast
            : off(n) <= best + 4)
          n.at,
    ];
    if (spots.isEmpty) spots = [for (final n in all) n.at];
    if (kick && spots.length > 1) {
      // Kicked, it flies on the way the kick (or the tail) sends it: away
      // from the bug, not back through it.
      final way = b.at - c.wander.at;
      final len = way.distance;
      if (len > 0) {
        final away = [
          for (final p in spots)
            if ((p - b.at).distance > 0 &&
                ((p.dx - b.at.dx) * way.dx + (p.dy - b.at.dy) * way.dy) /
                        ((p - b.at).distance * len) >=
                    BallGame.awayFrom)
              p,
        ];
        if (away.isNotEmpty) spots = away;
      }
    }
    if (home != null && spots.isNotEmpty) {
      // Back to the thrower: the spots nearest where it came from.
      final nearest = spots.map((p) => (p - home).distance).reduce(math.min);
      spots = [
        for (final p in spots)
          if ((p - home).distance <= nearest + BallGame.backSpread) p,
      ];
    } else if (kick && spots.isNotEmpty) {
      // Kicked, it comes your way: toward the front of the jar (or, with
      // nowhere much that way, as near the front as it can).
      double ahead(ui.Offset p) {
        final d = (p - b.at).distance;
        return d == 0 ? 0 : (p.dy - b.at.dy) / d;
      }

      final toward = [
        for (final p in spots)
          if (ahead(p) >= BallGame.kickAhead) p,
      ];
      if (toward.isNotEmpty) {
        spots = toward;
      } else {
        final most = spots.map(ahead).reduce(math.max);
        spots = [
          for (final p in spots)
            if (ahead(p) >= most - 0.2) p,
        ];
      }
    }
    final over = spots.isEmpty
        ? b.at
        : spots[_ballRandom.nextInt(spots.length)];
    b.knock(over, still: reduceMotion);
    _rallySent = false;
    for (final o in critterSprites) {
      if (!identical(o, c)) o.wander.notice(b.at);
    }
    onBallReturned?.call(c);
    final count = (_returns[c] ?? 0) + 1;
    if (count < BallGame.returns) {
      _returns[c] = count;
      return;
    }
    _returns.remove(c);
    final i = critterSprites.indexOf(c);
    final n = i < 0 ? null : _nurslings[i];
    if (n == null) return;
    if (!n.stats.full(Stat.happy) && n.rested(gardenTime, BallGame.rest)) {
      final before = n.stats.blocks(Stat.happy);
      _nurslings[i] = n.jumped(gardenTime, Stat.happy);
      if (_nurslings[i]!.stats.blocks(Stat.happy) > before) {
        onStatFilled?.call(c, Stat.happy);
      }
      onNurseryChanged?.call(nursery!);
    }
    onBallGame?.call(c);
  }

  /// The path nodes the ball may land or rest by: on the moss and
  /// in no wall.
  List<PathNode> get _ballSpots => [
    for (final n in walkMap.openNodes)
      if (MossEdges.contains(n.at) &&
          !map.occluders.any((o) => o.contains(n.at)))
        n,
  ];

  // --- Hide and seek (`docs/hide-and-seek-plan.md`) ----------------------

  /// The game of hide and seek under way, or null.
  HideAndSeek? get hideAndSeek => _seek;
  HideAndSeek? _seek;

  /// The bug playing it, or null.
  CritterSprite? get seeker => _seek == null ? null : _seeker;
  CritterSprite? _seeker;

  /// Where it's hiding this round, or null.
  HidingSpot? get hidingSpot => _spot;
  HidingSpot? _spot;

  /// Where it hid last round, so it never hides there twice running.
  ui.Offset? _lastSpot;

  /// Whether a spot is being found (it reads its masks first).
  bool _findingSpot = false;

  /// The hiding's chances: which spot, which way it faces.
  math.Random seekRandom = math.Random();

  /// Called as the game moves on to a new phase (or ends), so the screen
  /// can cover the player's eyes and say what to do.
  void Function()? onSeekChanged;

  /// Called as a game ends: [won] if every round was found, [filled] if
  /// that filled a block of [HideAndSeek.stat].
  void Function(CritterSprite bug, {required bool won, required bool filled})?
  onSeekEnded;

  /// Whether [c] can play hide and seek now: being raised, out of its egg,
  /// on the ground and not busy, and not in a rally with the ball.
  bool canSeek(CritterSprite c) {
    final n = nurslingOf(c);
    if (n == null || c.egg != null || n.isEggIn(c.type)) return false;
    return c.wander.canJoinGame &&
        !identical(_rallier, c) &&
        !_firstFlightsDue.contains(c) &&
        !identical(c, sleeper);
  }

  // --- hide and seek's invitation ---

  /// Whether a bug may ask to play now: the screen opens it when no tool,
  /// card or sheet is up (off, as in tests, nobody asks).
  bool invitesOpen = false;

  /// The bug asking to play hide and seek (peekaboo, [Wander.invite], with
  /// peeking eyes in its bubble), or null. A tap on it starts a game.
  CritterSprite? get seekInviter => _inviter;
  CritterSprite? _inviter;
  double _inviteLeft = 0;
  double? _untilInvite;

  /// How long between a bug's asks, seconds (least and most), and how long
  /// one asks before it gives up.
  static const inviteEvery = (45.0, 120.0), inviteFor = 40.0;

  /// The invitation's chances.
  late final _inviteRandom = ambientRandom(23);

  double _inviteWait() =>
      inviteEvery.$1 +
      _inviteRandom.nextDouble() * (inviteEvery.$2 - inviteEvery.$1);

  /// Called as a bug starts asking to play, or stops.
  void Function(CritterSprite? bug)? onSeekInvite;

  /// Whether [c] would ask to play: it [canSeek], isn't hungry, has rested
  /// since its last game ([HideAndSeek.rest]), isn't full of Friends, and
  /// there's something grown or built to hide behind.
  bool wantsToSeek(CritterSprite c) {
    if (!canSeek(c) || isHungry(c)) return false;
    final n = nurslingOf(c);
    if (n == null || !n.seekRested(gardenTime, HideAndSeek.rest)) return false;
    if (n.stats.blocks(HideAndSeek.stat) >= Stats.most) return false;
    return _hasCover;
  }

  bool get _hasCover =>
      plantSprites.any(
        (p) => !p.plant.isSeed && p.shown >= p.type.stages.length - 1,
      ) ||
      thingSprites.any((t) => t.building == null);

  /// Whether the garden wants nothing of the player just now: nothing to
  /// water, rake, trim or mist. Hide and seek is for then.
  bool get allTended =>
      !anyToWater && !anyToRake && !anyToTrim && !anyWantsMisting;

  void _updateInvite(double dt) {
    if (_inviter case final c?) {
      _inviteLeft -= dt;
      if (_inviteLeft <= 0 ||
          _seek != null ||
          !invitesOpen ||
          !critterSprites.contains(c) ||
          !wantsToSeek(c)) {
        _endInvite();
      }
      return;
    }
    if (_seek != null || !invitesOpen) return;
    final left = (_untilInvite ??= _inviteWait()) - dt;
    _untilInvite = left;
    if (left > 0) return;
    _untilInvite = _inviteWait();
    if (!allTended) return;
    final c = critterSprites.where(wantsToSeek).firstOrNull;
    if (c == null) return;
    _inviter = c;
    _inviteLeft = inviteFor;
    c.wander.invite = true;
    onSeekInvite?.call(c);
  }

  /// The next ask comes at the next frame, if a bug would (tests).
  void inviteSoon() => _untilInvite = 0;

  /// The bug stops asking (it's playing, or gave up).
  void _endInvite() {
    final c = _inviter;
    if (c == null) return;
    c.wander.invite = false;
    _inviter = null;
    _untilInvite = _inviteWait();
    onSeekInvite?.call(null);
  }

  /// Starts a game with [bug] (or the first bug that [canSeek]): it hides
  /// at once while the player's eyes are covered. Returns why it can't,
  /// or null once it's started.
  Future<String?> startHideAndSeek([CritterSprite? bug]) async {
    if (!isLoaded) return 'Not yet';
    if (_seek != null) return 'Already playing';
    final c = bug ?? critterSprites.where(canSeek).firstOrNull;
    if (c == null || !canSeek(c)) return 'Nobody can play just now';
    final game = HideAndSeek();
    final spot = await _findSpot(c, game.band);
    if (spot == null) return 'Grow some plants to hide behind';
    if (!canSeek(c) || _seek != null) return 'Nobody can play just now';
    if (!c.wander.joinGame()) return 'Nobody can play just now';
    _endInvite();
    _seek = game;
    _seeker = c;
    _hideAt(c, spot);
    onSeekChanged?.call();
    return null;
  }

  /// Ends the game now, filling nothing (a tool taken out, the shop
  /// opened).
  void stopHideAndSeek() {
    final g = _seek;
    if (g == null) return;
    g.stop();
    _endSeek();
  }

  void _hideAt(CritterSprite c, HidingSpot spot) {
    _spot = spot;
    _lastSpot = spot.foot;
    c.wander.hideAt(spot.foot, spot.facing);
    _seek!.hid();
  }

  /// Each frame: the game's clock, a new hiding spot each round, and the
  /// end.
  void _updateSeek(double dt) {
    final g = _seek, c = _seeker;
    if (g == null || c == null) return;
    if (!critterSprites.contains(c)) {
      g.stop();
      _endSeek();
      return;
    }
    final before = g.phase;
    if (g.wantsHiding && !_findingSpot) {
      _findingSpot = true;
      _findSpot(c, g.band).then((spot) {
        _findingSpot = false;
        if (!identical(_seek, g) || !g.wantsHiding) return;
        if (spot == null) {
          // Nowhere left to hide (a plant moved?): the game's over.
          g.stop();
          _endSeek();
          return;
        }
        _hideAt(c, spot);
      });
    }
    final count = g.counting;
    final into = g.phaseTime;
    g.update(dt);
    // You feel it scurry off while your eyes are covered.
    if (g.scurriedSince(into)) onSeekScurry?.call();
    _updateShakes(dt);
    // One tell at a time, the plainest due.
    if (g.takeTells().firstOrNull case final tell?) _playTell(c, tell);
    if (g.phase == before) {
      // Counting down, the screen shows each number.
      if (g.eyesCovered && g.counting != count) onSeekChanged?.call();
      return;
    }
    if (g.phase == SeekPhase.done) {
      _endSeek();
    } else {
      onSeekChanged?.call();
    }
  }

  /// The game's over: the bug goes back to its day, and a game whose every
  /// round was found fills a block of [HideAndSeek.stat] if it's rested.
  void _endSeek() {
    final g = _seek, c = _seeker;
    _seek = null;
    _seeker = null;
    _spot = null;
    _lastSpot = null;
    for (final t in _shakes.keys) {
      t.wobble = 0;
    }
    _shakes.clear();
    if (g == null || c == null) return;
    c.wander.leaveGame();
    var filled = false;
    final i = critterSprites.indexOf(c);
    final n = i < 0 ? null : _nurslings[i];
    if (g.won && n != null) {
      const stat = HideAndSeek.stat;
      if (!n.stats.full(stat) && n.seekRested(gardenTime, HideAndSeek.rest)) {
        final blocks = n.stats.blocks(stat);
        _nurslings[i] = n.sought(gardenTime, stat);
        filled = _nurslings[i]!.stats.blocks(stat) > blocks;
        if (filled) onStatFilled?.call(c, stat);
        onNurseryChanged?.call(nursery!);
      }
    }
    onSeekChanged?.call();
    onSeekEnded?.call(c, won: g.won, filled: filled);
  }

  /// Called as the bug scurries off to hide, a step at a time, while your
  /// eyes are covered ([HideAndSeek.scurriedSince]), for the screen's
  /// haptics.
  void Function()? onSeekScurry;

  /// Called as the hiding bug gives itself away ([SeekTell]), for the
  /// screen's haptics.
  void Function(SeekTell tell)? onSeekTell;

  /// Plays [tell] for the hiding [c]: what it's behind rustles (a wall
  /// has nothing to rustle, so its antennae twitch instead), or it plays
  /// its tell itself ([Wander.tell]); a giggle or a peek also rustles what
  /// it's behind, and the other bugs near turn to look.
  void _playTell(CritterSprite c, SeekTell tell) {
    final spot = _spot;
    if (spot == null || !c.wander.hiding) return;
    final behind = spot.behind;
    if (tell == SeekTell.rustle) {
      if (behind == null) {
        c.wander.tell(SeekTell.antennae);
      } else {
        _rustle(behind);
      }
      onSeekTell?.call(tell);
      return;
    }
    if (!c.wander.tell(tell, side: _peekSide(spot))) return;
    if (tell == SeekTell.giggle || tell == SeekTell.peek) {
      if (behind != null) _rustle(behind);
      for (final o in critterSprites) {
        if (!identical(o, c)) o.wander.notice(spot.foot);
      }
    }
    onSeekTell?.call(tell);
  }

  /// The way a bug at [spot] peeks out: away from the middle of what it's
  /// behind, or the way it faces behind a wall.
  static int _peekSide(HidingSpot spot) {
    final middle = switch (spot.behind) {
      final PlantSprite p => p.foot.dx,
      final ThingSprite t => t.foot.dx,
      _ => null,
    };
    if (middle == null || (spot.foot.dx - middle).abs() < 1) {
      return spot.facing == Facing.left ? -1 : 1;
    }
    return spot.foot.dx < middle ? -1 : 1;
  }

  /// [what] (a plant or a thing) rustles: a plant shivers
  /// ([PlantSprite.rustle]), a thing shakes a pixel either way
  /// ([thingShake]). Not with Reduce Motion.
  void _rustle(Object what) {
    if (reduceMotion) return;
    switch (what) {
      case final PlantSprite p:
        p.rustle();
      case final ThingSprite t:
        _shakes[t] = 0;
    }
  }

  /// Things shaking, and how long they've shaken, seconds.
  final _shakes = <ThingSprite, double>{};

  /// How long a thing shakes, and how often it swaps sides.
  static const thingShake = 0.5, thingShakeEvery = 0.06;

  void _updateShakes(double dt) {
    for (final t in [..._shakes.keys]) {
      final time = _shakes[t]! + dt;
      if (time >= thingShake || t.building != null) {
        _shakes.remove(t);
        t.wobble = 0;
      } else {
        _shakes[t] = time;
        t.wobble = (time / thingShakeEvery).floor().isEven ? 1 : -1;
      }
    }
  }

  /// The puffs' chances.
  late final _puffRandom = ambientRandom(17);

  /// A missed tap at [at] (art pixels) stirs what it lands on: a plant or
  /// a thing rustles ([_rustle]), bare moss puffs ([SeekPuff]).
  void _stirAt(ui.Offset at) {
    if (reduceMotion) return;
    if (plantAt(at) case final p?) return _rustle(p);
    for (final t in thingSprites) {
      if (((t.foot - t.kind.foot) & t.kind.size).contains(at)) {
        return _rustle(t);
      }
    }
    if (MossEdges.contains(at)) {
      world.add(
        SeekPuff(
          at,
          random: _puffRandom,
          colors: specksAt(at) ?? SeekPuff.colors,
        ),
      );
    }
  }

  /// A tap at [screenPoint] while playing: on the bug, or on what it's
  /// hiding behind, finds it (it jumps out and beams); anywhere else says
  /// how near it was, and stirs what it lands on ([_stirAt]). Null when it isn't being looked for (counting, or
  /// just found).
  SeekTap? seekTap(ui.Offset screenPoint) {
    final g = _seek, c = _seeker, f = fit;
    if (g == null || c == null || f == null) return null;
    if (g.phase != SeekPhase.seeking) return null;
    final at = f.toArt(screenPoint);
    final behind = _spot?.behind;
    final onIt =
        identical(critterAt(at), c) ||
        (behind is PlantSprite && identical(plantAt(at), behind)) ||
        (behind is ThingSprite &&
            ((behind.foot - behind.kind.foot) & behind.kind.size).contains(at));
    final middle = c.at - ui.Offset(0, c.stage.size.height / 2);
    final result = g.tap(onIt: onIt, distance: (at - middle).distance);
    if (result != SeekTap.found) _stirAt(at);
    if (result == SeekTap.found) {
      // It jumps out toward the nearest path node (the way out every
      // hiding spot has, `_canHideAt`), sparks and hearts bursting.
      final from = c.at;
      final node = walkMap.openNodes.reduce(
        (a, b) => (a.at - from).distance <= (b.at - from).distance ? a : b,
      );
      c.wander.jumpOut(
        node.at,
        toward: at.dx < from.dx ? Facing.left : Facing.right,
      );
      if (!reduceMotion) {
        world.add(
          FoundBurst(
            from - ui.Offset(0, c.stage.size.height * 0.3),
            c,
            random: _puffRandom,
          ),
        );
      }
      for (final o in critterSprites) {
        if (!identical(o, c)) o.wander.notice(c.at);
      }
      onSeekChanged?.call();
    }
    return result;
  }

  /// Where [c] could hide now, each scored by how much of it would be
  /// covered ([HidingSpots.coverage]).
  Future<List<HidingSpot>> hidingSpotsFor(CritterSprite c) async {
    final covers = await _seekCovers();
    final stage = c.stage;
    final pose = stage.cellOf(Facing.right, CritterPose.hide);
    final right = await _maskOf(
      stage.look.sprite,
      ui.Offset(pose * stage.size.width, 0) & stage.size,
    );
    final masks = {Facing.right: right, Facing.left: right.mirrored()};
    final feet = <ui.Offset>[
      for (final cover in covers)
        if (cover.owner case final PlantSprite p) ...HidingSpots.around(p.foot),
      for (final cover in covers)
        if (cover.owner case final ThingSprite t) ...HidingSpots.around(t.foot),
      for (final o in map.occluders)
        for (var x = o.bounds.left + 8; x < o.bounds.right - 8; x += 16)
          for (final dy in HidingSpots.behindBy) ui.Offset(x, o.baseY - dy),
    ];
    final out = <HidingSpot>[];
    for (final foot in feet) {
      final facing = seekRandom.nextBool() ? Facing.left : Facing.right;
      final anchor = stage.footFacing(facing);
      if (!_canHideAt(c, foot, anchor, stage.size)) continue;
      final (:share, :behind) = HidingSpots.coverage(
        masks[facing]!,
        anchor,
        foot,
        map.sortRowAt(foot),
        covers,
      );
      out.add(
        HidingSpot(foot: foot, facing: facing, covered: share, behind: behind),
      );
    }
    return out;
  }

  Future<HidingSpot?> _findSpot(CritterSprite c, (double, double) band) async =>
      HidingSpots.pick(await hidingSpotsFor(c), band, seekRandom);

  /// Whether [c] may hide with its feet at [foot] (its frame [size] with
  /// its feet at [anchor]): on the moss and in no wall, clear of the other
  /// bugs and of where it hid last, all of it on screen below the top row,
  /// and with a straight way out to its nearest path node that crosses no
  /// wall.
  bool _canHideAt(
    CritterSprite c,
    ui.Offset foot,
    ui.Offset anchor,
    ui.Size size,
  ) {
    if (!MossEdges.contains(foot)) return false;
    if (map.occluders.any((o) => o.contains(foot))) return false;
    for (final o in critterSprites) {
      if (!identical(o, c) && (o.at - foot).distance < hideApart) return false;
    }
    if (_lastSpot case final last? when (last - foot).distance < hideApart) {
      return false;
    }
    if (fit case final f?) {
      final v = f.visible;
      final keep = seekTopKeep / f.zoom, bottom = seekBottomKeep / f.zoom;
      final body = (foot - anchor) & size;
      if (body.left < v.left ||
          body.right > v.right ||
          body.top < v.top + keep ||
          foot.dy > v.bottom - bottom) {
        return false;
      }
    }
    final node = map.node(c.wander.nearestNode(foot)).at;
    final steps = ((node - foot).distance / 2).ceil();
    for (var s = 1; s < steps; s++) {
      final p = ui.Offset.lerp(foot, node, s / steps)!;
      if (map.occluders.any((o) => o.contains(p))) return false;
    }
    return true;
  }

  /// How far a hiding bug keeps from the other bugs and from where it hid
  /// last, art pixels.
  static const hideApart = 20.0;

  /// The screen's top row (the bank, the field book) and the hint over
  /// the bottom, in logical pixels: no bug hides under them.
  static const seekTopKeep = 100.0, seekBottomKeep = 70.0;

  /// What may cover a hiding bug: each grown plant and built thing as it's
  /// painted, and the walls.
  Future<List<Cover>> _seekCovers() async {
    final out = <Cover>[];
    for (final p in plantSprites) {
      final type = p.type, last = type.stages.length - 1;
      if (p.plant.isSeed || p.shown < last) continue;
      final look = type.looks[type.lookOf(last, p.bitten)];
      final image = await images.load(look.sprite);
      final mask = await _maskOf(
        look.sprite,
        ui.Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
      );
      out.add(Cover(mask, p.foot - type.foot, p.foot.dy, owner: p));
    }
    for (final t in thingSprites) {
      if (!t.ready) continue;
      final k = t.kind, i = math.max(0, k.frames.indexOf('rest'));
      final mask = await _maskOf(
        k.sheet,
        ui.Offset(i * k.size.width, 0) & k.size,
      );
      out.add(Cover(mask, t.foot - k.foot, t.foot.dy, owner: t));
    }
    for (final o in map.occluders) {
      out.add(
        Cover(
          _wallMasks[o.id] ??= PixelMask.where(o.bounds, o.contains),
          o.bounds.topLeft,
          o.baseY,
        ),
      );
    }
    return out;
  }

  final _wallMasks = <String, PixelMask>{};

  /// [cell] of image [file]'s painted pixels, read once.
  Future<PixelMask> _maskOf(String file, ui.Rect cell) async {
    final key = '$file ${cell.left} ${cell.top} ${cell.width} ${cell.height}';
    if (_masks[key] case final m?) return m;
    final image = await images.load(file);
    final rgba = _pixelsOf[file] ??= await _rgba(image);
    return _masks[key] = PixelMask.fromRgba(rgba, image.width, cell);
  }

  final _masks = <String, PixelMask>{};
  final _pixelsOf = <String, Uint8List>{};

  /// Whether [c] can play ball: being raised, out of its egg, on the
  /// ground and not busy. (A tired or full one still plays; its game just
  /// fills no Happy.)
  bool _canPlay(CritterSprite c) {
    final i = critterSprites.indexOf(c);
    final n = i < 0 ? null : _nurslings[i];
    if (n == null || c.egg != null || n.isEggIn(c.type)) return false;
    final w = c.wander;
    return !w.flying &&
        !w.inGame &&
        !w.grazing &&
        !w.jumping &&
        !w.tucking &&
        w.fluttering == null &&
        !w.holding &&
        w.gathering == null &&
        !_firstFlightsDue.contains(c);
  }

  /// How long a bug gets to go [walk] far after a ball lying still.
  double _chaseTime(double walk) =>
      BallGame.chaseSlack +
      math.max(
        BallGame.chaseFor,
        walk.isFinite
            ? walk / (Wander.speed * BallGame.scamper * BallGame.chasePace)
            : 0,
      );

  /// With no bug to play now, the nearest that's only up in the air
  /// (flying or trying its wings) and can once it's down.
  CritterSprite? _playsLater(Ball b) {
    final up = [
      for (final (i, c) in critterSprites.indexed)
        if (_nurslings[i] case final n?
            when c.egg == null &&
                !n.isEggIn(c.type) &&
                !_firstFlightsDue.contains(c) &&
                (c.wander.flying || c.wander.fluttering != null))
          c,
    ];
    if (up.isEmpty) return null;
    double gap(CritterSprite c) => (c.wander.at - b.at).distance;
    return up.reduce((a, c) => gap(c) < gap(a) ? c : a);
  }

  /// The bug to play with: the one already playing, else the nearest that
  /// [_canPlay] and isn't walking somewhere, else the nearest walking.
  CritterSprite? _pickPlayer(Ball b) {
    final r = _rallier;
    if (r != null && _canPlay(r)) return r;
    CritterSprite? best;
    var gap = double.infinity;
    for (final c in critterSprites) {
      if (!_canPlay(c)) continue;
      final d =
          (c.wander.at - b.at).distance + (c.wander.travelling ? 1000 : 0);
      if (d < gap) {
        gap = d;
        best = c;
      }
    }
    return best;
  }

  /// How far ahead of [c]'s feet (facing right; behind if negative) the
  /// ball's middle is as [move] meets it: on the top of its head for a
  /// header, else just off the point it reaches ([BallMove.reach]: the
  /// kicking foot's tip, the tail's), at least [BallGame.beside].
  double _reachOf(CritterSprite c, BallMove move) {
    if (move.touches.contains(BallTouch.header) && move.steps.isEmpty) {
      return c.stage.headFrom(Facing.right).dx;
    }
    final a = move.aheadOn(c.stage);
    final out = math.max(
      BallGame.beside,
      a.abs() + Ball.radius + BallGame.besideGap,
    );
    return a < 0 ? -out : out;
  }

  /// How far from the ball a finger still picks it up, in art pixels (at
  /// least half a finger's width).
  static const ballGrab = 12.0;

  /// Whether a finger at [screenPoint] is on the ball.
  bool ballAtScreen(ui.Offset screenPoint) {
    final f = fit, b = _ball;
    if (f == null || b == null || !isLoaded) return false;
    final at = f.toArt(screenPoint);
    // Flying, it's a little easier to catch.
    final grab =
        math.max(ballGrab, CritterSprite.minTapSize / 2 / f.zoom) *
        (b.flying ? flyingGrab : 1);
    return (at - b.middle).distance <= grab;
  }

  /// Throws the ball with [power] (0 to 1), if it's lying, or on its way
  /// back from a bug ([Ball.catchable]): to beside a path node as far from it as the power
  /// says ([BallGame.reachOf]), where the bug to play with
  /// ([_pickPlayer]) scampers to head it back: the way [aim] points (a
  /// direction on the moss; it lands by the spot nearest that far that
  /// way, [_aimedNode], wherever the bug is), or with none toward the
  /// bug's side ([BallGame.towardBug]). Returns whether it threw it.
  bool throwBall({double power = 0.3, ui.Offset? aim}) {
    final b = _ball;
    if (b == null || !b.catchable) return false;
    final c = _pickPlayer(b);
    final later = c == null ? _playsLater(b) : null;
    // Whatever it was looking at, the ball's better: the throw's planned
    // for it to set off at once.
    c?.wander.dropEverything();
    final taken = c?.wander.claimed ?? <String>{};
    // As far from where it is as the power says, any way.
    final reach = BallGame.reachOf(power);
    // Where the bug can get by a short walk: not the long way round
    // through the stairs.
    final walks = <String, double>{
      if (c != null)
        for (final n in _ballSpots) n.id: _walkFrom(c, n.id),
    };
    final shortWalk = reach * BallGame.detour + BallGame.detourSlack;
    var free = [
      for (final n in _ballSpots)
        if (!taken.contains(n.id) &&
            (n.at - b.at).distance >= BallGame.least &&
            (walks[n.id] ?? 0) <= shortWalk)
          n,
    ];
    if (free.isEmpty) {
      free = [
        for (final n in _ballSpots)
          if (!taken.contains(n.id) && (n.at - b.at).distance >= BallGame.least)
            n,
      ];
    }
    if (aim == null && c != null) {
      // Not aimed, it goes the bug's way, if there's anywhere that way.
      final way = c.wander.at - b.at;
      if (way.distance >= BallGame.beside) {
        final toward = [
          for (final n in free)
            if (_cosOf(n.at - b.at, way) >= BallGame.towardBug) n,
        ];
        if (toward.isNotEmpty) free = toward;
      }
    }
    double off(PathNode n) => ((n.at - b.at).distance - reach).abs();
    var spots = [
      for (final n in free)
        if (off(n) <= BallGame.spread) n,
    ];
    if (spots.isEmpty && free.isNotEmpty) {
      // None that far: the nearest to it.
      final best = free.map(off).reduce(math.min);
      spots = [
        for (final n in free)
          if (off(n) <= best + 4) n,
      ];
    }
    if (spots.isEmpty && c != null) {
      // Nowhere at all: right by the bug.
      spots = [
        for (final n in _ballSpots)
          if (n.id == c.wander.node) n,
      ];
    }
    if (spots.isEmpty) return false;
    var node = spots[_ballRandom.nextInt(spots.length)];
    _Touch? plan;
    final aimed = aim == null ? null : _aimedNode(b, power, aim, taken);
    if (aimed != null) {
      // Aimed, it goes just where the marker said: the bug meets it on
      // the move if it can get there, else the ball rolls on slowly for
      // it or waits there.
      node = aimed;
      if (c != null && !reduceMotion) {
        walks[node.id] ??= _walkFrom(c, node.id);
        final options = _touchesAt(c, b, node, power);
        if (options.isEmpty) {
          plan = _slowRoll(c, b, node, power);
        } else {
          var pick =
              _ballRandom.nextDouble() *
              options.fold(0.0, (sum, o) => sum + o.weight);
          plan = options.last;
          for (final o in options) {
            pick -= o.weight;
            if (pick <= 0) {
              plan = o;
              break;
            }
          }
        }
      }
    } else if (c != null && !reduceMotion) {
      // Wherever it goes is up to chance, so it goes where the bug can get
      // to it on the move: about as far as the power says (a little further
      // either way if that's what it takes), a spot it can meet it at.
      final near = [
        for (final n in free)
          if (off(n) <= BallGame.spread * 2) n,
      ];
      final meets = {for (final n in near) n: _touchesAt(c, b, n, power)};
      if (meets.values.every((m) => m.isEmpty)) {
        // Too far for it any of those ways: the ball goes nearer it, as
        // near as far as the power says as it can get to in time.
        near.clear();
        for (final n in [...free]..sort((a, b) => off(a).compareTo(off(b)))) {
          final ways = _touchesAt(c, b, n, power);
          if (ways.isEmpty) continue;
          near.add(n);
          meets[n] = ways;
          if (near.length >= BallGame.nearerSpots) break;
        }
      }
      // Each spot as likely as the ways it can be met there (so a hard
      // throw's likelier to come down where it can be headed), the ones
      // just as far as the power says twice as likely.
      // And the less it'd stand about waiting there (it runs to meet it,
      // rather than standing under a lob), the likelier.
      double weightOf(PathNode n) =>
          meets[n]!.fold(0.0, (sum, o) => sum + o.weight) *
          (off(n) <= BallGame.spread ? 1 : 0.5) *
          BallGame.waitWeight(meets[n]!.map((o) => o.wait).reduce(math.min));
      var pool = [
        for (final n in near)
          if (meets[n]!.isNotEmpty) n,
      ];
      // Where it can run to straight, not round by the stairs, if any.
      final straight = [
        for (final n in pool)
          if ((walks[n.id] ?? double.infinity) <=
              (n.at - c.wander.at).distance * BallGame.detour +
                  BallGame.detourSlack)
            n,
      ];
      if (straight.isNotEmpty) pool = straight;
      if (pool.isNotEmpty) {
        var at =
            _ballRandom.nextDouble() *
            pool.fold(0.0, (t, n) => t + weightOf(n));
        node = pool.last;
        for (final n in pool) {
          at -= weightOf(n);
          if (at <= 0) {
            node = n;
            break;
          }
        }
        final options = meets[node]!;
        var pick =
            _ballRandom.nextDouble() *
            options.fold(0.0, (sum, o) => sum + o.weight);
        plan = options.last;
        for (final o in options) {
          pick -= o.weight;
          if (pick <= 0) {
            plan = o;
            break;
          }
        }
      } else {
        // Nowhere it can get to in time: the nearest to it, rolling slowly
        // for it to catch up.
        node = spots.reduce(
          (a, n) =>
              (walks[n.id] ?? double.infinity) <
                  (walks[a.id] ?? double.infinity)
              ? n
              : a,
        );
        plan = _slowRoll(c, b, node, power);
      }
    }
    final fallback = c == null ? null : _defaultMove(c, BallTouch.rest);
    final (to, facing) = c == null
        ? later == null
              ? (node.at, Facing.right)
              : _kickSpot(later, b, node, _defaultMove(later, BallTouch.rest))
        : plan == null
        ? _kickSpot(c, b, node, fallback!)
        : (plan.at, plan.facing);
    _endRally();
    _thrownFrom = b.at;
    final walk = c == null ? 0.0 : walks[node.id] ?? 0;
    if (plan == null) {
      b.shoot(to, power: power, still: reduceMotion);
    } else {
      b.shoot(
        plan.at,
        power: power,
        touch: plan.touch,
        share: plan.share,
        contactHeight: plan.height,
        rollFor: plan.rollFor,
      );
    }
    _rallyFacing = facing;
    _rallyMove = plan?.move;
    // It stands on the node looking the way it'll face.
    _rallyLook = node.at + ui.Offset(facing == Facing.right ? 8 : -8, 0);
    if (c != null) {
      c.wander.endCheer();
      _rallier?.wander.playing = false;
      _rallier = c..wander.playing = true;
      _rallyNode = node.id;
      _rallyHurry = plan?.hurry ?? BallGame.scamper;
      // Time enough to scamper there, however far.
      _rallyUntil =
          _clockSeconds +
          math.max(
            math.max(
              BallGame.chaseFor,
              (b.contactTime ?? b.shotTime) / Ball.paceLeast +
                  BallGame.chaseSlack,
            ),
            BallGame.chaseSlack +
                walk / (Wander.speed * BallGame.scamper * BallGame.chasePace),
          );
    }
    if (later != null) {
      _rallyLater = (
        bug: later,
        node: node.id,
        until: _clockSeconds + BallGame.laterFor,
      );
    }
    onBallThrown?.call(power);
    return true;
  }

  /// Where a ball lands for [c] on [node] to play it with [move]: beside
  /// the node on the side the ball comes from (the other side if that's
  /// off the moss or in a wall), as far as [move] reaches ([_reachOf]),
  /// and the way it faces: toward it, or its back to it for a move that
  /// reaches behind (a tail).
  (ui.Offset, Facing) _kickSpot(
    CritterSprite c,
    Ball b,
    PathNode node,
    BallMove move,
  ) {
    final toward = b.at.dx >= node.at.dx ? 1.0 : -1.0;
    final reach = _reachOf(c, move);
    final beside = reach.abs();
    Facing facingFor(double side) {
      final f = side > 0 ? Facing.right : Facing.left;
      return reach < 0 ? _otherWay(f) : f;
    }

    return _roomBeside(node, beside, toward, facingFor) ??
        (node.at, facingFor(toward));
  }

  /// The spot [beside] from [node] on side [toward] (else the other side)
  /// that's on the moss and clear of the walls, and the way to face it;
  /// null with no room either side.
  (ui.Offset, Facing)? _roomBeside(
    PathNode node,
    double beside,
    double toward,
    Facing Function(double side) facingFor,
  ) {
    for (final side in [toward, -toward]) {
      final p = node.at + ui.Offset(side * beside, 0);
      if (MossEdges.contains(p) && !map.occluders.any((o) => o.contains(p))) {
        return (p, facingFor(side));
      }
    }
    return null;
  }

  /// Whether there's room beside [node] for [c] to play the ball with
  /// [move] there ([_kickSpot] without falling back to the node itself).
  bool _roomFor(CritterSprite c, PathNode node, BallMove move) =>
      _roomBeside(node, _reachOf(c, move).abs(), 1, (_) => Facing.right) !=
      null;

  /// How fast [c] has to go along [path] to be ready a [touch]'s lead
  /// before a ball meets it [contact] seconds after the throw (the throw
  /// may run a little slow, [BallGame.planSlack]); null if it can't sprint
  /// there in time ([BallGame.sprintFor]).
  double? _hurryFor(
    CritterSprite c,
    List<ui.Offset> path,
    double contact,
    BallTouch touch,
    BallMove move,
  ) {
    // (Still up in the air from a flying kick, it can't set off till it's
    // down.)
    final time =
        contact / BallGame.planSlack(touch) -
        move.contactAt -
        BallGame.settleFor -
        (c.wander.cheering?.landsIn ?? 0);
    if (path.length < 2 || Wander.lengthOf(path) < 2) {
      return time >= 0 ? BallGame.scamper : null;
    }
    // The least hurry that gets it there.
    for (var h = BallGame.scamper; h <= BallGame.sprintFor(touch); h += 0.25) {
      if (Wander.walkTime(path, c.wander.facing, h) <= time) return h;
    }
    return null;
  }

  /// The way [c] walks to [node], as it'll go (smoothed).
  List<ui.Offset> _pathTo(CritterSprite c, PathNode node) {
    final way = c.wander.wayTo(node.id);
    if (way == null || way.length < 2) return const [];
    final out = [way.first];
    for (final p in way.skip(1)) {
      if ((p - out.last).distance > 0.02) out.add(p);
    }
    return out.length < 2 ? const [] : Wander.smooth(out);
  }

  /// The ways [c], walking to [node], can meet a throw
  /// with [power] from where [b] is, in time: a header (the harder the
  /// throw, the likelier: [BallGame.touchWeight]), a volley, a kick on the
  /// bounce or on the roll, each played with each of its stage's moves
  /// that plays it ([CritterStage.ballMovesFor]: a kick, a tail smack),
  /// the ball planned to be just where that move meets it ([_kickSpot],
  /// as high as it reaches for a volley) just as it strikes. Each with its
  /// weight: the touch's, shared among its moves by theirs.
  List<_Touch> _touchesAt(
    CritterSprite c,
    Ball b,
    PathNode node,
    double power,
  ) {
    final path = _pathTo(c, node);
    final stage = c.stage;
    final out = <_Touch>[];
    for (final touch in const [
      BallTouch.header,
      BallTouch.volley,
      BallTouch.bounce,
      BallTouch.roll,
    ]) {
      final moves = [
        for (final m in stage.ballMovesFor(touch))
          if (power >= m.minPower) m,
      ];
      final total = moves.fold(0.0, (t, m) => t + m.weight);
      for (final move in moves) {
        // Nowhere beside it to meet it (squeezed by a wall): not here.
        if (!_roomFor(c, node, move)) continue;
        final (at, facing) = _kickSpot(c, b, node, move);
        var share = _ballRandom.nextDouble();
        var height = 0.0;
        if (touch == BallTouch.header && move.steps.isNotEmpty) {
          // Flown up to (or reached up for): the ball's middle at the
          // point it reaches, as high as it is then.
          height = move.upOn(stage) + move.liftAt(move.contactAt) - Ball.radius;
        } else if (touch == BallTouch.header) {
          // The ball's bottom just on the top of its head at the top of
          // its hop.
          height = stage.headFrom(facing).dy + move.hopHeight - 1;
        } else if (touch == BallTouch.volley && move.steps.isNotEmpty) {
          // Met as high as its foot reaches.
          share =
              ((move.upOn(stage) - Ball.radius - Ball.volleyLow) /
                      (Ball.volleyHigh - Ball.volleyLow))
                  .clamp(0.0, 1.0);
        }
        final probe = Ball(b.at)..height = b.height;
        if (!probe.shoot(
          at,
          power: power,
          touch: touch,
          share: share,
          contactHeight: height,
        )) {
          continue;
        }
        final hurry = _hurryFor(c, path, probe.contactTime!, touch, move);
        if (hurry == null) continue;
        // How long it'd stand there waiting for it (for picking spots:
        // throwBall).
        final walk = path.length < 2
            ? 0.0
            : Wander.walkTime(path, c.wander.facing, hurry);
        final wait = math.max(
          0.0,
          probe.contactTime! - walk - move.contactAt - BallGame.settleFor,
        );
        out.add(
          _Touch(
            touch: touch,
            move: move,
            facing: facing,
            at: at,
            share: share,
            height: height,
            hurry: hurry,
            weight:
                BallGame.touchWeight(touch, power) *
                (total > 0 ? move.weight / total : 1),
            wait: wait,
          ),
        );
      }
    }
    return out;
  }

  /// Too far for [c] to get to [node] in time any other way: the ball
  /// rolls on longer, slowly, for it to catch up; null if even that's too
  /// long ([BallGame.longestRoll]).
  _Touch? _slowRoll(CritterSprite c, Ball b, PathNode node, double power) {
    final move = _defaultMove(c, BallTouch.roll);
    final (kick, facing) = _kickSpot(c, b, node, move);
    final probe = Ball(b.at)..height = b.height;
    const share = 0.5;
    if (!probe.shoot(kick, power: power, touch: BallTouch.roll, share: share)) {
      return null;
    }
    final need =
        move.contactAt +
        BallGame.settleFor +
        Wander.walkTime(
          _pathTo(c, node),
          c.wander.facing,
          BallGame.sprintMost * 0.9,
        ) +
        BallGame.rollMargin;
    final rolled = Ball.rollFrom + (Ball.rollTo - Ball.rollFrom) * share;
    final rollFor =
        Ball.rollTime +
        Ball.rollPer * power +
        math.max(0.0, need - probe.contactTime!) / rolled;
    if (rollFor > BallGame.longestRoll) return null;
    return _Touch(
      touch: BallTouch.roll,
      move: move,
      facing: facing,
      at: kick,
      share: share,
      height: 0,
      hurry: BallGame.sprintMost,
      weight: 1,
      rollFor: rollFor,
    );
  }

  /// A finger down at [screenPoint]: on the ball, it starts charging a
  /// throw ([Ball.startCharge]) if it can be thrown. Returns whether it
  /// was on the ball (so nothing else takes the finger).
  /// How much bigger a flying ball's catch area is.
  static const flyingGrab = 1.4;

  bool ballHold(ui.Offset screenPoint) {
    if (!ballAtScreen(screenPoint)) return false;
    final inAir = _ball!.flying;
    if (_ball!.startCharge()) {
      _ballAim = null;
      if (inAir) onBallCaught?.call();
    }
    return true;
  }

  /// The finger holding the ball pulled to [screenPoint], like drawing
  /// back a cue: the throw's aimed the other way, straight away from the
  /// finger through the ball ([ballAim], [ballAimSpot]), and charged as
  /// far as it's pulled ([Ball.pull]: nothing within [pullFrom] screen
  /// pixels of the ball's middle, full [pullFull] from it), with a tick
  /// each [pullTicks]th of the way ([onBallCharging]). Back on the ball,
  /// it's neither aimed nor charged.
  void ballPullTo(ui.Offset screenPoint) {
    final f = fit, b = _ball;
    if (f == null || b == null || !b.charging) return;
    final way = screenPoint - f.toScreen(b.middle), far = way.distance;
    final was = b.charge;
    final charge = ((far - pullFrom) / (pullFull - pullFrom)).clamp(0.0, 1.0);
    _ballAim = far < pullFrom ? null : -way / far;
    if (b.pull(charge)) onBallCharged?.call();
    if ((charge * pullTicks).floor() != (was * pullTicks).floor()) {
      onBallCharging?.call(charge);
    }
  }

  static const pullFrom = 10.0, pullFull = 130.0, pullTicks = 10;

  /// The way the charging throw's aimed (a unit step on the moss), or
  /// null: not pulled, it goes the bug's way.
  ui.Offset? get ballAim => _ball?.charging ?? false ? _ballAim : null;
  ui.Offset? _ballAim;

  /// Where an aimed throw would land let go now, for its marker
  /// (`BallAimMarker`); null while it isn't aimed.
  ui.Offset? get ballAimSpot {
    final b = _ball, aim = ballAim;
    if (b == null || aim == null) return null;
    return _aimedNode(b, b.charge, aim, const {})?.at;
  }

  /// The spot a throw with [power] aimed along [aim] lands by: the open
  /// one nearest that far that way (not one in [taken], nor a dribble,
  /// [BallGame.least]).
  PathNode? _aimedNode(Ball b, double power, ui.Offset aim, Set<String> taken) {
    final at = b.at + aim * BallGame.reachOf(power);
    PathNode? best;
    var gap = double.infinity;
    for (final n in _ballSpots) {
      if (taken.contains(n.id)) continue;
      if ((n.at - b.at).distance < BallGame.least) continue;
      final d = (n.at - at).distance;
      if (d < gap) {
        gap = d;
        best = n;
      }
    }
    return best;
  }

  /// Where the ball was last thrown from: a bug knocks it back there
  /// ([_header]).
  ui.Offset? _thrownFrom;

  /// The cosine of the angle between [a] and [b] (0 if either's nothing).
  static double _cosOf(ui.Offset a, ui.Offset b) {
    final len = a.distance * b.distance;
    return len == 0 ? 0 : (a.dx * b.dx + a.dy * b.dy) / len;
  }

  /// Called as a finger catches the ball on its way back from a bug.
  void Function()? onBallCaught;

  /// The finger holding the ball lifted: it's thrown with the power it
  /// charged ([throwBall]). Nothing if it wasn't charging.
  void ballRelease() {
    final b = _ball;
    if (b == null || !b.charging) return;
    final aim = _ballAim;
    _ballAim = null;
    throwBall(power: b.release(), aim: aim);
  }

  /// Called on each tick as the ball's pulled back or eased in, with its
  /// charge.
  void Function(double charge)? onBallCharging;

  /// Called as the ball charges full.
  void Function()? onBallCharged;

  /// Whether [critter] is an egg still incubating ([_incubating]).
  bool incubating(CritterSprite critter) =>
      critter.egg != null && _incubating(nurslingOf(critter));

  /// Seconds of rest [n] has left at [gardenTime].
  double _restOf(Nursling? n) =>
      (n?.warmRestLeft(gardenTime).inMilliseconds ?? 0) / 1000;

  /// A tap on [critter], an egg: one [readyToHatch] hatches
  /// ([EggRock.hatch]: it shakes, cracks and bursts, then the critter
  /// comes out, [_hatch]); one that isn't rocks. Returns whether it
  /// started hatching.
  bool tapEgg(CritterSprite critter) {
    final egg = critter.egg;
    if (egg == null) return false;
    if (!readyToHatch(critter)) {
      egg.nudge();
      return false;
    }
    egg.reduceMotion = reduceMotion;
    return egg.hatch();
  }

  /// Eggs whose hatching has played out and whose critter is on its way
  /// out ([_hatch]), so it's only brought out once.
  final _hatching = <CritterSprite>{};

  /// The last critter to come out of its egg ([_hatch]): done once it's
  /// out and the nursery is saved.
  Future<void> hatched = Future.value();

  /// Brings out each critter whose egg has [EggRock.broken].
  void _updateHatching() {
    for (final c in critterSprites) {
      if ((c.egg?.broken ?? false) && _hatching.add(c)) hatched = _hatch(c);
    }
  }

  /// [critter]'s egg has broken: it comes out as its kind's first stage
  /// after the egg, hungry ([Nursling.hatched]), pops, hops for joy, and
  /// the critters near it turn to look. The nursery is saved. One that
  /// hatches all grown (the Roly Poly) counts as grown up from then, for
  /// Scout's next note ([Deliveries.grewUp]).
  Future<void> _hatch(CritterSprite critter) async {
    final type = critter.type;
    final next = type.stages[type.firstAfterEgg];
    final slot = (await _critterBatch(next)).add();
    critter.growTo(next, slot, animate: !reduceMotion);
    _hatching.remove(critter);
    final i = critterSprites.indexOf(critter);
    if (_nurslings[i] case final n?) {
      _nurslings[i] = n
          .hatched(gardenTime)
          .named(
            n.name ??
                suggestName(
                  type,
                  taken: _takenNames(_nurslings),
                  random: _nameRandom,
                ),
          );
    }
    _earn(Earning.hatch, critter.at);
    if (_nurslings[i] != null) _crossOff(BookPage.bug(type, next));
    critter.wander.cheer(toward: Facing.right);
    for (final c in critterSprites) {
      if (!identical(c, critter)) c.wander.notice(critter.at);
    }
    if (nursery case final n?) onNurseryChanged?.call(n);
    if (_nurslings[i] != null && identical(next, type.stages.last)) {
      _sinceGrewUp = 0;
      if (_deliveries case final d?) _deliver(d.grewUp());
    }
    if (_nurslings[i] != null) onHatched?.call(critter);
  }

  /// Called as a bug being raised comes out of its egg ([_hatch]), named
  /// already ([suggestName]), so the screen can ask the player to keep the
  /// name or give their own ([rename]).
  void Function(CritterSprite critter)? onHatched;

  /// Where suggested names come from: its own, like [ambientRandom], so
  /// naming never shifts the critters' choices.
  late final _nameRandom = ambientRandom(21);

  /// The names the jar's bugs go by now, but [except]'s.
  List<String> _takenNames(Iterable<Nursling?> nurslings, {Nursling? except}) =>
      [
        for (final n in nurslings)
          if (n != null && !identical(n, except)) ?n.name,
      ];

  /// What [critter] goes by: its name, or its kind's if it has none (an
  /// egg, or a critter that isn't being raised).
  String nameOf(CritterSprite critter) =>
      nurslingOf(critter)?.name ?? critter.type.name;

  /// A name for [critter] other than [except], and the jar's other bugs'
  /// ([suggestName]): the naming sheet's "another name".
  String suggestNameFor(CritterSprite critter, {String? except}) {
    final n = nurslingOf(critter);
    return suggestName(
      critter.type,
      taken: _takenNames(_nurslings, except: n),
      except: except,
      random: _nameRandom,
    );
  }

  /// Names [critter] [name] (`Nursling.named`: trimmed, and a blank one
  /// changes nothing) and saves the nursery. Returns whether it took.
  bool rename(CritterSprite critter, String name) {
    final i = critterSprites.indexOf(critter);
    if (i < 0) return false;
    final n = _nurslings[i];
    if (n == null || Nursling.cleanName(name) == null) return false;
    _nurslings[i] = n.named(name);
    if (nursery case final saved?) onNurseryChanged?.call(saved);
    return true;
  }

  /// Whether [critter] can be named: it's being raised and out of its egg.
  bool canName(CritterSprite critter) =>
      nurslingOf(critter) != null && critter.egg == null;

  /// Whether [critter] can take a sip of nectar now: it's a baby being
  /// raised ([sipsNectar]), its last sip has run out ([Nursling.full]),
  /// and it's on the ground. The jar's nectar is another matter
  /// ([hasNectar]).
  bool canEat(CritterSprite critter) {
    if (!sipsNectar(critter) || isFull(critter)) return false;
    return !critter.wander.flying && critter.wander.fluttering == null;
  }

  /// Whether [critter] is a baby being raised, hand-fed nectar: out of its
  /// egg, not yet grown ([CritterStage.sipsNectar]), with sips still to
  /// take (one that's had them all and waits on its stats, `needsIn`,
  /// wants no more). Grown bugs find their own food.
  bool sipsNectar(CritterSprite critter) {
    final i = critterSprites.indexOf(critter);
    if (i < 0 || critter.egg != null) return false;
    final n = _nurslings[i];
    if (n == null) return false;
    final type = critter.type;
    if (!type.stages[n.stageIn(type)].sipsNectar) return false;
    return n.checked(gardenTime).toGrowIn(type) != Duration.zero;
  }

  /// Whether [critter] is a baby being raised and its belly is empty.
  bool isHungry(CritterSprite critter) {
    if (!sipsNectar(critter)) return false;
    final i = critterSprites.indexOf(critter);
    return _nurslings[i]?.hungry(gardenTime) ?? false;
  }

  /// Whether [critter] is a grown bug being raised that grazes
  /// ([Grazing.grazes]): it eats grown plants by itself, never nectar.
  bool grazes(CritterSprite critter) {
    final i = critterSprites.indexOf(critter);
    if (i < 0 || critter.egg != null) return false;
    final n = _nurslings[i];
    if (n == null) return false;
    return Grazing.eatsNow(critter.type, n, gardenTime);
  }

  /// Whether [critter] [grazes] and its belly is empty.
  bool wantsABite(CritterSprite critter) {
    if (!grazes(critter)) return false;
    final i = critterSprites.indexOf(critter);
    return _nurslings[i]!.hungry(gardenTime);
  }

  /// The grown plants [critter] eats with a bite left now, each with its
  /// sprite and the sides it can be eaten from.
  Iterable<(PlantSprite, PlantSide)> _bitesFor(CritterSprite critter) sync* {
    final now = gardenTime;
    for (final s in plantSprites) {
      if (s.plant.isSeed || !Grazing.eats(critter.type, s.type.id)) continue;
      for (final side in PlantSide.values) {
        if (s.plant.bitesLeft(s.type, now, side) > 0) yield (s, side);
      }
    }
  }

  /// Whether [critter] [wantsABite] and nothing it eats has one to give
  /// (no plant of its food is grown, or all are eaten down): it waits,
  /// with a leaf in its bubble ([HungerBubble]).
  bool nothingToEat(CritterSprite critter) =>
      wantsABite(critter) && _bitesFor(critter).isEmpty;

  /// Sends each grown bug that [wantsABite] off to the nearest bite of a
  /// plant it eats (`Wander.graze`, from that plant's eating spot on the
  /// side with a bite left, nearer side first), and not while a tool's out
  /// that wants them still (feeding, sowing). Two never head for the same
  /// spot (`Wander.claimed`).
  void _sendGrazers(DateTime at) {
    if (_feeding || sowing != null) return;
    for (final c in critterSprites) {
      if (!wantsABite(c) || c.wander.grazing) continue;
      if (_firstFlightsDue.contains(c) || c.wander.gathering != null) continue;
      final options =
          [
            for (final (s, side) in _bitesFor(c))
              if (map.spotNode(s.plant.plot, side) case final node?)
                (s, side, node),
          ]..sort(
            (a, b) =>
                (a.$3.at - c.at).distance.compareTo((b.$3.at - c.at).distance),
          );
      for (final (s, side, node) in options) {
        if (c.wander.graze(
          s.foot,
          node: node.id,
          plot: s.plant.plot,
          side: side,
        )) {
          break;
        }
      }
    }
  }

  /// Called as a bug takes a bite of a plant in the jar ([Wander.graze]).
  void Function(CritterSprite bug, PlantSprite plant)? onAte;

  /// Called as a plant with bites out of it is watered, so they grow back.
  void Function(PlantSprite plant)? onNibbledWatered;

  /// Each frame: a bug that's just chomped (`Wander.takeBite`) takes a
  /// bite out of the plant there, if it still has one on that side
  /// ([bite]: it pops and the garden is saved); it's full for
  /// [Nursling.biteFill], critters near turn to look, and the nursery is
  /// saved.
  void _updateGrazing() {
    for (var i = 0; i < critterSprites.length; i++) {
      final c = critterSprites[i];
      final taken = c.wander.takeBite();
      if (taken == null) continue;
      final s = plantSprites
          .where((p) => p.plant.plot == taken.plot && !p.plant.isSeed)
          .firstOrNull;
      final n = _nurslings[i];
      if (s == null || n == null) continue;
      if (s.plant.bitesLeft(s.type, gardenTime, taken.side) <= 0) continue;
      bite(s, taken.side);
      _nurslings[i] = n.ate(
        gardenTime,
        lasts: c.type.stages[n.stageIn(c.type)].mealTime,
      );
      for (final o in critterSprites) {
        if (!identical(o, c)) o.wander.notice(s.foot);
      }
      onNurseryChanged?.call(nursery!);
      onAte?.call(c, s);
    }
  }

  /// At load: what the grown bugs ate while the jar was closed
  /// ([Grazing.catchUp]), shown at once (no pop); the garden is saved if
  /// anything was eaten. The nurslings must not have been brought up to
  /// [now] yet ([Nursling.checked]), or their meals wouldn't count.
  void _grazeAway(DateTime now) {
    if (_nurslings.every((n) => n == null)) return;
    final result = Grazing.catchUp(
      plants: [for (final s in plantSprites) s.plant],
      nurslings: _nurslings,
      critterAt: [for (final c in critterSprites) c.at],
      plantType: content.plant,
      critterType: content.critter,
      footOf: (p) => map.bed.footOf(p.plot),
      now: now,
    );
    if (result.bites == 0) return;
    _away.add(
      AwayReport.ate([
        for (final (i, n) in result.nurslings.indexed)
          if (n != null && !identical(n, _nurslings[i]))
            n.name ?? content.critter(n.kind).name,
      ], result.bites),
    );
    for (final (i, s) in plantSprites.indexed) {
      if (!identical(result.plants[i], s.plant)) {
        s.eat(result.plants[i], now, animate: false);
      }
    }
    _nurslings
      ..clear()
      ..addAll(result.nurslings);
    onGardenChanged?.call(gardenNow);
  }

  /// Whether the jar has nectar to feed (always, for a jar with no money).
  bool get hasNectar => _wallet?.hasNectar ?? true;

  /// How many waterings the player has given since the jar opened.
  int wateredThisVisit = 0;

  /// How long nothing must need the player for the jar to be
  /// [settledForAWhile].
  static const settledFor = Duration(minutes: 30);

  /// Whether nothing in the jar needs the player for a while: every plant
  /// is sprouted, none wants water and none's soil dries within
  /// [settledFor], no egg is waiting and nobody's hungry. The first
  /// session ends here, and the rest grows while the player's away.
  bool get settledForAWhile {
    if (!isLoaded || plantSprites.isEmpty) return false;
    final t = gardenTime;
    for (final s in plantSprites) {
      final p = s.plant;
      // Water for nectar can wait till the player's back.
      if (p.isSeed || p.needsGrowing(s.type, t)) return false;
      final dry = p.dryIn(s.type, t);
      if (dry != null && dry < settledFor) return false;
    }
    if (critterSprites.any((c) => c.egg != null)) return false;
    // A bug still growing that's hungry, or one with nothing to eat, needs
    // its food grown.
    return !critterSprites.any(
      (c) =>
          isHungry(c) ||
          nothingToEat(c) ||
          (wantsABite(c) && nurslingOf(c)?.toGrowIn(c.type) != null),
    );
  }

  /// What the jar is waiting on now ([JarWaits], `docs/pacing-plan.md`):
  /// whether anything wants the player, and how long, in real time, until
  /// each thing a milestone can wait on happens by itself. The milestone
  /// pill reads it ([LongWait.of]) to say "check back later".
  JarWaits get waits {
    if (!isLoaded) return JarWaits.none;
    final t = gardenTime;
    final rate = playRate > 0 ? playRate : 1.0;
    Duration real(Duration d) => d * (1 / rate);
    Duration? soonest(Duration? a, Duration b) => a == null || b < a ? b : a;
    final busy =
        !allTended ||
        plantSprites.any((s) => s.plant.isSeed) ||
        critterSprites.any(
          (c) =>
              c.egg != null || readyToGrow(c) || nothingToEat(c) || isHungry(c),
        );
    Duration? growUp, grown, trim, hungry, thirsty;
    ({String? bug})? readyUp, readyFly;
    ({String? bug, Stat stat})? short;
    for (final c in critterSprites) {
      if (c.egg != null) continue;
      final n = nurslingOf(c)?.checked(t);
      if (n == null) continue;
      final type = c.type;
      if (grazes(c) && _bitesFor(c).isNotEmpty) {
        if (n.fedUntil case final until? when until.isAfter(t)) {
          hungry = soonest(hungry, until.difference(t));
        }
      }
      final left = n.toGrowIn(type);
      if (left == null) continue;
      // Short of a stat its stage needs: up to the player, not to time.
      if (n.needsIn(type).keys.firstOrNull case final stat?) {
        short ??= (bug: n.name, stat: stat);
        continue;
      }
      if (n.readyToGrow(type)) {
        readyUp ??= (bug: n.name);
        if (n.stageIn(type) + 1 >= type.stages.length - 1) {
          readyFly ??= (bug: n.name);
        }
      }
      growUp = soonest(growUp, left);
      var all = left;
      for (var s = n.stageIn(type) + 1; s < type.stages.length - 1; s++) {
        all += type.stages[s].growTime ?? Duration.zero;
      }
      grown = soonest(grown, all);
    }
    for (final s in plantSprites) {
      final p = s.plant;
      if (p.isSeed) continue;
      final isGrown = p.stageAt(s.type, t) >= s.type.stages.length - 1;
      if (!isGrown || p.needsRegrowing(s.type, t)) {
        if (p.dryIn(s.type, t) case final dry?) {
          thirsty = soonest(thirsty, dry);
        }
      }
      if (p.overgrowsIn(s.type, t) case final over?) {
        trim = soonest(trim, over);
      }
    }
    final drift = litter.next.difference(calendarTime);
    return JarWaits(
      busy: busy,
      readyToGrowUp: readyUp,
      readyToFly: readyFly,
      short: short,
      untilGrowUp: short != null || growUp == null ? null : real(growUp),
      untilGrown: short != null || grown == null ? null : real(grown),
      untilTrim: trim == null ? null : real(trim),
      toTrim: anyToTrim,
      untilHungry: hungry == null ? null : real(hungry),
      untilThirsty: thirsty == null ? null : real(thirsty),
      untilDrift: litter.pieces.isNotEmpty
          ? null
          : (drift.isNegative ? Duration.zero : drift),
    );
  }

  /// Whether anyone being raised (out of its egg) is hungry.
  bool get anyoneHungry => isLoaded && critterSprites.any(isHungry);

  /// Whether [critter] is being raised and too full for more.
  bool isFull(CritterSprite critter) {
    final i = critterSprites.indexOf(critter);
    if (i < 0) return false;
    return _nurslings[i]?.full(gardenTime) ?? false;
  }

  /// Whether any baby wants a sip of nectar ([isHungry]), in the air or
  /// not.
  bool get anyoneHasRoom => isLoaded && critterSprites.any(isHungry);

  /// Feeds [critter] a sip of nectar, if it [canEat] and the jar
  /// [hasNectar]: a drop is taken from the jar, its belly fills for its
  /// stage's [CritterStage.sipTime], it sips and beams ([Wander.eat]),
  /// and the nursery and bank are saved. Returns whether it ate.
  bool feed(CritterSprite critter) {
    if (!canEat(critter) || !hasNectar) return false;
    if (_wallet case final w?) {
      _wallet = w.sipped();
      onWalletChanged?.call(_wallet!);
    }
    final i = critterSprites.indexOf(critter);
    final n = _nurslings[i]!;
    final sip = critter.type.stages[n.stageIn(critter.type)].sipTime!;
    _nurslings[i] = n.fed(gardenTime, lasts: sip);
    critter.wander
      ..hold = false
      ..eat();
    onNurseryChanged?.call(nursery!);
    _earn(Earning.feed, critter.at);
    return true;
  }

  /// The most bugs a jar holds: the shop sells no more eggs past it.
  static const mostCritters = 4;

  /// Whether the jar has room for another bug ([mostCritters]).
  bool get roomForCritter =>
      isLoaded && _givenNursery != null && critterSprites.length < mostCritters;

  /// Buys an egg of [type] (its kind's `price`): it arrives ([_arrive])
  /// and the nursery and bank are saved. Null when it's bought; otherwise
  /// a few words for the player on why not. Left from before Scout
  /// brought them ([_scout]); nothing in the game sells one.
  Future<String?> buyEgg(CritterType type) async {
    if (!isLoaded || _givenNursery == null) return null;
    if (!roomForCritter) return 'No room for more bugs';
    if (!_spend(type.price)) {
      return Wallet.needMore(_wallet!.shortOf(type.price!));
    }
    await _arrive(type);
    return null;
  }

  /// An egg of [type] arrives, with [letter] tied to it if any
  /// ([Letters]): on [at], or the free path node on an open terrace
  /// ([eggMayRestOn]) furthest from every other critter, waiting to hatch
  /// like the first, and the nursery is saved.
  Future<CritterSprite> _arrive(
    CritterType type, {
    String? letter,
    PathNode? at,
  }) async {
    final now = gardenTime;
    final nursling = Nursling(
      type.id,
      checkedAt: now,
      arrivedAt: now,
      letter: letter,
    );
    double clearance(PathNode n) => critterSprites.fold(
      double.infinity,
      (d, c) => math.min(d, (c.at - n.at).distance),
    );
    final node =
        at ??
        walkMap.openNodes
            .where(eggMayRestOn)
            .reduce((a, b) => clearance(b) > clearance(a) ? b : a);
    final critter = Critter(
      type.id,
      node: node.id,
      stage: type.stages.first.name,
    );
    final sprite = CritterSprite(
      critter: critter,
      type: type,
      map: walkMap,
      slot: (await _critterBatch(type.stages.first)).add(),
      plants: plantFeet,
      random: random,
    );
    _critters = [...critters, critter];
    _nurslings.add(nursling);
    critterSprites.add(sprite);
    final wanders = [for (final c in critterSprites) c.wander];
    for (final w in wanders) {
      w.others = wanders;
    }
    final shadow = CritterShadow(critter: sprite);
    final bubble = HungerBubble(critter: sprite);
    critterShadows.add(shadow);
    hungerBubbles.add(bubble);
    final tied = letter == null ? null : EggLetter(critter: sprite);
    if (tied != null) eggLetters.add(tied);
    world.addAll([
      sprite,
      shadow,
      bubble,
      NectarTreat(critter: sprite),
      if (sprite.egg != null) WarmRing(critter: sprite),
      ?tied,
    ]);
    for (final c in critterSprites) {
      if (!identical(c, sprite)) c.wander.notice(sprite.at);
    }
    onNurseryChanged?.call(nursery!);
    _readyCritters(now);
    return sprite;
  }

  /// Scout's later eggs ([Deliveries], `docs/features/critters.md`): the
  /// play days, her note and the egg it promises. Null for a jar she
  /// brings nothing to (the stress test's, most tests').
  Deliveries? get deliveries => _deliveries;
  Deliveries? _deliveries;

  /// Called with the deliveries whenever they change, to save them.
  final void Function(Deliveries deliveries)? onDeliveriesChanged;

  /// Called as Scout's note drops into the open jar ([ScoutNote]).
  void Function()? onScoutNote;

  /// Called as an egg from Scout arrives in the open jar.
  void Function(CritterSprite egg)? onScoutEgg;

  void _deliver(Deliveries next) {
    _deliveries = next;
    onDeliveriesChanged?.call(next);
  }

  /// Scout's note in the jar ([Deliveries.note]), blowing in or lying
  /// there, if it is.
  ScoutNote? get scoutNote => _note;
  ScoutNote? _note;

  /// Whether her note is lying in the jar, unread.
  bool get noteWaiting => _note?.waiting ?? false;

  /// Whether Scout brought an egg as the jar opened, for [welcomeBack].
  bool _scoutCame = false;

  /// Seconds since a bug last grew all the way up with nothing over the
  /// jar ([firstFlightWaits]); null if none has this visit. Her note
  /// waits [noteAfter] of it, so it never lands on a first flight.
  double? _sinceGrewUp;

  /// Seconds after a bug's grown up (its screens done) before Scout's
  /// note comes.
  static const noteAfter = 20.0;

  bool _scouting = false;

  /// Whether every bug in the jar is grown all the way up.
  bool get _allGrown {
    for (final (i, c) in critterSprites.indexed) {
      final n = _nurslings[i];
      if (n == null) continue;
      if (n.stageIn(c.type) < c.type.stages.length - 1) return false;
    }
    return true;
  }

  /// Brings Scout's deliveries up to now ([Deliveries]): counts a new play
  /// day, brings the egg her read note promised on a later one, and lays
  /// her note once it's due. Run as the jar opens ([opening]: what comes
  /// is simply there, and the welcome-back card tells of it) and at each
  /// grow check (so a jar left open, or back from the background, gets its
  /// day too; what comes then drops in, [onScoutEgg], [onScoutNote]).
  Future<void> _scout({bool opening = false}) async {
    final was = _deliveries;
    if (was == null || _givenNursery == null || _scouting) return;
    // She's on her way or here: nothing more comes till her egg is down.
    if (_visitDue != null || _visit != null) return;
    _scouting = true;
    try {
      if (!opening && _sinceGrewUp != null) {
        if (_firstFlightsDue.isEmpty && !firstFlightWaits()) {
          _sinceGrewUp = _sinceGrewUp! + growCheckEvery;
        }
      }
      var d = was.opened(calendarTime);
      final room = critterSprites.length < mostCritters;
      if (d.eggDue(room: room)) {
        final type = d.pick(
          content.critters,
          raised: {for (final n in _nurslings) ?n?.kind},
          random: random ?? math.Random(),
        );
        if (type != null && scoutFlies && !reduceMotion) {
          // She brings it herself ([ScoutVisit]); it's counted as come
          // once it's down on the moss, so a jar closed before then gets
          // her visit again.
          _visitDue ??= type;
        } else if (type != null) {
          // Counted before the wait, so a second check can't bring two.
          _deliver(d = d.eggCame());
          final egg = await _arrive(type, letter: Letters.found);
          if (opening) {
            _scoutCame = true;
          } else {
            onScoutEgg?.call(egg);
          }
        }
      } else if (d.note) {
        if (_note == null) _layNote(blowIn: false);
      } else if (d.noteDue(
            bugs: critterSprites.length,
            room: room,
            allGrown: _allGrown,
          ) &&
          (_sinceGrewUp == null || _sinceGrewUp! >= noteAfter)) {
        d = d.noteCame();
        _layNote(blowIn: !opening);
        if (!opening) onScoutNote?.call();
      }
      if (!identical(d, _deliveries) && !identical(d, was)) _deliver(d);
    } finally {
      _scouting = false;
    }
  }

  /// Whether Scout brings her egg herself ([ScoutVisit]); off, and with
  /// Reduce Motion, it's simply there. Tests that aren't about her visit
  /// turn it off.
  bool scoutFlies = true;

  /// Her visit, while she's in the jar or on her way through the window.
  ScoutVisit? get scoutVisit => _visit;
  ScoutVisit? _visit;

  /// The kind of egg she's due to bring, till her visit starts.
  CritterType? _visitDue;
  bool _visitStarting = false;

  /// Called as her visit starts.
  void Function()? onScoutVisit;

  /// Called once she's gone.
  void Function()? onScoutLeft;

  ScoutTrack? _track;

  /// Starts her visit once nothing else has the player's eye (a first
  /// flight, a card, the welcome back: [greetingWaits]).
  void _updateVisit() {
    final type = _visitDue;
    if (type == null || _visit != null || _visitStarting) return;
    if (_firstFlightsDue.isEmpty &&
        !firstFlightWaits() &&
        !(holdsWelcome && _welcomeBack != null) &&
        !greetingWaits()) {
      growing = Future.wait([growing, _startVisit(type)]);
    }
  }

  /// The open spot an egg may rest on nearest [to].
  PathNode _restNear(ui.Offset to) => walkMap.openNodes
      .where(eggMayRestOn)
      .reduce((a, b) => (b.at - to).distance < (a.at - to).distance ? b : a);

  Future<void> _startVisit(CritterType type) async {
    _visitStarting = true;
    try {
      final track = _track ??= ScoutTrack.fromJson(
        await rootBundle.loadString(ScoutTrack.file),
      );
      final sheet = await images.load(ScoutTrack.sheetFile);
      final stage = type.stages.first;
      final eggArt = await images.load(stage.look.sprite);
      await _critterBatch(stage);
      final node = _restNear(track.rest);
      late final ScoutVisit visit;
      visit = ScoutVisit(
        track: track,
        sheet: sheet,
        egg: eggArt,
        eggSize: stage.size,
        eggFoot: stage.foot,
        move: node.at - track.rest,
        onEvent: (event) => _visitEvent(visit, event, type, node),
      );
      _visitDue = null;
      _visit = visit;
      world.add(visit);
      onScoutVisit?.call();
    } finally {
      _visitStarting = false;
    }
  }

  /// How far from the egg's spot a bug come to see stands, and the most
  /// that come.
  static const seeFrom = 30.0;
  static const seeMost = 3;

  /// As she lands on the sill, the bugs that are free scamper over to stand
  /// by where the egg will be set down ([egg]'s node): each on its own
  /// open node, the nearest to a spot [seeFrom] from it on the side away
  /// from her (she stands to its left), never the egg's own.
  void _comeToSee(ScoutVisit visit, PathNode egg) {
    final by = egg.at + const ui.Offset(seeFrom, 4);
    final spots =
        walkMap.openNodes
            .where((n) => n.id != egg.id && (n.at - egg.at).distance >= 16)
            .toList()
          ..sort(
            (a, b) => (a.at - by).distance.compareTo((b.at - by).distance),
          );
    var next = 0;
    for (final c in critterSprites) {
      if (next >= spots.length || next >= seeMost) break;
      final w = c.wander;
      if (c.egg != null || !w.canJoinGame || _feeding || _seek != null) {
        continue;
      }
      w
        ..dropEverything()
        ..endCheer();
      // At a scamper, or as much faster as gets it there by the time she
      // has the egg in her hands (a flight would take the scenic way).
      w.walkTo(spots[next++].id, pauses: false, hurry: BallGame.scamper);
      final left = (visit.track.events['catch'] ?? 0) - visit.time;
      if (left > 0 && w.arrivesIn > left) {
        w.hurryUp(w.arrivesIn / left, most: BallGame.sprintMost);
      }
    }
  }

  /// What the jar does at each moment of her visit
  /// ([ScoutTrack.events]): its bugs look up as she's near enough to see,
  /// as she lands on the sill come over ([_comeToSee]; one that can't
  /// cheers), cheer as she catches the egg and as she waves, and look to
  /// the egg once it's down, when it becomes a real one ([_arrive]) and
  /// is counted ([Deliveries.eggCame]).
  Future<void> _visitEvent(
    ScoutVisit visit,
    String event,
    CritterType type,
    PathNode node,
  ) async {
    void cheer() {
      for (final c in critterSprites) {
        // One on its way over keeps running.
        if (c.egg != null || c.wander.travelling) continue;
        c.wander.cheer(
          toward: visit.at.dx < c.at.dx ? Facing.left : Facing.right,
        );
      }
    }

    switch (event) {
      case 'seen':
        for (final c in critterSprites) {
          c.wander.notice(visit.at);
        }
      case 'sill':
        _comeToSee(visit, node);
        cheer();
      case 'catch' || 'wave':
        cheer();
      case 'moss':
        for (final c in critterSprites) {
          c.wander.notice(visit.at);
        }
      case 'rest':
        if (_deliveries case final d?) _deliver(d.eggCame());
        final egg = await _arrive(type, letter: Letters.found, at: node);
        visit.eggArrived = true;
        onScoutEgg?.call(egg);
        for (final c in critterSprites) {
          if (c.egg == null) c.wander.notice(egg.at);
        }
      case 'gone':
        if (identical(_visit, visit)) _visit = null;
        onScoutLeft?.call();
    }
  }

  /// Lays Scout's note on the open path node furthest from every bug.
  void _layNote({required bool blowIn}) {
    double clearance(PathNode n) => critterSprites.fold(
      double.infinity,
      (d, c) => math.min(d, (c.at - n.at).distance),
    );
    final node = walkMap.openNodes
        .where(eggMayRestOn)
        .reduce((a, b) => clearance(b) > clearance(a) ? b : a);
    final note = ScoutNote(at: node.at, blowIn: blowIn);
    _note = note;
    world.add(note);
    // It rides in on a gust, as a drift's leaves do.
    if (blowIn && !reduceMotion && breeze.front == null) breeze.gust();
    for (final c in critterSprites) {
      c.wander.notice(node.at);
    }
  }

  /// Whether a finger at [at] (art pixels) is on Scout's unread note.
  bool noteAt(ui.Offset at) =>
      noteWaiting && _note!.box.inflate(letterReach).contains(at);

  /// [noteAt] for a point on the game's widget.
  bool noteAtScreen(ui.Offset screenPoint) {
    final f = fit;
    if (f == null || !isLoaded) return false;
    return noteAt(f.toArt(screenPoint));
  }

  /// Scout's note read: it hops off and is kept in the book
  /// ([FieldBook.keep]), and the egg it promises comes the next play day
  /// ([Deliveries.noteRead]).
  void readNote() {
    final d = _deliveries;
    if (d == null || !d.note) return;
    _note?.read();
    _note = null;
    _deliver(d.noteRead());
    if (_book case final b?) {
      _book = b.keep(Keepsake(letter: Letters.coming, readAt: calendarTime));
      onBookChanged?.call(_book!);
    }
  }

  /// Whether the jar is feeding ([startFeeding]): every critter that
  /// [canEat] glows ([CritterSprite.glowing]) and holds still, hoping, until fed.
  bool get feeding => _feeding;
  bool _feeding = false;

  /// Starts feeding, if a baby wants nectar and the jar has some. Returns
  /// whether it started.
  bool startFeeding() {
    if (!isLoaded || !anyoneHasRoom || !hasNectar) return false;
    _feeding = true;
    _updateFeeding();
    return true;
  }

  /// Stops feeding: the glows go, and everyone carries on.
  void stopFeeding() {
    _feeding = false;
    _updateFeeding();
  }

  /// Keeps the glows and holds in step with who [canEat] (one that lands
  /// mid-feeding starts glowing then); feeding stops by itself once
  /// nobody has room left or the nectar runs out.
  void _updateFeeding() {
    if (_feeding && (!anyoneHasRoom || !hasNectar)) _feeding = false;
    for (final c in critterSprites) {
      final want = _feeding && canEat(c);
      c.wander.hold = want;
      c.glowing = want;
    }
  }

  /// A tap at [screenPoint] while feeding ([feedTapAt]).
  FeedTap feedTap(ui.Offset screenPoint) {
    final f = fit;
    if (f == null || !feeding) return FeedTap.missed;
    return feedTapAt(f.toArt(screenPoint));
  }

  /// A tap at [at] (art pixels) while feeding: a baby there that
  /// [canEat] is fed; one that's full or grown says so. Feeding stops
  /// once nobody has room left or the nectar runs out.
  FeedTap feedTapAt(ui.Offset at) {
    final c = critterAt(at);
    if (c == null) return FeedTap.missed;
    if (c.egg != null) return FeedTap.missed;
    if (!sipsNectar(c)) {
      final n = nurslingOf(c);
      final grown = n == null || !c.type.stages[n.stageIn(c.type)].sipsNectar;
      return grown ? FeedTap.grown : FeedTap.full;
    }
    if (isFull(c)) return FeedTap.full;
    if (!feed(c)) return FeedTap.busy;
    _updateFeeding();
    if (feeding) return FeedTap.fed;
    return anyoneHasRoom ? FeedTap.lastDrop : FeedTap.allFed;
  }

  /// The paths bugs walk: [map] with the path nodes in each flowing
  /// waterfall's pool closed ([_closePools]), so no bug walks into the
  /// water.
  TerrariumMap get walkMap => _walkMap ?? map;
  TerrariumMap? _walkMap;

  /// How far past a pool's edge its path nodes are closed too, art pixels.
  static const poolMargin = 2.0;

  /// Closes the path nodes in each flowing waterfall's pool
  /// (`ThingKind.pool`, [ThingSprite.flowing]) for every bug ([walkMap]):
  /// at load, as one's built and as one's moved.
  void _closePools() {
    final closed = <String>{
      for (final t in thingSprites)
        if (t.flowing && t.kind.pool != null)
          for (final n in map.nodes)
            if (t.kind.inPool(n.at - t.topLeft, margin: poolMargin)) n.id,
    };
    if (closed.length == walkMap.closed.length &&
        closed.containsAll(walkMap.closed)) {
      return;
    }
    _walkMap = closed.isEmpty ? null : map.closing(closed);
    for (final c in critterSprites) {
      c.wander.map = walkMap;
    }
  }

  /// The plots the jar's plants take.
  Set<String> get takenPlots => {
    for (final s in plantSprites) s.plant.plot,
    for (final t in thingSprites) ...map.bed.plotsFor(t.kind, t.thing.plot),
  };

  /// What stands on each taken plot, for the planting rules' crowding
  /// ([MossBed.crowding]).
  Map<String, Footprint> get growingPlots => {
    for (final s in plantSprites) s.plant.plot: content.plant(s.plant.type),
    for (final t in thingSprites)
      for (final id in map.bed.plotsFor(t.kind, t.thing.plot)) id: t.kind,
  };

  /// The most plants of one kind the garden holds at once, seeds and all,
  /// so a full bed takes many kinds. The player can still rearrange them
  /// ([startMoving]). Only sowing is held to it (the stress test and tests
  /// plant what they like).
  static const mostOfAKind = 2;

  /// How many plants of the kind [kind] (an id) the garden has.
  int countOf(String kind) =>
      plantSprites.where((s) => s.type.id == kind).length;

  /// Why another [type] can't be sown now, in a few words, or null: the
  /// garden already has [mostOfAKind] of it.
  String? whyNoMore(PlantType type) => countOf(type.id) >= mostOfAKind
      ? '$mostOfAKind of $mostOfAKind planted'
      : null;

  /// The kind of plant being planted ([startPlanting]), or null.
  PlantType? get planting => switch (_guide?.type) {
    final PlantType type => type,
    _ => null,
  };

  /// The kind of thing being placed ([startPlanting] with a thing), or
  /// null.
  ThingKind? get placing => switch (_guide?.type) {
    final ThingKind kind => kind,
    _ => null,
  };
  PlantingGuide? _guide;

  /// Starts planting a [kind] of plant, or placing a kind of thing: the
  /// jar shows where it could go ([PlantingGuide]) until it's planted
  /// ([plantAt]) or placed, or [stopPlanting].
  void startPlanting(String kind, {CritterSprite? owner}) {
    if (!isLoaded) return;
    final Placeable type = content.thing(kind) ?? content.plant(kind);
    final i = owner == null ? -1 : critterSprites.indexOf(owner);
    placingFor = i < 0 ? null : owner;
    if (_guide?.type == type) return;
    _guide?.removeFromParent();
    world.add(_guide = PlantingGuide(type));
  }

  /// Stops planting, planted or not.
  void stopPlanting() {
    _guide?.removeFromParent();
    _guide = null;
    placingFor = null;
  }

  /// The bug the bed being placed is for ([startPlanting]'s `owner`), or
  /// null.
  CritterSprite? placingFor;

  /// How many terraces, from the front, the player may plant on and
  /// place things on ([Terraces]): the screen sets it from the caretaker
  /// level. All of them unless it's told (the stress test, tests).
  int openTerraces = Terraces.count;

  /// Whether an egg may be set on [node]: only on an open terrace, where
  /// the player can tend it. (Bugs out of their eggs roam every terrace.)
  bool eggMayRestOn(PathNode node) => map.terraceOf(node.at) < openTerraces;

  /// The plots a [type] of plant (or thing) could go on now, on the open
  /// terraces, or on every terrace with [all].
  List<String> openSpotsFor(Placeable type, {bool all = false}) =>
      map.bed.openSpots(
        type,
        takenPlots,
        growing: growingPlots,
        open: all ? null : openTerraces,
      );

  /// What the shop says when [type] has no room on the open terraces but
  /// would on the next to open; null otherwise.
  String? moreRoomLater(Placeable type) {
    if (openSpotsFor(type).isNotEmpty) return null;
    final later = openSpotsFor(type, all: true)
        .map((id) => map.bed.terraceNeeded(type, map.bed.plot(id)))
        .fold<int?>(null, (a, t) => a == null || t < a ? t : a);
    return later == null ? null : Terraces.moreRoomAt(later);
  }

  /// The plots of [terrace], for its opening ([TerraceOpening]).
  List<Plot> plotsOf(int terrace) => [
    for (final p in map.bed.plots)
      if (p.terrace == terrace) p,
  ];

  /// Shows [terrace] opening: its plots light up in a wave, left to right
  /// ([TerraceOpening]); critters nearby look. Nothing with Reduce Motion.
  void openTerrace(int terrace) {
    if (!isLoaded || reduceMotion) return;
    final plots = plotsOf(terrace);
    world.add(TerraceOpening(plots));
    if (plots.isEmpty) return;
    final middle =
        plots.map((p) => p.foot).reduce((a, b) => a + b) /
        plots.length.toDouble();
    for (final c in critterSprites) {
      c.wander.notice(middle);
    }
  }

  /// How near a plot's soil patch a finger has to land to pick it, in art
  /// pixels.
  static const plantReach = 12.0;

  /// The plot picked to plant on ([plantingTapAt]), or null.
  String? get plantingPick => _guide?.picked;

  /// A tap at [screenPoint] while planting ([plantingTapAt]).
  Future<PlantingTap> plantTap(ui.Offset screenPoint) async {
    final f = fit;
    if (f == null || _guide == null) return const PlantingTap.missed();
    return plantingTapAt(f.toArt(screenPoint));
  }

  /// A tap at [at] (art pixels) while planting, in two steps so it's plain
  /// what will grow where before it does: a tap on an open plot picks it
  /// (the guide shows the plant grown there, [PlantingGuide.picked]); a tap
  /// on the picked plot, or anywhere on the plant shown on it (even over
  /// another plot), plants there ([plantOn]). A tap on a plot it can't go on says why
  /// ([MossBed.whyNot]); one away from every plot keeps the pick.
  Future<PlantingTap> plantingTapAt(ui.Offset at) async {
    final guide = _guide;
    if (!isLoaded || guide == null) return const PlantingTap.missed();
    final type = guide.type;
    final picked = guide.picked;
    // On the plant shown on the picked plot (even where it stands over
    // another plot), that one; otherwise the nearest patch within reach.
    final plot = picked != null && guide.ghostRect(picked).contains(at)
        ? picked
        : map.bed.spotNear(
            type,
            at,
            reach: plantReach,
            fits: openSpotsFor(type).contains,
          );
    if (plot == null) return const PlantingTap.missed();
    if (type is BallSpot) {
      if (plot == picked) {
        final why = dropBallOn(plot);
        return why == null ? const PlantingTap.planted() : PlantingTap.no(why);
      }
      if (takenPlots.contains(plot)) {
        return const PlantingTap.no('Something stands there');
      }
      guide.picked = plot;
      return const PlantingTap.picked();
    }
    if (plot == picked && type is ThingKind) {
      final why = await placeOn(type, plot);
      if (why == null) return const PlantingTap.planted();
      return PlantingTap.no(why);
    }
    if (plot == picked && type is PlantType) {
      final why = await plantOn(type, plot, sow: true);
      if (why == null) {
        if (plantOnPlot(plot) case final seed?) startSowing(seed);
        return const PlantingTap.planted();
      }
      return PlantingTap.no(why);
    }
    final why = map.bed.whyNot(
      type,
      plot,
      takenPlots,
      growing: growingPlots,
      open: openTerraces,
    );
    if (why != null) return PlantingTap.no(why);
    guide.picked = plot;
    return const PlantingTap.picked();
  }

  // --- moving ---

  /// Whether the Move tool is out ([startMoving]).
  bool get moving => _moving;
  bool _moving = false;

  /// The plant picked up to move ([moveStart]), or null.
  PlantSprite? get held => _held;
  PlantSprite? _held;

  /// The thing picked up to move ([moveStart]): the bed, the trampoline;
  /// or null.
  ThingSprite? get heldThing => _heldThing;
  ThingSprite? _heldThing;

  /// Whether a plant or a thing is picked up to move.
  bool get holding => _held != null || _heldThing != null;
  PlantingGuide? _moveGuide;

  /// The plot the held plant or thing would go on if let go now, or null.
  String? get movePick => _moveGuide?.picked;

  /// From the finger to the held plant's or thing's foot, art pixels, so
  /// its foot keeps where it was under the finger ([moveOver]).
  ui.Offset _grab = ui.Offset.zero;

  /// What the Move button says with nothing to move.
  static const nothingToMove = 'Nothing to move yet';

  /// What it says with no open plot to move to.
  static const noRoomToMove = 'No open spot to move to';

  /// Why the Move tool has nothing to do now, or null when it has: a
  /// plant out of its seed or a thing, and an open plot.
  String? get whyNotMoving {
    if (!isLoaded ||
        (!plantSprites.any((s) => !s.plant.isSeed) && thingSprites.isEmpty)) {
      return nothingToMove;
    }
    if (map.bed.freePlots(takenPlots, open: openTerraces) == 0) {
      return noRoomToMove;
    }
    return null;
  }

  /// Takes the Move tool out, after v1's re-arrange: a plant or a thing
  /// dragged from its plot ([moveStart], [moveOver], [moveEnd]) goes to
  /// the open plot it's let go on, as it is. False, and nothing taken out,
  /// when there's nothing to move ([whyNotMoving]).
  bool startMoving() {
    if (whyNotMoving != null) return false;
    stopPlanting();
    _moving = true;
    return true;
  }

  /// Puts the Move tool away, putting back anything held.
  void stopMoving() {
    moveCancel();
    _moving = false;
  }

  /// Why [plant] can't be picked up to move now, in a few words, or null:
  /// a seed is left to sprout, a plant growing up or sprouting is left to
  /// finish, and one a bug is eating (or on its way to) to be eaten.
  String? whyNotLift(PlantSprite plant) {
    if (plant.plant.isSeed) return 'Let it sprout first';
    if (plant.showingGrowth) return 'Let it finish growing';
    final plot = plant.plant.plot;
    if (critterSprites.any((c) => c.wander.grazingPlot == plot)) {
      return 'Someone is nibbling it';
    }
    return null;
  }

  /// Why [thing] can't be picked up to move now, or null: one the
  /// carpenter ants are building is left to them, a trampoline a bug is
  /// bouncing on (or on its way to) to the bug, and a bed a bug is napping
  /// in (or sleepy by, or on its way to) to its nap.
  String? whyNotLiftThing(ThingSprite thing) {
    if (thing.building != null) return 'Let the ants finish it';
    if (thing.arriving) return 'Let the ants set it down';
    if (thing.kind.bounces &&
        identical(thing, trampoline) &&
        critterSprites.any((c) => c.wander.jumping)) {
      return 'Someone is bouncing on it';
    }
    if (identical(thing, bed)) return 'Someone is napping in it';
    return null;
  }

  /// The thing at [point] (art pixels), the front-most, or null: on its
  /// canvas, or within a finger's size of its middle.
  ThingSprite? thingAt(ui.Offset point) {
    final least = PlantSprite.minTapSize / (fit?.zoom ?? 1);
    ThingSprite? on;
    for (final t in thingSprites) {
      if (t.arriving) continue;
      final box = t.topLeft & t.kind.size;
      final reach = ui.Rect.fromCenter(
        center: box.center,
        width: math.max(box.width, least),
        height: math.max(box.height, least),
      );
      if (!box.contains(point) && !reach.contains(point)) continue;
      if (on == null || t.footY > on.footY) on = t;
    }
    return on;
  }

  /// A finger down at [at] (art pixels) with the Move tool out: picks up
  /// the plant or thing there, if any (whichever stands in front). Null
  /// when it picked one up or there was none; otherwise why it can't be
  /// moved ([whyNotLift], [whyNotLiftThing]).
  String? moveStart(ui.Offset at) {
    if (!_moving || !isLoaded) return null;
    moveCancel();
    final plant = plantAt(at), thing = thingAt(at);
    if (thing != null && (plant == null || thing.footY >= plant.footY)) {
      if (whyNotLiftThing(thing) case final why?) return why;
      _heldThing = thing..lifted = true;
      _grab = thing.foot - at;
      world.add(
        _moveGuide = PlantingGuide(thing.kind, from: thing.thing.plot)
          ..picked = thing.thing.plot,
      );
      return null;
    }
    if (plant == null) return null;
    if (whyNotLift(plant) case final why?) return why;
    _held = plant..lifted = true;
    _grab = plant.foot - at;
    final type = plant.type;
    world.add(
      _moveGuide = PlantingGuide(
        type,
        from: plant.plant.plot,
        ghost: type.stages[plant.stage].sprite,
      )..picked = plant.plant.plot,
    );
    return null;
  }

  /// The finger moves to [at] (art pixels) holding a plant or thing: the
  /// plot under its foot ([_grab] from the finger) is picked if it can go
  /// there. Null when it can, or isn't over a plot; otherwise why not.
  String? moveOver(ui.Offset at) {
    final guide = _moveGuide;
    if (!holding || guide == null) return null;
    final thing = _heldThing;
    final plot = map.bed.spotNear(
      guide.type,
      at + _grab,
      reach: plantReach,
      fits: thing == null ? null : (id) => whyNotMoveThingTo(thing, id) == null,
    );
    if (plot == null) {
      guide.picked = null;
      return null;
    }
    final why = switch ((_held, _heldThing)) {
      (final p?, _) => whyNotMoveTo(p, plot),
      (_, final t?) => whyNotMoveThingTo(t, plot),
      _ => null,
    };
    guide.picked = why == null ? plot : null;
    return why;
  }

  /// Why what stands on [from] (a [footprint]) can't go on [plot], or
  /// null: the planting rules, as if [from] were empty ([MossBed.whyNot]).
  String? _whyNotFrom(String from, Footprint footprint, String plot) {
    if (plot == from) return null;
    final own = map.bed.plotsFor(footprint, from);
    return map.bed.whyNot(
      footprint,
      plot,
      {...takenPlots}..removeAll(own),
      growing: {...growingPlots}..removeWhere((id, _) => own.contains(id)),
      open: openTerraces,
    );
  }

  /// Why [plant] can't go on the plot called [plot], or null: the planting
  /// rules, as if its own plot were empty ([MossBed.whyNot]).
  String? whyNotMoveTo(PlantSprite plant, String plot) =>
      _whyNotFrom(plant.plant.plot, plant.type, plot);

  /// Why [thing] can't go on the plot called [plot], or null, as for a
  /// plant ([whyNotMoveTo]).
  String? whyNotMoveThingTo(ThingSprite thing, String plot) =>
      _whyNotFrom(thing.thing.plot, thing.kind, plot);

  /// The finger lifts holding a plant or thing: it goes to the picked
  /// plot, if any. True when it moved to another plot.
  Future<bool> moveEnd() async {
    final plant = _held, thing = _heldThing, to = _moveGuide?.picked;
    moveCancel();
    if (to == null) return false;
    if (plant != null && to != plant.plant.plot) return moveTo(plant, to);
    if (thing != null && to != thing.thing.plot) return moveThingTo(thing, to);
    return false;
  }

  /// Puts back whatever's held, where it was.
  void moveCancel() {
    _held?.lifted = false;
    _held = null;
    _heldThing?.lifted = false;
    _heldThing = null;
    _moveGuide?.removeFromParent();
    _moveGuide = null;
  }

  /// Moves [plant] to the plot called [plot], as it is: growth, bites,
  /// color and all. It pops there (not with Reduce Motion), sweeps what
  /// lies on its new patch, critters near it turn to look, its shadow
  /// moves and the garden is saved. False, and nothing moved, if it can't
  /// be moved now ([whyNotLift]) or can't go there ([whyNotMoveTo]).
  Future<bool> moveTo(PlantSprite plant, String plot) async {
    final i = plantSprites.indexOf(plant);
    if (i < 0 || whyNotLift(plant) != null) return false;
    if (whyNotMoveTo(plant, plot) != null) return false;
    final foot = map.bed.footOf(plot);
    plant.moveTo(plot, foot, animate: !reduceMotion);
    for (final patch in soilPatches) {
      if (identical(patch.plant, plant)) patch.follow();
    }
    plantFeet = [...plantFeet]..[i] = foot;
    if (map.bed.plotOrNull(plot) case final p?) litter.plantedOn(p.patch);
    _syncDebris();
    for (final c in critterSprites) {
      c.wander
        ..plants = plantFeet
        ..notice(foot);
    }
    onMoved?.call(plant);
    onGardenChanged?.call(gardenNow);
    await _redrawGround();
    return true;
  }

  /// Moves [thing] to the plot called [plot], as it is: built, still its
  /// bug's. It pops there (not with Reduce Motion), sweeps what lies under
  /// it, critters near it turn to look, its shadow moves and the garden is
  /// saved. False, and nothing moved, if it can't be moved now
  /// ([whyNotLiftThing]) or can't go there ([whyNotMoveThingTo]).
  Future<bool> moveThingTo(ThingSprite thing, String plot) async {
    if (!thingSprites.contains(thing) || whyNotLiftThing(thing) != null) {
      return false;
    }
    if (whyNotMoveThingTo(thing, plot) != null) return false;
    final foot = map.bed.siteOf(thing.kind, plot);
    thing.moveTo(plot, foot, animate: !reduceMotion);
    _closePools();
    litter.plantedOn(map.bed.patchFor(thing.kind, plot));
    _syncDebris();
    for (final c in critterSprites) {
      c.wander.notice(foot);
    }
    onThingMoved?.call(thing);
    onGardenChanged?.call(gardenNow);
    await _redrawGround();
    return true;
  }

  /// Called as a thing is moved to a new plot ([moveThingTo]).
  void Function(ThingSprite thing)? onThingMoved;

  /// Called as a plant is moved to a new plot ([moveTo]).
  void Function(PlantSprite plant)? onMoved;

  /// Plants a [type] on the plot called [plot], just now, at its first
  /// stage, and stops planting. It pops in (not with Reduce Motion),
  /// critters near it turn to look (`Wander.notice`), its shadow goes on
  /// the ground and the garden is saved. With [sow], it's a seed to sow
  /// instead (`Plant.sowing`, [startSowing]): the plot is claimed, and it
  /// sprouts at its first watering. Null when it's planted; otherwise a
  /// few words for the player on why not ([MossBed.whyNot]).
  Future<String?> plantOn(
    PlantType type,
    String plot, {
    bool sow = false,
  }) async {
    if (!isLoaded) return null;
    // Only a seed the player sows is held to the open terraces (tests and
    // the stress test plant where they like).
    final why = map.bed.whyNot(
      type,
      plot,
      takenPlots,
      growing: growingPlots,
      open: sow ? openTerraces : null,
    );
    if (why != null) return why;
    if (sow) {
      if (whyNoMore(type) case final full?) return full;
    }
    // A seed the player sows is bought as it's planted.
    if (sow && !_spend(type.price)) {
      return Wallet.needMore(_wallet!.shortOf(type.price!));
    }
    stopPlanting();
    if (map.bed.plotOrNull(plot) case final p?) litter.plantedOn(p.patch);
    _syncDebris();
    await _addPlant(
      Plant(type.id, plot: plot, plantedAt: gardenTime, sowing: sow ? 0 : null),
    );
    return null;
  }

  /// Places a [kind] of thing on the plot called [plot] and stops
  /// placing. It pops in (not with Reduce Motion), critters near it turn
  /// to look, its shadow goes on the ground and the garden is saved. Null
  /// when it's placed; otherwise a few words for the player on why not
  /// ([MossBed.whyNot]).
  Future<String?> placeOn(ThingKind kind, String plot) async {
    if (!isLoaded) return null;
    final why = map.bed.whyNot(
      kind,
      plot,
      takenPlots,
      growing: growingPlots,
      open: openTerraces,
    );
    if (why != null) return why;
    final owner =
        placingFor ?? (kind.isBed ? bugsWithoutABed.firstOrNull : null);
    final ownerAt = owner == null ? -1 : critterSprites.indexOf(owner);
    if (kind.isBed && (ownerAt < 0 || hasBed(owner!))) {
      return 'Pick whose bed it is';
    }
    if (!_spend(kind.price)) {
      return Wallet.needMore(_wallet!.shortOf(kind.price!));
    }
    stopPlanting();
    litter.plantedOn(map.bed.patchFor(kind, plot));
    _syncDebris();
    await _addThing(
      Thing(
        kind.id,
        plot: plot,
        placedAt: gardenTime,
        owner: kind.isBed ? ownerAt : null,
      ),
      animate: !reduceMotion,
      arrive: true,
    );
    onGardenChanged?.call(gardenNow);
    await _redrawGround();
    return null;
  }

  /// Adds [thing] on its plot. If it's still being built, a carpenter ant
  /// pair comes to build it ([_sendAnts]): climbing in by the ladder if it
  /// [arrive]s (just placed), already at it hammering if not (at load).
  Future<void> _addThing(
    Thing thing, {
    required bool animate,
    required bool arrive,
  }) async {
    final kind = content.thing(thing.kind);
    if (kind == null) return;
    final foot = map.bed.siteOf(kind, thing.plot);
    final batch = await _thingBatch(kind);
    final sprite = ThingSprite(
      thing: thing,
      kind: kind,
      foot: foot,
      slot: batch.add(),
      under: kind.flows ? batch.add() : null,
    );
    final at = gardenTime;
    if (!thing.builtAt(kind, at)) {
      sprite.building = kind.buildFrameAt(thing.buildShare(kind, at));
    }
    final movedIn = kind.delivered && arrive && !reduceMotion;
    sprite.arriving = movedIn;
    thingSprites.add(sprite);
    world.add(sprite);
    if (sprite.building != null) await _sendAnts(sprite, arrive: arrive);
    if (movedIn) await _sendMovers(sprite);
    if (animate) {
      for (final c in critterSprites) {
        c.wander.notice(foot);
      }
    }
  }

  /// The pair of carpenter ants who build things: the first works on the
  /// thing's left, the second on its right.
  static const builderIds = ['ant_randy', 'ant_chip'];

  /// How far back from the front-most nodes the ladder's corner nodes may
  /// be, art pixels (the front lane's ends sit behind the plots' spots).
  static const cornerReach = 40.0;

  /// How long after the first the second ant sets off, seconds.
  static const builderFollows = 0.4;

  /// How far past the room's bottom they carry the ladder in from and off
  /// to, art pixels: far enough that none of them shows.
  static const carryOffBy = 20.0;

  /// Sends the carpenter ants ([builderIds]) to build [thing]: they run in
  /// from off-screen below carrying the [Ladder] and put it up beside the
  /// planter's nearer side (nearer the front row's end node, where they
  /// step onto the moss) ([LadderTrip]), climb it one after the other
  /// ([builderFollows]), step over the rim and walk the paths to the
  /// thing's eating spots, one each side (both to the one it has, if it
  /// has one), then to its `reach` beside it (`VisitorKind.reach`), where
  /// they work in turn; already there, the ladder up, if not [arrive].
  /// They leave the same way, down the ladder, then take it down and run
  /// off with it.
  Future<void> _sendAnts(ThingSprite thing, {required bool arrive}) async {
    final site = thing.foot;
    // In at a front corner, the nearer one, so they walk across to it:
    // the ends of the front of the moss's nodes.
    final front = map.nodes.map((n) => n.at.dy).reduce(math.max);
    final row = map.nodes.where((n) => n.at.dy >= front - cornerReach).toList()
      ..sort((a, b) => a.at.dx.compareTo(b.at.dx));
    final fromLeft =
        (site.dx - row.first.at.dx).abs() <= (row.last.at.dx - site.dx).abs();
    final entry = fromLeft ? row.first : row.last;
    final lead = content.visitor(builderIds.first);
    final story = thing.kind.story;
    final squeeze = story == null
        ? StorySqueeze.none
        : StorySqueeze.fit(
            story,
            site,
            MossEdges.leftAt(site.dy),
            MossEdges.rightAt(site.dy),
          );
    LadderTrip tripFor({required bool there}) => LadderTrip(
      foot: Ladder.foot,
      offRow: TerrariumArt.roomRect.bottom + carryOffBy,
      pace: (lead?.speed ?? 30) * BuildVisit.scamper,
      left: fromLeft,
      width: TerrariumArt.size.width,
      there: there,
    );
    // How long after they're placed they'd get to it, coming in: when
    // the story can start, the same at load as when placed.
    final upIn = tripFor(there: false).upIn;
    var arriveIn = 0.0;
    final trip = LadderTrip(
      foot: Ladder.foot,
      offRow: TerrariumArt.roomRect.bottom + carryOffBy,
      pace: (lead?.speed ?? 30) * BuildVisit.scamper,
      left: fromLeft,
      width: TerrariumArt.size.width,
      there: !arrive,
    );
    final ants = <CarpenterAnt>[];
    for (final (i, id) in builderIds.indexed) {
      final kind = content.visitor(id);
      if (kind == null) continue;
      final (side, other) = i == 0
          ? (PlantSide.left, PlantSide.right)
          : (PlantSide.right, PlantSide.left);
      final spot = _nodeBeside(thing, side) ?? _nodeBeside(thing, other);
      final sign = side == PlantSide.left ? -1.0 : 1.0;
      final first = story?.poseOf(id, 0, squeeze: squeeze);
      final stand = first != null
          ? site + first.at
          : ui.Offset(site.dx + sign * kind.reach, spot?.at.dy ?? site.dy + 2);
      final route = spot == null ? null : map.route(entry.id, spot.id);
      final foot = Ladder.sideOf(Ladder.foot, left: fromLeft);
      final top = Ladder.sideOf(Ladder.top, left: fromLeft);
      final over = Ladder.sideOf(Ladder.top + Ladder.stepOver, left: fromLeft);
      final way = [
        if (i > 0) trip.chipFrom,
        foot,
        top,
        over,
        ...route == null ? [entry.at] : map.pathOf(route),
        stand,
      ];
      final ant = CarpenterAnt(
        kind: kind,
        thing: thing.thing,
        visit: BuildVisit(
          way: way,
          site: site,
          speed: kind.speed,
          gaits: i > 0
              ? const [Gait.floor, Gait.climb, Gait.over]
              : const [Gait.climb, Gait.over],
          rung: (top - foot).distance / Ladder.rungs,
          stride: kind.stride,
          work: kind.work,
          cheer: kind.cheer,
          hop: kind.cheerHop,
          water: thing.kind.waterAt(site),
          there: !arrive,
          still: reduceMotion,
          delay: trip.upIn + i * builderFollows,
          workFrom: i / builderIds.length,
        ),
        slot: (await _visitorBatch(kind)).add(),
        trip: trip,
        index: i,
        headlamp: lighting.dark,
      );
      ants.add(ant);
      final coming = BuildVisit(
        way: way,
        site: site,
        speed: kind.speed,
        gaits: ant.visit.gaits,
        rung: ant.visit.rung,
      );
      arriveIn = math.max(
        arriveIn,
        upIn + i * builderFollows + coming.travelTime,
      );
    }
    if (ants.isEmpty) return;
    final ready = thing.thing.readyAt(thing.kind);
    if (story != null && ready != null) {
      final build = thing.kind.buildTime.inMicroseconds / 1e6;
      final fit = BuildShow.fit(
        story,
        build / math.max(playRate, 1e-6) - arriveIn,
        // Its own way each build, and the same one opened again partway.
        seed: ready.millisecondsSinceEpoch ~/ 1000,
      );
      final show = BuildShow(
        story: story,
        thing: thing,
        cut: fit.cut,
        pace: fit.pace,
        readyAt: ready,
        arriveIn: arriveIn,
        squeeze: squeeze,
      );
      for (final id in story.pieceIds) {
        show.pieces.add(
          BuildPiece(
            id: id,
            kind: thing.kind,
            slot: (await _thingBatch(thing.kind)).add(),
          ),
        );
      }
      buildShows.add(show);
      show.parts.forEach(world.add);
    }
    // All together once they've all loaded, so the trip never starts
    // without them nor is taken down for want of them.
    final carried = LadderSprite(
      trip: trip,
      slot: (await _ladderBatch()).add(),
    );
    ladder = carried;
    for (final ant in ants) {
      carpenterAnts.add(ant);
      world.add(ant);
    }
    world.add(carried);
  }

  /// How far past the room's bottom the movers run in from and off to,
  /// art pixels: with the thing held up overhead, far enough that none of
  /// it shows.
  static const moveOffBy = 130.0;

  /// Sends the carpenter ants ([builderIds]) to move [thing] in, a light
  /// one that's `ThingKind.delivered` and just placed, like movers: they
  /// run up the floor beside the planter's nearer side with it held up
  /// between them, hop up onto the rim, carry it across to its plot along
  /// the paths, set it down, cheer and scamper back off ([MoveIn]). It's
  /// there once they've set it down ([_moveThingsIn]).
  Future<void> _sendMovers(ThingSprite thing) async {
    final site = thing.foot;
    final front = map.nodes.map((n) => n.at.dy).reduce(math.max);
    final row = map.nodes.where((n) => n.at.dy >= front - cornerReach).toList()
      ..sort((a, b) => a.at.dx.compareTo(b.at.dx));
    final fromLeft =
        (site.dx - row.first.at.dx).abs() <= (row.last.at.dx - site.dx).abs();
    final entry = fromLeft ? row.first : row.last;
    final (side, other) = fromLeft
        ? (PlantSide.left, PlantSide.right)
        : (PlantSide.right, PlantSide.left);
    final spot = _nodeBeside(thing, side) ?? _nodeBeside(thing, other);
    final route = spot == null ? null : map.route(entry.id, spot.id);
    final rim = Ladder.sideOf(Ladder.top + Ladder.stepOver, left: fromLeft);
    final kinds = [for (final id in builderIds) content.visitor(id)];
    if (kinds.any((k) => k == null)) {
      thing.arriving = false;
      await _redrawGround();
      return;
    }
    final move = MoveIn(
      way: [
        rim,
        ...route == null ? [entry.at] : map.pathOf(route),
        site,
      ],
      floor: Ladder.sideOf(Ladder.foot, left: fromLeft),
      rim: rim,
      offRow: TerrariumArt.roomRect.bottom + moveOffBy,
      fromLeft: fromLeft,
      strides: [for (final k in kinds) k!.stride],
    );
    final ants = [
      for (final (i, k) in kinds.indexed)
        MoverAnt(
          kind: k!,
          move: move,
          index: i,
          headlamp: lighting.dark,
          slot: (await _visitorBatch(k)).add(),
        ),
    ];
    moveIns.add((move: move, thing: thing));
    thing.carried = move.load;
    for (final a in ants) {
      movers.add(a);
      world.add(a);
    }
  }

  /// Each frame: each move goes on, its thing carried where it has it;
  /// set down, the thing's there on its plot: it pops (not with Reduce
  /// Motion), casts its shadow, critters near it turn to look and the
  /// screen hears of it ([onThingBuilt]). The movers go once they've
  /// scampered off.
  void _moveThingsIn(double dt) {
    for (final m in [...moveIns]) {
      m.move
        ..still = reduceMotion
        ..update(dt);
      final t = m.thing;
      if (t.arriving && m.move.delivered) {
        t
          ..arriving = false
          ..carried = null;
        if (!reduceMotion) t.pop();
        for (final c in critterSprites) {
          c.wander.notice(t.foot);
        }
        async.unawaited(_redrawGround());
        onThingBuilt?.call(t.kind);
      } else if (t.arriving) {
        t.carried = m.move.load;
      }
      if (m.move.gone) moveIns.remove(m);
    }
    movers.removeWhere((a) => a.move.gone);
  }

  /// Plays each [BuildShow]: each ant at the thing does what its story
  /// has it doing now, and the thing shows its frame.
  void _actStories() {
    for (final show in buildShows) {
      final ants = [
        for (final a in carpenterAnts)
          if (a.thing == show.thing.thing) a,
      ];
      show.act(show.storyTime(gardenTime, playRate), ants, still: reduceMotion);
    }
  }

  /// The ladder's frames: beside the left side, then mirrored for the
  /// right.
  Future<SpriteBatch> _ladderBatch() => _batch('ladder', () async {
    final colors = await images.load(Ladder.sheet);
    return SpriteSheet(
      colors: colors,
      index: await PaletteIndex.of(colors),
      normal: await images.load(Ladder.normal),
      occlusion: await images.load(Ladder.occlusion),
      haze: await images.load(Ladder.haze),
      cell: Ladder.size,
      columns: Ladder.frames.length,
      footRow: Ladder.foot.dy,
    );
  });

  /// A visitor's frames, rows facing right then rows facing left.
  Future<SpriteBatch> _visitorBatch(VisitorKind kind) =>
      _batch('visitor:${kind.id}', () async {
        final colors = await images.load(kind.sheet);
        return SpriteSheet(
          colors: colors,
          index: await PaletteIndex.of(colors),
          normal: await images.load(kind.normal),
          occlusion: await images.load(kind.occlusion),
          haze: await images.load(kind.haze),
          cell: kind.size,
          columns: kind.columns,
          footRow: kind.foot.dy,
        );
      });

  /// A kind of thing's frames, side by side.
  Future<SpriteBatch> _thingBatch(ThingKind kind) =>
      _batch('thing:${kind.id}', () async {
        final colors = await images.load(kind.sheet);
        return SpriteSheet(
          colors: colors,
          index: await PaletteIndex.of(colors),
          normal: await images.load(kind.normal),
          occlusion: await images.load(kind.occlusion),
          haze: await images.load(kind.haze),
          cell: kind.size,
          columns: kind.frames.length,
          footRow: kind.foot.dy,
        );
      });

  Future<void> _addPlant(Plant plant) async {
    final type = content.plant(plant.type);
    final foot = map.bed.footOf(plant.plot);
    final sprite = PlantSprite(
      plant: plant,
      type: type,
      foot: foot,
      slot: (await _plantBatch(type)).add(),
    )..popIn(animate: !reduceMotion && !plant.isSeed);
    final patch = SoilPatchSprite(
      plant: sprite,
      slot: (await _patchBatch(type)).add(),
    );
    plantSprites.add(sprite);
    soilPatches.add(patch);
    plantFeet = [...plantFeet, foot];
    world.addAll([patch, sprite, if (plant.isSeed) SowingSprite(sprite)]);
    for (final c in critterSprites) {
      c.wander
        ..plants = plantFeet
        ..notice(foot);
    }
    onGardenChanged?.call(gardenNow);
    await _redrawGround();
  }

  /// Where a plant's top is in the jar, in art pixels: over its foot, at
  /// the top of its stage's painted pixels.
  ui.Offset topOf(PlantSprite plant) {
    if (plant.plant.isSeed) return plant.foot - const ui.Offset(0, seedTop);
    final top = _stageBounds[plant.type.id]?[plant.stage].top ?? 0;
    return ui.Offset(plant.foot.dx, plant.foot.dy - plant.type.foot.dy + top);
  }

  /// How far over a seed's foot its watering drop shows, in art pixels.
  static const seedTop = 8.0;

  /// Where a plant's stage [stage] has painted pixels in the jar, in art
  /// pixels (its whole canvas if the bounds aren't read yet).
  ui.Rect drawnAt(PlantSprite plant, int stage) {
    final bounds = _stageBounds[plant.type.id];
    final drawn = bounds != null && stage < bounds.length
        ? bounds[stage]
        : ui.Offset.zero & plant.type.size;
    return drawn.shift(plant.foot - plant.type.foot);
  }

  /// Which way [plant] steps aside to let the player watch a plant behind
  /// it grow ([PlantSprite.makesWay]): -1 to the left, 1 to the right, 0
  /// when nothing behind it is growing. It makes way for a plant growing
  /// ([PlantSprite.showingGrowth]) whose foot is behind its own and that it
  /// covers at least [makeWayOverlap] of (its painted pixels' bounds over
  /// the bounds of the stage the other is growing into), leaning away from
  /// it (right, if they stand in line).
  int makeWayOf(PlantSprite plant) {
    if (plant.plant.isSeed) return 0;
    ui.Rect? mine;
    var most = 0.0;
    var side = 0;
    for (final g in plantSprites) {
      if (identical(g, plant) || !g.showingGrowth || g.footY >= plant.footY) {
        continue;
      }
      mine ??= drawnAt(plant, plant.stage);
      final last = g.type.stages.length - 1;
      final into = drawnAt(g, math.min(g.goal.floor() + 1, last));
      final over = mine.intersect(into);
      if (over.width <= 0 || over.height <= 0) continue;
      final share =
          over.width * over.height / math.max(1, into.width * into.height);
      if (share < makeWayOverlap || share <= most) continue;
      most = share;
      side = plant.foot.dx < g.foot.dx ? -1 : 1;
    }
    return side;
  }

  /// The least share of a growing plant a plant in front covers for it to
  /// step aside ([makeWayOf]).
  static const makeWayOverlap = 0.08;

  /// How a bug walking through [plant] brushes it ([PlantSprite.brush]):
  /// [side] the way its top bends (away from the bug: -1 left, 1 right),
  /// [strength] how much, 0 to 1, and whether the bug is [behind] its foot
  /// (so it goes see-through to show it). A bug walking onto an eating
  /// spot between two plants crosses their foot rows, where it swaps from
  /// drawn behind them to drawn in front: the plant parting and fading as
  /// it comes softens the swap. The strongest is closest in depth (within
  /// [brushBehind] rows behind its foot, [brushFront] in front) times how
  /// much of the bug's body is across it.
  ({double side, double strength, bool behind}) brushOf(PlantSprite plant) {
    var best = 0.0;
    var side = 0.0;
    var behind = false;
    if (plant.plant.isSeed) return (side: 0, strength: 0, behind: false);
    ui.Rect? mine;
    for (final c in critterSprites) {
      if (c.egg != null || !c.wander.walking) continue;
      final d = plant.footY - c.footY;
      final deep = d >= 0 ? 1 - d / brushBehind : 1 + d / brushFront;
      if (deep <= 0) continue;
      mine ??= drawnAt(plant, plant.stage);
      final body = c.hitBox(zoom: double.infinity);
      final across =
          math.min(mine.right, body.right) - math.max(mine.left, body.left);
      if (across <= 0) continue;
      final wide = math.min(body.width, mine.width);
      final strength = deep * math.min(1.0, across / (wide * brushAcross));
      if (strength <= best) continue;
      best = strength;
      side = c.at.dx > plant.foot.dx ? -1 : 1;
      behind = d >= 0;
    }
    return (side: side, strength: best, behind: behind);
  }

  /// How many rows behind a plant's foot a walking bug starts to brush it,
  /// and how many in front it still does ([brushOf]).
  static const brushBehind = 14.0, brushFront = 5.0;

  /// The share of the narrower of a bug's body and a plant across each
  /// other for the bug to brush it fully ([brushOf]).
  static const brushAcross = 0.5;

  /// The seed being sown ([startSowing]), or null.
  PlantSprite? get sowing => _sowingEffects?.plant;

  /// The trowel and what flies off it while sowing, or null.
  SowingEffects? get sowingEffects => _sowingEffects;
  SowingEffects? _sowingEffects;

  /// Starts (or picks up again) sowing [seed], a seed not yet patted down
  /// (`Plant.sowing`): each tap on its plot is a step ([sowTapAt]).
  void startSowing(PlantSprite seed) {
    if (!isLoaded || !seed.plant.isSeed || seed.plant.sown) return;
    if (sowing == seed) return;
    stopPlanting();
    stopSowing();
    world.add(_sowingEffects = SowingEffects(seed, random: random));
    _comeToWatch(seed);
  }

  /// The nearest critter on the ground walks over to watch [seed] being
  /// sown ([Wander.watch]), from beside the hole ([watchSpots]), so the
  /// trowel's swing never hides its face.
  void _comeToWatch(PlantSprite seed) {
    final near = [...critterSprites]
      ..sort(
        (a, b) =>
            (a.at - seed.foot).distance.compareTo((b.at - seed.foot).distance),
      );
    final spots = watchSpots(seed.plant.plot);
    for (final c in near) {
      if (c.wander.watch(seed.foot, from: spots)) return;
    }
  }

  /// Where a critter watches [plot] being sown from, best first: beside
  /// its hole, on its left (the trowel pats with its handle reaching off
  /// to the right, and the seed bag hangs on the right), then its right.
  List<String> watchSpots(String plot) => [
    for (final side in [PlantSide.left, PlantSide.right])
      ?map.spotNode(plot, side)?.id,
  ];

  /// The critters near [seed] cheer as it's tucked in: whoever came to
  /// watch, and anyone else within [Wander.noticeRange].
  void _cheerFor(PlantSprite seed) {
    for (final c in critterSprites) {
      final watching = c.wander.visiting == seed.foot;
      if (watching || (c.at - seed.foot).distance <= Wander.noticeRange) {
        c.tap(seed.foot);
      }
    }
  }

  /// Stops sowing; the seed stays as far as it got (saved).
  void stopSowing() {
    _sowingEffects?.removeFromParent();
    _sowingEffects = null;
  }

  /// A tap at [screenPoint] while sowing ([sowTapAt]).
  SowTap sowTap(ui.Offset screenPoint) {
    final f = fit;
    if (f == null || sowing == null) return SowTap.missed;
    return sowTapAt(f.toArt(screenPoint));
  }

  /// A tap at [at] (art pixels) while sowing: on the seed's plot (its patch
  /// or within [plantReach], or its finger-sized box), or on the seed bag
  /// once the hole's dug ([SowingEffects.bagBox]), the next step: a
  /// scoop dug, the seed dropped in. The soil isn't patted by a tap: once
  /// the seed's in, the trowel pats it down by itself ([sowAutoPat]), and
  /// a tap then does nothing. The seed takes the
  /// step at once (critters near turn to look and the garden is saved);
  /// the trowel plays it ([SowingEffects.play]) and the ground, the finger
  /// and the hint follow when it strikes ([onSowStrike]). Once it's patted
  /// down ([SowTap.covered]) and the trowel has gone, sowing's done
  /// ([onSowDone]): it waits for water.
  SowTap sowTapAt(ui.Offset at) {
    final effects = _sowingEffects;
    if (!isLoaded || effects == null) return SowTap.missed;
    final seed = effects.plant;
    if (!seed.plant.isSeed || seed.plant.sown) return SowTap.missed;
    final plot = seed.plant.plot;
    final drawn = ui.Rect.fromCenter(center: seed.foot, width: 1, height: 1);
    final onIt =
        map.bed.plotNear(at, reach: plantReach) == plot ||
        seed.hitBox(drawn, zoom: fit?.zoom ?? 1).contains(at);
    // Waiting for the seed, a tap on the seed bag pours it in too.
    final onBag =
        Sowing.phaseOf(seed.plant.sowing!) == SowPhase.sow &&
        effects.bagBox(zoom: fit?.zoom ?? 1).contains(at);
    if (!onIt && !onBag) return SowTap.missed;
    // The pat plays by itself: watch it.
    if (Sowing.phaseOf(seed.plant.sowing!) == SowPhase.pat) {
      return SowTap.missed;
    }
    return _sowStep(effects, seed);
  }

  /// The trowel's over the hole with the seed in ([effects]): it pats the
  /// soil down by itself, a big wind-up and slam, as if tapped.
  void sowAutoPat(SowingEffects effects) {
    if (effects != _sowingEffects) return;
    final seed = effects.plant;
    if (!seed.plant.isSeed || seed.plant.sown) return;
    if (Sowing.phaseOf(seed.plant.sowing!) != SowPhase.pat) return;
    _sowStep(effects, seed);
  }

  /// [seed] takes its next step of sowing: critters near turn to look, the
  /// garden is saved, and the trowel ([effects]) plays it.
  SowTap _sowStep(SowingEffects effects, PlantSprite seed) {
    final steps = seed.plant.sowing!;
    final next = seed.plant.sowStep();
    seed.sow(next);
    final done = next.sowing!;
    final tap = switch (Sowing.phaseOf(steps)) {
      SowPhase.dig =>
        Sowing.phaseOf(done) == SowPhase.dig ? SowTap.dug : SowTap.holeDug,
      SowPhase.sow => SowTap.seeded,
      SowPhase.pat => next.sown ? SowTap.covered : SowTap.patted,
      SowPhase.water => SowTap.missed,
    };
    for (final c in critterSprites) {
      c.wander.notice(seed.foot);
    }
    onGardenChanged?.call(gardenNow);
    effects.play(tap, done);
    return tap;
  }

  /// Called when the trowel strikes a step ([SowingEffects]): the screen's
  /// haptic and hint.
  void Function(SowTap tap)? onSowStrike;

  /// Called when sowing's done, the seed patted down and the trowel gone:
  /// the screen takes the can out.
  void Function()? onSowDone;

  /// Called when a watered seed's sprout bursts up out of the soil
  /// ([SproutBurst]): the screen's haptic.
  void Function()? onSprout;

  /// [sprite]'s sprout burst up out of the soil ([SproutBurst]): its
  /// shadow falls on the ground, and the screen's told.
  void sproutBurst(PlantSprite sprite) {
    onSprout?.call();
    _redrawGround();
  }

  /// The trowel struck [tap]'s step.
  void sowStruck(SowTap tap) {
    if (tap == SowTap.covered) {
      if (_sowingEffects?.plant case final seed?) _cheerFor(seed);
    }
    onSowStrike?.call(tap);
  }

  /// Called when a scoop turns up a surprise ([SoilSurprise]): the
  /// screen's haptic.
  void Function(SoilSurpriseKind kind)? onSowSurprise;

  /// A scoop turned up [kind]: critters near turn to look.
  void sowSurprised(SoilSurpriseKind kind) {
    final seed = _sowingEffects?.plant;
    if (seed != null) {
      for (final c in critterSprites) {
        c.wander.notice(seed.foot);
      }
    }
    onSowSurprise?.call(kind);
  }

  /// [effects] is done: the seed's patted down and the trowel's gone. What
  /// still flies lands first.
  void sowDone(SowingEffects effects) {
    if (_sowingEffects != effects) return;
    _sowingEffects = null;
    onSowDone?.call();
  }

  /// The soil patch [plant] stands in.
  SoilPatchSprite? _soilOf(PlantSprite plant) {
    final i = plantSprites.indexOf(plant);
    return i < 0 || i >= soilPatches.length ? null : soilPatches[i];
  }

  /// Shows each plant's soil wet while it is at [at] ([SoilPatch.wet]),
  /// dry once it's dried. At load, after a watering and at each [grow]
  /// check.
  void dampen(DateTime at) {
    for (var i = 0; i < plantSprites.length && i < soilPatches.length; i++) {
      final s = plantSprites[i];
      soilPatches[i].wet = s.plant.dryIn(s.type, at) != null;
    }
  }

  /// The golden drops over the plants that have nectar ready
  /// ([NectarGuide]), or null before load.
  NectarGuide? _nectarGuide;

  /// How far over a plant's water drop its nectar drop sits when both
  /// show, in art pixels.
  static const nectarOverWater = 6.0 * TerrariumArt.coarse;

  /// Each plant with a drop of nectar ready now, and where its drop is
  /// drawn (its bottom middle, art pixels): over its top, as the water's
  /// drop, and over that drop if it shows too.
  List<({PlantSprite sprite, ui.Offset at})> nectarDrops() {
    final now = gardenTime;
    return [
      for (final s in plantSprites)
        if (s.plant.nectarReady(s.type, now))
          (
            sprite: s,
            at:
                topOf(s) -
                ui.Offset(
                  0,
                  WateringGuide.gap * TerrariumArt.coarse +
                      (s.plant.canWater(s.type, now) ? nectarOverWater : 0),
                ),
          ),
    ];
  }

  /// The plant whose drop of nectar a tap at [at] (art pixels) picks: one
  /// whose drop is within a finger ([PlantSprite.minTapSize]) of it, the
  /// nearest, else the plant there ([plantAt]) if it has one ready.
  PlantSprite? nectarAt(ui.Offset at) {
    final reach = PlantSprite.minTapSize / 2 / (fit?.zoom ?? 1);
    PlantSprite? near;
    var nearest = double.infinity;
    for (final d in nectarDrops()) {
      // The drop's middle, a few coarse pixels over its bottom.
      final middle = d.at - const ui.Offset(0, 2.5 * TerrariumArt.coarse);
      final off = middle - at;
      if (off.dx.abs() > reach || off.dy.abs() > reach) continue;
      if (off.distanceSquared < nearest) {
        nearest = off.distanceSquared;
        near = d.sprite;
      }
    }
    if (near != null) return near;
    final plant = plantAt(at);
    if (plant != null && plant.plant.nectarReady(plant.type, gardenTime)) {
      return plant;
    }
    return null;
  }

  /// A tap at [screenPoint] (logical pixels) on a drop of nectar
  /// ([nectarAt]): picks it ([pickNectar]). Null if there's no drop there;
  /// else what [pickNectar] says.
  NectarPick? nectarTap(ui.Offset screenPoint) {
    final f = fit;
    if (f == null || !isLoaded) return null;
    final plant = nectarAt(f.toArt(screenPoint));
    return plant == null ? null : pickNectar(plant);
  }

  /// Whether the nectar jar has room for a picked drop (always, in a jar
  /// with no bank).
  bool get nectarRoom {
    final w = _wallet;
    return w == null || w.nectar < Wallet.nectarMost;
  }

  /// Picks [sprite]'s drop of nectar into the jar (it must have one ready:
  /// `Plant.nectarReady`): the drop rises away, the next starts filling
  /// while its soil is wet, critters near it turn to look, and the garden
  /// and the bank are saved. A full jar ([Wallet.nectarMost]) leaves it on
  /// the plant.
  NectarPick pickNectar(PlantSprite sprite) {
    final now = gardenTime;
    final w = _wallet;
    if (w != null && w.nectar >= Wallet.nectarMost) return NectarPick.full;
    final drop = nectarDrops().where((d) => d.sprite == sprite).firstOrNull;
    sprite.becomes(sprite.plant.picked(sprite.type, now));
    if (drop != null) _nectarGuide?.picked(drop.at);
    for (final c in critterSprites) {
      c.wander.notice(sprite.foot);
    }
    onGardenChanged?.call(gardenNow);
    if (w != null) {
      _wallet = w.withNectar(1);
      onWalletChanged?.call(_wallet!);
    }
    onNectarPicked?.call(drop?.at ?? topOf(sprite));
    return NectarPick.picked;
  }

  /// Whether any plant in the jar can be watered now.
  bool get anyToWater =>
      plantSprites.any((s) => s.plant.canWater(s.type, gardenTime));

  /// The tops of the plants that can be watered now ([topOf]).
  List<ui.Offset> thirstyTops() {
    final at = gardenTime;
    return [
      for (final s in plantSprites)
        if (s.plant.canWater(s.type, at)) topOf(s),
    ];
  }

  /// Whether watering is on ([startWatering]). The drops over thirsty
  /// plants ([WateringGuide]) show whether it is or not.
  bool get watering => _watering;
  bool _watering = false;

  /// Starts watering, until [stopWatering].
  void startWatering() {
    if (!isLoaded || watering) return;
    _watering = true;
  }

  void stopWatering() => _watering = false;

  /// Seconds the jar has been running, for [WateringRun]'s gap.
  double _clockSeconds = 0;

  /// The current run of waterings: how many so far, and when the last was.
  int _runWaterings = 0;
  double _lastWatering = double.negativeInfinity;

  /// A tap at [screenPoint] while watering ([wateringTapAt]).
  WateringTap waterTap(ui.Offset screenPoint) {
    final f = fit;
    if (f == null || !watering) return const WateringTap.missed();
    return wateringTapAt(f.toArt(screenPoint));
  }

  /// A tap at [at] (art pixels) while watering: a plant there ([plantAt])
  /// with dry soil is watered ([water]); one still wet, or grown and whole,
  /// says so. A grown one with bites out of it is watered so they grow
  /// back.
  WateringTap wateringTapAt(ui.Offset at) {
    if (!isLoaded) return const WateringTap.missed();
    final sprite = plantAt(at);
    if (sprite == null) return const WateringTap.missed();
    final now = gardenTime;
    final plant = sprite.plant;
    final type = sprite.type;
    // A seed is never grown, even of a kind with one stage: watering wakes it.
    if (!plant.isSeed &&
        plant.stageAt(type, now) >= type.stages.length - 1 &&
        !plant.needsRegrowing(type, now) &&
        !plant.wantsNectar(type, now)) {
      return WateringTap.grown(
        type.name,
        nectar: plant.nectarReady(type, now),
        mist: plant.wantsMisting(type, now),
      );
    }
    if (plant.dryIn(type, now) case final wait?) {
      return WateringTap.stillWet(type.name, wait);
    }
    return water(sprite);
  }

  /// Takes a bite out of [sprite]'s plant on [side] just now (it must
  /// have one left there: `Plant.bitesLeft`): it shows the bite and pops
  /// (not with Reduce Motion), and the garden is saved.
  void bite(PlantSprite sprite, PlantSide side) {
    final now = gardenTime;
    sprite.eat(
      sprite.plant.eaten(sprite.type, now, side),
      now,
      animate: !reduceMotion,
    );
    onGardenChanged?.call(gardenNow);
  }

  /// Debug: a bite out of the first grown plant with one left, from its
  /// left side if it can, else its right. Returns whether it bit one.
  bool biteAny() {
    if (!isLoaded) return false;
    final now = gardenTime;
    for (final s in plantSprites) {
      for (final side in PlantSide.values) {
        if (s.plant.bitesLeft(s.type, now, side) > 0) {
          bite(s, side);
          return true;
        }
      }
    }
    return false;
  }

  /// Waters [sprite]'s plant just now (it must be dry): its soil is wet
  /// and it grows a step over the next while, which it's drawn growing at
  /// once (`Plant.wateredPosition`); nibbled, a bite grows back as the
  /// water soaks in. Water splashes on its soil
  /// (bigger each watering of a run), critters near it turn to look, a run
  /// [WateringRun.cheerAt] long has the nearest cheer, and the garden is
  /// saved.
  WateringTap water(PlantSprite sprite) {
    wateredThisVisit++;
    final now = gardenTime;
    final type = sprite.type;
    final number = sprite.plant.wateringNumber(type, now);
    final of = type.wateringsAt(sprite.plant.stageAt(type, now));
    final sprouts = sprite.plant.isSeed;
    final nibbled = !sprouts && sprite.plant.needsRegrowing(type, now);
    final forNectar =
        !sprouts &&
        !sprite.plant.needsRegrowing(type, now) &&
        sprite.plant.wantsNectar(type, now);
    sprite.water(sprite.plant.watered(type, now));
    // Nibbled, a bite grows back as the water soaks in.
    if (nibbled) {
      sprite.showBitesAfter(
        sprite.plant.bittenAt(type, now),
        reduceMotion ? 0 : PlantSprite.soakDelay,
        animate: !reduceMotion,
      );
    }
    // It's drawn growing at once to where this watering will grow it, once
    // the water has soaked in (and a seed has sprouted).
    sprite.growToward(
      sprite.plant.wateredPosition(type),
      delay: reduceMotion ? 0 : PlantSprite.soakDelay,
    );
    if (sprouts) {
      sprite.sprout(animate: !reduceMotion);
      // Its shadow falls on the ground as it bursts up (at once with
      // Reduce Motion).
      if (reduceMotion) {
        _redrawGround();
      } else {
        world.add(SproutBurst(sprite, top: topOf(sprite)));
      }
    }
    _soilOf(sprite)?.wet = true;
    if (_clockSeconds - _lastWatering > WateringRun.gap.inMicroseconds / 1e6) {
      _runWaterings = 0;
    }
    final step = _runWaterings++;
    _lastWatering = _clockSeconds;
    if (!reduceMotion) {
      world.add(
        WaterSplash(
          sprite.foot,
          top: topOf(sprite),
          step: step,
          width: type.patch.size.width,
        ),
      );
    }
    for (final c in critterSprites) {
      c.wander.notice(sprite.foot);
    }
    if (_runWaterings == WateringRun.cheerAt) {
      final near = [...critterSprites]
        ..sort(
          (a, b) => (a.at - sprite.foot).distance.compareTo(
            (b.at - sprite.foot).distance,
          ),
        );
      for (final c in near.take(WateringRun.cheerers)) {
        c.tap(sprite.foot);
      }
    }
    onGardenChanged?.call(gardenNow);
    _earn(Earning.water, topOf(sprite));
    if (sprouts) _earn(Earning.sprout, topOf(sprite));
    if (nibbled) onNibbledWatered?.call(sprite);
    return WateringTap.watered(
      type.name,
      number: number,
      of: of,
      step: step,
      sprouted: sprouts,
      regrew: nibbled && type.nectar == null,
      nectar: forNectar,
    );
  }

  /// A critter stage's sheets: every pose facing right, then (a row down)
  /// every pose facing left.
  Future<SpriteBatch> _critterBatch(CritterStage stage) =>
      _batch('critter:${stage.look.name}', () async {
        final right = stage.look, left = stage.look.facing(Facing.left);
        Future<ui.Image> both(String Function(CritterLook) file) async =>
            _stacked(
              await images.load(file(right)),
              await images.load(file(left)),
            );
        final colors = await both((l) => l.sprite);
        return SpriteSheet(
          colors: colors,
          index: await PaletteIndex.of(colors),
          normal: await both((l) => l.normal),
          occlusion: await both((l) => l.occlusion),
          haze: await both((l) => l.haze),
          cell: stage.size,
          columns: stage.poses.length,
          footRow: stage.foot.dy,
        );
      });

  /// [parts] drawn side by side, in one image.
  static ui.Image _sideBySide(List<ui.Image> parts) {
    if (parts.length == 1) return parts.single;
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    var x = 0;
    for (final p in parts) {
      canvas.drawImage(p, ui.Offset(x.toDouble(), 0), crisp);
      x += p.width;
    }
    final picture = recorder.endRecording();
    final out = Offscreen.image(picture, x, parts.first.height);
    picture.dispose();
    return out;
  }

  /// [rows] one under another, in one image (all as wide).
  static ui.Image _rows(List<ui.Image> rows) {
    if (rows.length == 1) return rows.single;
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    var y = 0;
    for (final r in rows) {
      canvas.drawImage(r, ui.Offset(0, y.toDouble()), crisp);
      y += r.height;
    }
    final picture = recorder.endRecording();
    final out = Offscreen.image(picture, rows.first.width, y);
    picture.dispose();
    return out;
  }

  /// [top] with [bottom] under it, in one image.
  static ui.Image _stacked(ui.Image top, ui.Image bottom) {
    final recorder = ui.PictureRecorder();
    ui.Canvas(recorder)
      ..drawImage(top, ui.Offset.zero, crisp)
      ..drawImage(bottom, ui.Offset(0, top.height.toDouble()), crisp);
    final picture = recorder.endRecording();
    final out = Offscreen.image(picture, top.width, top.height + bottom.height);
    picture.dispose();
    return out;
  }

  /// The light shader, or null if it can't load (the art is drawn unlit).
  static Future<ui.FragmentProgram?> _loadProgram() async {
    try {
      return await ui.FragmentProgram.fromAsset(shaderAsset);
    } on Object {
      return null;
    }
  }

  static const shaderAsset = 'shaders/light.frag';

  bool _showMap = false;
  MapDebug? _mapDebug;
  DepthProbe? _probe;

  bool get showMap => _showMap;

  /// Debug: shows the paths, planting spots and hill fronts, with a probe
  /// walking the paths.
  set showMap(bool show) {
    if (show == _showMap) return;
    _showMap = show;
    if (show) {
      world.addAll([_mapDebug = MapDebug(), _probe = DepthProbe()]);
    } else {
      _mapDebug?.removeFromParent();
      _probe?.removeFromParent();
      _mapDebug = _probe = null;
    }
  }

  /// The critter a tap at [point] (art pixels) lands on: the front-most
  /// whose [CritterSprite.hitBox] holds it, or null.
  CritterSprite? critterAt(ui.Offset point) {
    final zoom = fit?.zoom ?? 1;
    CritterSprite? best;
    for (final c in critterSprites) {
      if (!c.hitBox(zoom: zoom).contains(point)) continue;
      if (best == null || c.footY > best.footY) best = c;
    }
    return best;
  }

  /// The plant a tap at [point] (art pixels) lands on: the front-most
  /// whose painted pixels' bounds hold it; failing that, the one whose
  /// foot is nearest among those whose [PlantSprite.hitBox] (finger-sized,
  /// with its soil patch) holds it; or null. So a tap on a plant picks it
  /// even where a neighbor's finger-sized box reaches over it.
  PlantSprite? plantAt(ui.Offset point) {
    final zoom = fit?.zoom ?? 1;
    ui.Rect drawnOf(PlantSprite p) =>
        _stageBounds[p.type.id]?[p.stage] ?? ui.Offset.zero & p.type.size;
    PlantSprite? on;
    PlantSprite? near;
    var nearest = double.infinity;
    for (final p in plantSprites) {
      final drawn = drawnOf(p);
      if (drawn.shift(p.foot - p.type.foot).contains(point)) {
        if (on == null || p.footY > on.footY) on = p;
      } else if (p.hitBox(drawn, zoom: zoom).contains(point)) {
        final d = (p.foot - point).distanceSquared;
        if (d < nearest) {
          nearest = d;
          near = p;
        }
      }
    }
    return on ?? near;
  }

  /// A tap at [screenPoint] while painting: the plant there takes its
  /// next color ([PlantSprite.paintNext], popping, not with Reduce
  /// Motion) and the garden is saved ([onGardenChanged]). Returns the
  /// plant, or null if the tap missed every plant.
  // --- terrain -----------------------------------------------------------

  /// The ground laid on each tile that isn't moss: a terrain's id by its
  /// tile's id (`Garden.terrain`, `TerrainTile`, `docs/terrain-plan.md`).
  final Map<String, String> _terrain;

  /// Whether any tile has a ground other than moss laid on it (the
  /// terrain milestone, `Milestone.trueIn`).
  bool get terrainLaid => _terrain.isNotEmpty;

  /// The terrain on the tile [tile] (the moss if none's laid).
  TerrainKind terrainOn(String tile) =>
      content.terrain(_terrain[tile] ?? '') ?? content.terrains.first;

  /// The tile under [at] (art pixels), or null off the moss: a few pixels
  /// round it, so a foot just off the moss finds the tile it's at.
  TerrainTile? terrainTileAt(ui.Offset at) {
    final t = _terrainGround;
    if (t == null) return null;
    for (final (dx, dy) in const [(0, 0), (0, 2), (0, -2), (2, 0), (-2, 0)]) {
      final i = t.patches.tileAt(at.dx.floor() + dx, at.dy.floor() + dy);
      if (i != null && i < terrainTiles.length) return terrainTiles[i];
    }
    return null;
  }

  /// The ground and its tiles, or null if the jar has no terrains (or
  /// their art didn't load).
  TerrainGround? get terrainGround => _terrainGround;
  TerrainGround? _terrainGround;

  /// Each tile's terrain (by its place in [terrainTiles]), as its place
  /// in the round, or null for the moss.
  List<int?> _tileTerrain = const [];

  /// The tiles mid-change (by their place in [terrainTiles]): the
  /// terrain each was, how long it's been changing and the share of its
  /// pixels showing the new one, stepped up by [_updateTerrainSwap]. A
  /// drag lays several at once.
  final Map<int, ({int? from, double time, double share})> _swaps = {};

  /// How long a tile takes to change, seconds, in how many steps (each
  /// relays the ground), and how far its puff of specks reaches.
  static const terrainSwapTime = 0.32;
  static const terrainSwapSteps = 4;

  /// The specks a tile puffs as it turns to each terrain, by its id.
  static const terrainSpecks = {
    'moss': SeekPuff.colors,
    'sand': [Palette.dirt4, Palette.dirt5, Palette.dirt6],
    'pebbles': [Palette.rock6, Palette.rock8, Palette.pebble1],
  };

  /// Bumped as the ground is laid again, so an older laying that finishes
  /// late is dropped.
  int _terrainLays = 0;

  Future<TerrainGround?> _loadTerrain(Uint8List index, Uint8List normal) async {
    final round = content.terrains;
    if (round.length < 2) return null;
    _terrain.removeWhere(
      (tile, id) =>
          !TerrainTile.known(tile) || (content.terrain(id)?.base ?? true),
    );
    _syncTileTerrain();
    try {
      return await TerrainGround.load(
        images,
        round,
        width: _groundWidth,
        index: index,
        normal: normal,
        occlusion: _ground,
      );
    } on Object catch (e) {
      debugPrint('the terrain didn\'t load: $e');
      return null;
    }
  }

  void _syncTileTerrain() {
    final round = content.terrains;
    _tileTerrain = [
      for (final t in terrainTiles)
        switch (_terrain[t.id]) {
          final id? => switch (round.indexWhere((t) => t.id == id)) {
            final i when i > 0 => i,
            _ => null,
          },
          null => null,
        },
    ];
  }

  /// Which terrain the pixel at [pixel] of [tile] shows (its place in the
  /// round), mid-change some of the old and some of the new.
  int? _terrainAt(int tile, int pixel) {
    final now = tile < _tileTerrain.length ? _tileTerrain[tile] : null;
    final swap = _swaps[tile];
    if (swap == null) return now;
    final x = pixel % _groundWidth ~/ TerrariumArt.coarse;
    final y = pixel ~/ _groundWidth ~/ TerrariumArt.coarse;
    return _scatter(x, y) < swap.share ? now : swap.from;
  }

  /// A coarse cell's place in the change's scattered order, 0 to 1.
  static double _scatter(int x, int y) {
    var h = (x * 374761393 + y * 668265263) & 0x7fffffff;
    h = ((h ^ (h >> 13)) * 1274126177) & 0x7fffffff;
    return (h & 0xffff) / 0x10000;
  }

  /// Lays the ground again from [_terrainAt]: the art's palette indices,
  /// normals and contact shadows (with the plants' shadows drawn over
  /// them), so the art is relit once.
  Future<void> _layGround() async {
    final t = _terrainGround;
    if (t == null || !litArt.isMounted) return;
    final lay = ++_terrainLays;
    final index = await t.imageOf(t.index(_terrainAt));
    final normal = await t.imageOf(t.normal(_terrainAt));
    if (lay != _terrainLays || !litArt.isMounted) {
      index.dispose();
      normal.dispose();
      return;
    }
    final oldIndex = litArt.index, oldNormal = litArt.normal;
    litArt
      ..index = index
      ..normal = normal;
    oldIndex.dispose();
    if (_terrainLaid) oldNormal.dispose();
    _terrainLaid = true;
    _ground = t.occlusion(_terrainAt);
    await _redrawGround();
  }

  /// The ground being laid now (`_layGround`), done once the art has it;
  /// tests wait on it.
  @visibleForTesting
  Future<void> get groundLaid => _groundLaid;
  Future<void> _groundLaid = Future.value();

  /// Whether the art's normals are a laying of the ground's (not the
  /// image cache's own, which isn't ours to dispose).
  bool _terrainLaid = false;

  /// Hides the grass on ground that isn't moss: a tuft grows only from
  /// moss.
  void _bareTufts() {
    if (_terrainGround == null) return;
    for (final g in grassTufts) {
      final tile = terrainTileAt(g.tuft.foot);
      g.bare = tile != null && _terrain.containsKey(tile.id);
    }
  }

  /// Steps the tiles mid-change on, laying the ground again when any of
  /// them takes a step.
  void _updateTerrainSwap(double dt) {
    if (_swaps.isEmpty) return;
    var stepped = false;
    for (final MapEntry(key: tile, value: swap) in _swaps.entries.toList()) {
      final time = swap.time + dt;
      final steps = (time / terrainSwapTime * terrainSwapSteps).floor();
      final share = (steps / terrainSwapSteps).clamp(0.0, 1.0);
      if (share >= 1) {
        _swaps.remove(tile);
      } else {
        _swaps[tile] = (from: swap.from, time: time, share: share);
      }
      if (share > swap.share) stepped = true;
    }
    if (stepped) _groundLaid = _layGround();
  }

  /// The tile of ground under [at] (art pixels), whatever stands on it,
  /// so a tile hidden behind a plant's leaves can still be reached: the
  /// moss's own tile there, else (a plant's or thing's top sticking out
  /// past the moss) the tile its foot stands on, else the nearest tile a
  /// few pixels round.
  TerrainTile? _groundTileAt(ui.Offset at) {
    final t = _terrainGround;
    if (t == null) return null;
    if (t.patches.tileAt(at.dx.floor(), at.dy.floor()) case final i?
        when i < terrainTiles.length) {
      return terrainTiles[i];
    }
    final standing = plantAt(at)?.foot ?? thingAt(at)?.foot;
    if (standing != null) return terrainTileAt(standing);
    for (final r in const [3, 6]) {
      for (final (dx, dy) in [(0, r), (0, -r), (r, 0), (-r, 0)]) {
        final i = t.patches.tileAt(at.dx.floor() + dx, at.dy.floor() + dy);
        if (i != null && i < terrainTiles.length) return terrainTiles[i];
      }
    }
    return null;
  }

  /// Turns [tile] to [kind] (its place in [terrainTiles]), dithering it
  /// over (at once with Reduce Motion) with a puff of its specks at [at];
  /// critters near look. Not saved: the caller does.
  void _layTile(int index, TerrainKind kind, ui.Offset at) {
    final tile = terrainTiles[index];
    final from = _tileTerrain[index];
    if (kind.base) {
      _terrain.remove(tile.id);
    } else {
      _terrain[tile.id] = kind.id;
    }
    _syncTileTerrain();
    _bareTufts();
    if (reduceMotion) {
      _swaps.clear();
      _groundLaid = _layGround();
    } else {
      // Mid-change already, it carries on from what it was.
      final was = _swaps[index]?.from ?? from;
      _swaps[index] = (from: was, time: 0, share: 0);
      world.add(
        SeekPuff(
          at,
          random: _puffRandom,
          colors: terrainSpecks[kind.id] ?? SeekPuff.colors,
        ),
      );
    }
    for (final c in critterSprites) {
      c.wander.notice(tile.middle);
    }
  }

  /// The terrain the Terrain tool lays, picked above the tool bar: sand,
  /// the first after moss, till another is picked. Moss is a pick too, to
  /// take ground back.
  TerrainKind get terrainPick {
    final round = content.terrains;
    final picked = _terrainPick;
    if (picked != null && round.any((t) => t.id == picked.id)) return picked;
    return round.length > 1 ? round[1] : round.first;
  }

  set terrainPick(TerrainKind kind) => _terrainPick = kind;
  TerrainKind? _terrainPick;

  /// A tap at [screenPoint] (logical pixels on the game's widget) with the
  /// Terrain tool out: the tile of ground under it ([TerrainTile], even
  /// behind a plant or thing) turns to the picked terrain ([terrainPick]),
  /// in a quick scattered dither a coarse pixel at a time (at once with
  /// Reduce Motion), with a puff of its specks; critters near look, and
  /// the garden is saved. Null off the moss, with no terrains or where
  /// it's that terrain already; on a closed terrace, why not.
  TerrainTap? terrainTap(ui.Offset screenPoint) {
    final f = fit;
    if (f == null || !isLoaded || _terrainGround == null) return null;
    final tap = _brushAt(f.toArt(screenPoint));
    if (tap?.kind != null) onGardenChanged?.call(gardenNow);
    return tap;
  }

  /// Where a drag with the Terrain tool was last, art pixels, so a quick
  /// swipe lays every tile it crosses; null when none is going.
  ui.Offset? _terrainLast;

  /// Whether the drag has changed a tile, so it's saved as it ends.
  bool _terrainDragged = false;

  /// Whether a drag with the Terrain tool is laying ground.
  bool get terrainDragging => _terrainLast != null;

  /// A drag starting at [screenPoint] with the Terrain tool out: the
  /// picked terrain is laid on the tile under it, as a tap does, and on
  /// every tile the drag passes over (`terrainMove`), so a path or a whole
  /// terrace is one swipe. Null off the moss or where it's laid already;
  /// on a closed terrace, why not (and the drag lays nothing there).
  TerrainTap? terrainStart(ui.Offset screenPoint) {
    final f = fit;
    if (f == null || !isLoaded || _terrainGround == null) return null;
    _terrainDragged = false;
    _terrainLast = f.toArt(screenPoint);
    return _brushAt(_terrainLast!);
  }

  /// The drag with the Terrain tool moved on to [screenPoint]: every open
  /// tile along the way not already the picked terrain turns to it. Its
  /// last change, or why a closed tile was passed, or null.
  TerrainTap? terrainMove(ui.Offset screenPoint) {
    final f = fit;
    final last = _terrainLast;
    if (f == null || last == null) return null;
    final at = f.toArt(screenPoint);
    _terrainLast = at;
    // A step every couple of pixels, so no tile is skipped.
    final steps = ((at - last).distance / 2).ceil().clamp(1, 400);
    TerrainTap? result;
    for (var k = 1; k <= steps; k++) {
      final p = ui.Offset.lerp(last, at, k / steps)!;
      result = _brushAt(p) ?? result;
    }
    return result;
  }

  /// The drag with the Terrain tool lifted: what it laid is saved.
  void terrainEnd() {
    if (_terrainDragged) onGardenChanged?.call(gardenNow);
    _terrainLast = null;
    _terrainDragged = false;
  }

  /// Lays the picked terrain on the tile at [at] (art pixels).
  TerrainTap? _brushAt(ui.Offset at) {
    final tile = _groundTileAt(at);
    if (tile == null) return null;
    if (tile.terrace >= openTerraces) {
      return TerrainTap(why: Terraces.lockedNote(tile.terrace));
    }
    final brush = terrainPick;
    if (terrainOn(tile.id).id == brush.id) return null;
    _layTile(terrainTiles.indexOf(tile), brush, at);
    if (_terrainLast != null) _terrainDragged = true;
    return TerrainTap(kind: brush, tile: tile.id);
  }

  /// The terrain the pixel at [at] (art pixels) shows, across a border's
  /// dither too, or null where it's the moss or off it.
  TerrainKind? terrainKindAt(ui.Offset at) {
    final t = _terrainGround;
    if (t == null) return null;
    final p = t.patches, x = at.dx.floor(), y = at.dy.floor();
    if (x < 0 || y < 0 || x >= p.width || y >= p.height) return null;
    final tile = p.groundAt(y * p.width + x);
    if (tile == null || tile >= terrainTiles.length) return null;
    if (tile >= _tileTerrain.length || _tileTerrain[tile] == null) return null;
    return terrainOn(terrainTiles[tile].id);
  }

  /// The specks the ground at [at] kicks up (a rake's flecks, a missed
  /// seek's puff), if a terrain other than moss is laid there; else null.
  List<ui.Color>? specksAt(ui.Offset at) {
    final t = _terrainGround;
    if (t == null) return null;
    final tile = t.patches.tileAt(at.dx.floor(), at.dy.floor());
    if (tile == null || tile >= terrainTiles.length) return null;
    if (_tileTerrain[tile] == null) return null;
    return terrainSpecks[terrainOn(terrainTiles[tile].id).id];
  }

  /// Whether the jar can lay ground (it has terrains, and their art
  /// loaded).
  bool get hasTerrain => _terrainGround != null;

  PlantSprite? paintTap(ui.Offset screenPoint) {
    final f = fit;
    if (f == null || !isLoaded) return null;
    final plant = plantAt(f.toArt(screenPoint));
    if (plant == null) return null;
    plant.paintNext(animate: !reduceMotion);
    onGardenChanged?.call(gardenNow);
    return plant;
  }

  /// A tap at [screenPoint] (logical pixels on the game's widget): a
  /// critter there turns to it, hops and beams. Returns whether one did.
  bool tapAt(ui.Offset screenPoint) {
    final f = fit;
    if (f == null || !isLoaded) return false;
    final at = f.toArt(screenPoint);
    final critter = critterAt(at);
    if (critter == null) return false;
    if (critter.egg != null) {
      tapEgg(critter);
      return true;
    }
    return critter.tap(at);
  }

  /// The critter a tap at [screenPoint] (logical pixels on the game's
  /// widget) lands on ([critterAt]), or null.
  CritterSprite? critterAtScreen(ui.Offset screenPoint) {
    final f = fit;
    if (f == null || !isLoaded) return null;
    return critterAt(f.toArt(screenPoint));
  }

  /// [critter]'s nursling (its belly and growth), or null if it isn't
  /// being raised.
  Nursling? nurslingOf(CritterSprite critter) {
    final i = critterSprites.indexOf(critter);
    return i < 0 ? null : _nurslings[i];
  }

  /// The plant a tap at [screenPoint] (logical pixels on the game's
  /// widget) lands on ([plantAt]), or null.
  PlantSprite? plantAtScreen(ui.Offset screenPoint) {
    final f = fit;
    if (f == null || !isLoaded) return null;
    return plantAt(f.toArt(screenPoint));
  }

  /// The plant on [plot] now, or null.
  PlantSprite? plantOnPlot(String plot) {
    for (final s in plantSprites) {
      if (s.plant.plot == plot) return s;
    }
    return null;
  }

  /// Updates the screen's pixel density, refitting if it changed.
  void setDevicePixelRatio(double ratio) {
    if (ratio == devicePixelRatio) return;
    devicePixelRatio = ratio;
    _applyFit();
  }

  @override
  void onGameResize(Vector2 size) {
    super.onGameResize(size);
    _applyFit();
  }

  void _applyFit() {
    if (!hasLayout) return;
    final f = fit = PixelFit.of(ui.Size(size.x, size.y), devicePixelRatio);
    camera.viewfinder.zoom = f.zoom;
    _placeView();
  }

  /// Puts the view where the fit has it, jolted down by the thump now
  /// ([thumpOffset], whole physical pixels).
  void _placeView() {
    final f = fit;
    if (f == null) return;
    camera.viewfinder.position = Vector2(
      f.cameraTopLeft.dx,
      f.cameraTopLeft.dy - thumpOffset / f.scale,
    );
  }

  /// A thump: the whole view jolts down [pixels] physical pixels and
  /// bounces back to rest over a few frames ([thumps], each held
  /// [thumpFrame] seconds), as when the trowel bites in for the last
  /// scoop. Not with Reduce Motion.
  void thump({int pixels = 2}) {
    if (reduceMotion || !thumps.containsKey(pixels)) return;
    _thump = pixels;
    _thumpTime = 0;
    _placeView();
  }

  /// A thump's frames, by how hard it is: how far down the view is, in
  /// physical pixels, each frame (back to rest after the last).
  static const thumps = {
    1: [1, 0, -1],
    2: [2, -1, 1],
    3: [3, -2, 1],
    4: [4, -3, 2, -1],
  };
  static const thumpFrame = 0.035;

  int? _thump;
  double _thumpTime = 0;

  /// How far down the view is jolted now, in physical pixels.
  int get thumpOffset {
    final frames = thumps[_thump];
    if (frames == null) return 0;
    final i = (_thumpTime / thumpFrame).floor();
    return i < frames.length ? frames[i] : 0;
  }

  void _updateThump(double dt) {
    if (_thump == null) return;
    _thumpTime += dt;
    if (_thumpTime >= thumps[_thump]!.length * thumpFrame) _thump = null;
    _placeView();
  }

  /// Whether the jar holds still, unseen, while a demo's practice jar
  /// plays over it (`lib/demo/`), so only one is drawn at a time.
  bool get onHold => _onHold;
  bool _onHold = false;
  set onHold(bool on) {
    if (on == _onHold) return;
    _onHold = on;
    // The dev ticker looks at it each time.
    if (devTicking) return;
    on ? pauseEngine() : resumeEngine();
  }

  /// Whether the game is stepped by the [devSimulator] ticker.
  bool get devTicking => _devTicker != null;

  /// With [devSimulator], stops Flame's own loop (one frame per screen
  /// refresh) and steps the game [devFrameRate] times a second instead;
  /// without, gives the loop back.
  void _applyDevTicker() {
    if (!devSimulator) {
      if (_devTicker == null) return;
      _devTicker!.cancel();
      _devTicker = null;
      if (!_onHold) resumeEngine();
      return;
    }
    if (_devTicker != null) return;
    pauseEngine();
    final since = Stopwatch()..start();
    _devTicker = async.Timer.periodic(
      Duration(microseconds: 1000000 ~/ devFrameRate),
      (_) {
        final dt = since.elapsedMicroseconds / 1e6;
        since.reset();
        if (_onHold) return;
        // Timers stop while the app is in the background: no catching up.
        stepEngine(stepTime: math.min(dt, 0.25));
      },
    );
  }

  @override
  void onRemove() {
    _devTicker?.cancel();
    _devTicker = null;
    if (_party != null) async.unawaited(Sounds.instance.stopSong());
    super.onRemove();
  }

  @override
  void update(double dt) {
    _clockSeconds += dt;
    if (isLoaded) _turnDay();
    if (isLoaded) _runClock(dt);
    if (isLoaded) _tickOpen(dt);
    _updateThump(dt);
    // The ladder's trip moves on before anything is placed by it, so the
    // ants carrying it and it are drawn where the same moment has them.
    ladder?.trip.update(dt);
    // So does a flung pile, carrying its pieces.
    if (flungPile case final b?) {
      b.step(dt);
      if (b.isRemoving || b.isRemoved) flungPile = null;
    }
    if (isLoaded) _moveThingsIn(dt);
    if (isLoaded) _actStories();
    if (isLoaded) _updateTerrainSwap(dt);
    super.update(dt);
    if (_feeding) _updateFeeding();
    if (isLoaded) {
      _updateLitter(dt);
      _updateWarming();
      _updateHatching();
      _updateBuilding();
      _updateCalled(dt);
      _updateJumping();
      _updateParty(dt);
      _updateNapping();
      _updateGrazing();
      _updateMisting(dt);
      _updateBall(dt);
      _updateSeek(dt);
      _updateInvite(dt);
      _updateFirstFlights();
      _updateVisit();
      _updateGreetings(dt);
    }
    // After the plants' own update, so a pop starts on this frame.
    _sinceGrowCheck += dt;
    if (_sinceGrowCheck >= growCheckEvery) {
      _sinceGrowCheck = 0;
      if (_ahead != _savedAhead) {
        _savedAhead = _ahead;
        onClockChanged?.call(_ahead);
      }
      // Kept with any redraw still pending, so waiting on [growing] waits
      // for the shadows too.
      final before = growing;
      growing = Future.wait([before, grow(), _scout()]).then((_) {});
    }
    relight(dt);
  }

  /// Lights what changed, once everything has moved: the art (with the
  /// critters' shadows), then each kind of sprite.
  void relight(double dt) {
    if (!isLoaded || !relightEachFrame) return;
    litArt.relight(
      this,
      dt,
      casts: [
        ...critterShadows,
        for (final a in carpenterAnts)
          if (a.shadow.isMounted) a.shadow,
        for (final a in movers)
          if (a.shadow.isMounted) a.shadow,
        if (ladder case final l?) l.shadow,
        if (litter.pieces.isNotEmpty) debrisShadows,
        if (rake.furrows.isNotEmpty) rakeFurrows,
      ],
      occluders: occluderSprites,
    );
    for (final batch in batches.values) {
      batch.relight(this);
    }
  }
}

/// What a tap did while feeding ([TerrariumGame.feedTapAt]).
enum FeedTap {
  /// It landed on no critter.
  missed,

  /// It fed one, and someone else still has room.
  fed,

  /// It fed one, and now everyone's full (feeding has stopped).
  allFed,

  /// The critter it landed on is too full for more.
  full,

  /// The critter it landed on can't eat just now (in the air).
  busy,

  /// The critter it landed on is grown: it finds its own food.
  grown,

  /// It fed one with the jar's last drop, and someone's still hungry
  /// (feeding has stopped).
  lastDrop,
}

/// A way a bug can meet a throw ([TerrariumGame.throwBall]): where the ball
/// meets it ([BallTouch]), at what point (its front or under its head)
/// and how high, [share] for just where in its flight, how fast the bug
/// scampers there, the weight it's picked with and, for a slow roll, how
/// long it rolls.
class _Touch {
  const _Touch({
    required this.touch,
    required this.move,
    required this.facing,
    required this.at,
    required this.share,
    required this.height,
    required this.hurry,
    required this.weight,
    this.wait = 0,
    this.rollFor,
  });

  final BallTouch touch;

  /// The move it's played with, and the way the bug faces playing it.
  final BallMove move;
  final Facing facing;
  final ui.Offset at;
  final double share, height, hurry, weight;

  /// How long the bug would stand there waiting for it, in seconds.
  final double wait;
  final double? rollFor;
}
