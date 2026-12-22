import 'dart:async';
import 'dart:math' as math;

import 'package:flame/game.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'art/palette.dart';
import 'bank.dart';
import 'bullseye_banner.dart';
import 'leaf_hands.dart';
import 'level_badge.dart';
import 'demo/demo_screen.dart';
import 'demo/demos.dart';
import 'dew_flight.dart';
import 'color_toast.dart';
import 'dev_simulator.dart';
import 'field_book_view.dart';
import 'grow_up_intro.dart';
import 'intro/intro_screen.dart';
import 'letter_sheet.dart';
import 'milestone_card.dart';
import 'frame_stats.dart';
import 'name_sheet.dart';
import 'pixel_sprite.dart';
import 'save/save_store.dart';
import 'scene/layers/rope_basket.dart';
import 'scene/offscreen.dart';
import 'scene/ball_sprite.dart';
import 'scene/bed_pulse.dart';
import 'scene/bug_note.dart';
import 'scene/critter_sprite.dart';
import 'scene/dew_chain.dart';
import 'scene/plant_sprite.dart';
import 'scene/planting_guide.dart';
import 'scene/soil_surprise.dart';
import 'scene/sowing_sprite.dart';
import 'scene/stress.dart';
import 'scene/tap_hint.dart';
import 'scene/terrarium_game.dart';
import 'world/bounce.dart';
import 'scene/watering.dart';
import 'settings.dart';
import 'world/ball.dart';
import 'world/cds.dart';
import 'world/critters.dart';
import 'world/egg_warmth.dart';
import 'world/field_book.dart';
import 'world/letters.dart';
import 'world/milestones.dart';
import 'world/quest_queue.dart';
import 'world/shelf.dart';
import 'world/garden.dart';
import 'world/garden_clock.dart';
import 'world/greeting.dart';
import 'world/hide_and_seek.dart';
import 'world/litter.dart';
import 'world/long_wait.dart';
import 'world/moss_bed.dart';
import 'world/nursery.dart';
import 'world/plants.dart';
import 'world/rake.dart';
import 'world/saw.dart';
import 'sounds.dart';
import 'world/sowing.dart';
import 'world/terrain.dart';
import 'world/stats.dart';
import 'world/terraces.dart';
import 'world/things.dart';
import 'world/tuck_in.dart';
import 'terrain_picker.dart';
import 'welcome_back_card.dart';
import 'world/wallet.dart';

/// The terrarium, full screen.
class TerrariumScreen extends ConsumerStatefulWidget {
  const TerrariumScreen({super.key});

  /// What the hint says while painting, until a plant is tapped.
  static const paintHint = 'Tap a plant to change its color';

  /// The hint while painting: [paintHint] until a plant has been painted,
  /// then none (its color shows at the top instead).
  static String? paintingHint({required bool painted}) =>
      painted ? null : paintHint;

  /// What the hint says with the Terrain tool out, over its picker, until
  /// some ground is laid.
  static const terrainHint = 'Pick one, then tap or swipe the ground';

  @override
  ConsumerState<TerrariumScreen> createState() => _TerrariumScreenState();
}

class _TerrariumScreenState extends ConsumerState<TerrariumScreen>
    with WidgetsBindingObserver {
  late TerrariumGame game;
  bool _devSimulator = false;

  /// Whether the shop is open, and on which tab.
  bool _trayOpen = false;

  /// Whether the tray is up as the boombox's CD picker ([_Shop.cdPick]).
  bool _cdPick = false;
  ShopTab _shopTab = ShopTab.plants;

  /// Whether the field book is open.
  bool _bookOpen = false;

  /// The first milestones (`docs/milestones-plan.md`), as saved.
  Milestones _milestones = Milestones.fresh;

  /// Whether this visit opened a first jar (nothing saved yet).
  bool _firstJar = false;

  /// The tools on the bar ([Settings.toolsShown]): a jar starts with
  /// Shop alone and each tool joins as its milestone comes up or it
  /// first has something to do ([_toolWanted]), so nothing's introduced
  /// before it matters.
  Set<JarTool> _shownTools = {...JarTool.values};

  /// The tools that came up this visit, which pop in as they do.
  final _newTools = <JarTool>{};

  /// Reads which tools have come up.
  void _readTools() {
    final saved = ref.read(settingsProvider).toolsShown;
    if (_stress != null) return;
    if (saved == null) {
      // The bar starts with Shop alone (saved once it's loaded: not
      // while building); a save from before the tools came up one by one
      // brings up what it has to do as it opens.
      _shownTools = {JarTool.shop};
      return;
    }
    _shownTools = {
      JarTool.shop,
      for (final t in JarTool.values)
        if (saved.contains(t.name)) t,
    };
  }

  /// Whether [tool] comes up on the bar now ([toolWanted]): once its
  /// milestone is on show, or the jar first gives it something to do.
  bool _toolWanted(JarTool tool) => toolWanted(
    tool,
    reached: _keepsMilestones ? _milestones.reached : null,
    toWater: game.anyToWater,
    sprouted: game.plants.where((p) => !p.isSeed).length,
    toRake: game.anyToRake,
    hatched: game.critterSprites.any((c) => c.egg == null),
    toMist: game.anyToMist,
    toTrim: game.anyToTrim,
    grown: game.plantSprites.any((p) => p.stage == p.type.stages.length - 1),
  );

  /// Brings up each tool that's come to have something to do, with a pop
  /// and a click, and saves them.
  void _revealTools() {
    if (!mounted || !game.isLoaded || _stress != null) return;
    final fresh = [
      for (final t in JarTool.values)
        if (!_shownTools.contains(t) && _toolWanted(t)) t,
    ];
    if (fresh.isEmpty) return;
    setState(() {
      _shownTools.addAll(fresh);
      _newTools.addAll(fresh);
    });
    ref.read(settingsProvider.notifier).showTools([
      for (final t in fresh) t.name,
    ]);
    HapticFeedback.selectionClick();
  }

  /// Whether this jar keeps milestones: the real jar, not a stress test's.
  bool get _keepsMilestones =>
      _stress == null && game.wallet != null && game.isLoaded;

  /// Crosses off [ms] (any already crossed off are skipped) and saves.
  void _did(Iterable<Milestone> ms) {
    if (!mounted || !_keepsMilestones) return;
    final next = _milestones.didAll(ms);
    if (next == _milestones) return;
    final wasReady = _milestones.ready;
    setState(() => _milestones = next);
    _saveMilestones();
    if (!wasReady && next.ready) HapticFeedback.lightImpact();
  }

  /// Crosses off whatever is already true in the jar
  /// ([Milestone.trueIn]): a save from before milestones, or one closed
  /// mid-way.
  void _didInJar() {
    if (!mounted || !_keepsMilestones) return;
    if (_milestones.done.contains(Milestone.rake)) game.mossTidied = true;
    _did(
      Milestone.trueIn(
        content: game.content,
        plants: game.plants,
        nursery: game.nursery,
        built: game.trampoline != null,
        upperPlots: {
          for (final p in game.map.plots)
            if (p.terrace > 0) p.id,
        },
        terrained: game.terrainLaid,
      ),
    );
  }

  /// The "tidy up" step's breeze (`docs/onboarding-plan.md`): while it's
  /// the milestone on show and not yet done, the moss bare, a breeze blows
  /// a few leaves in a moment later ([TerrariumGame.breezeSoon]), so
  /// there's something to rake just when the rake's introduced.
  void _breezeForTidying() {
    if (!_keepsMilestones) return;
    if (_milestones.current != Milestone.rake || _milestones.ready) return;
    game.breezeSoon();
  }

  /// Collects the milestone on show: its dewdrops fly from the pill
  /// ([from], where its dewdrop is) into the bank ([DewFlight]), which
  /// counts each in as it lands, its exp fills the level, and a level up
  /// says so. The dew is banked at once; only the count shown waits.
  void _collectMilestone(Rect? from) {
    final got = _milestones.collect();
    if (got == null) return;
    final level = _milestones.level;
    final levelled = got.milestones.level > level;
    setState(() => _milestones = got.milestones);
    _saveMilestones();
    // What shows next: the next in order, or another thing's quest.
    _checkLongWait();
    // The next milestone's tool comes up with it.
    _revealTools();
    final dew = got.milestone.dew;
    final exp = got.milestone.exp;
    // The level badge takes the exp as the drops land.
    setState(() => _expInFlight += exp);
    game.rewardMilestone(dew, Offset.zero);
    final to = _centerOf(_bankDewKey);
    final still =
        MediaQuery.reduceMotionOf(context) ||
        MediaQuery.disableAnimationsOf(context);
    if (still || from == null || to == null || dew <= 0) {
      if (dew > 0) setState(() => _gains[_gainKey++] = dew);
      _milestoneLanded(levelled, exp);
      return;
    }
    HapticFeedback.lightImpact();
    _flyDew(from.center, to, dew, () => _milestoneLanded(levelled, exp));
  }

  /// [dew] already banked flies from [from] into the bank at [to]
  /// ([DewFlight]), the bank counting each drop in as it lands and
  /// bumping, the "+3" floating up once the last is in, then [then].
  void _flyDew(Offset from, Offset to, int dew, [VoidCallback? then]) {
    final drops = DewFlight.dropsFor(dew);
    var left = dew;
    setState(() => _dewInFlight += dew);
    late final OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => DewFlight(
        from: from,
        to: to,
        drops: drops,
        onLand: (i) {
          final share = i == drops - 1 ? left : dew ~/ drops;
          left -= share;
          if (!mounted) return;
          HapticFeedback.selectionClick();
          setState(() {
            _dewInFlight -= share;
            _bankBumps++;
          });
        },
        onDone: () {
          entry.remove();
          _flights.remove(entry);
          if (!mounted) return;
          setState(() => _gains[_gainKey++] = dew);
          then?.call();
        },
      ),
    );
    _flights.add(entry);
    Overlay.of(context).insert(entry);
  }

  /// Plays the milestone on show's demo ([demoFor]) in its practice jar
  /// over this one, which holds still till it closes.
  Future<void> _showDemo() async {
    final demo = demoFor(_milestones.current);
    if (demo == null || !game.isLoaded) return;
    final jar = game;
    jar.onHold = true;
    await DemoScreen.show(
      context,
      demo: demo,
      content: jar.content,
      devSimulator: _devSimulator,
      note: (text) => _Note(text: text),
      toolBar: (lit, keyOf) => _ToolBar(
        lit: lit,
        shown: (t) => t == demo.tool || (_shownTools.contains(t) && !t.shelved),
        popping: (_) => false,
        nudge: null,
        ready: (t) => t == demo.tool,
        keyOf: keyOf,
        onTap: (_) {},
      ),
    );
    jar.onHold = false;
  }

  /// The jar's own area, to find where something in it is on the screen.
  final _jarKey = GlobalKey();

  /// Where [art] (art pixels) is on the screen, or null if it can't say.
  Offset? _screenOfArt(Offset art) {
    final fit = game.fit;
    final r = _jarKey.currentContext?.findRenderObject();
    if (fit == null || r is! RenderBox || !r.attached) return null;
    return r.localToGlobal(fit.toScreen(art));
  }

  /// A collected milestone's dew is all in the bank: its [exp] goes to
  /// the level badge, and a level up says so.
  void _milestoneLanded(bool levelled, int exp) {
    setState(() => _expInFlight -= exp);
    if (levelled) {
      HapticFeedback.heavyImpact();
      final level = _milestones.level;
      final was = game.openTerraces, open = Terraces.openAt(level);
      game.openTerraces = open;
      // A terrace opening shows where the new room is.
      for (var t = was; t < open; t++) {
        game.openTerrace(t);
      }
      _showNote(
        open > was
            ? '${levelNote(level)} ${Terraces.openedNote(open - 1)}'
            : levelNote(level),
        forHow: Duration(seconds: open > was ? 4 : 3),
      );
    } else {
      HapticFeedback.mediumImpact();
    }
  }

  /// The bank's dewdrop, for collected milestones' drops to fly to.
  final _bankDewKey = GlobalKey();

  /// Dew banked but still flying in, left off the bank's count till it
  /// lands.
  int _dewInFlight = 0;

  /// Exp collected but still flying in with its drops, left off the level
  /// badge till they land.
  int _expInFlight = 0;

  /// Drops landed in the bank, to bump it.
  int _bankBumps = 0;

  /// Milestones' drops still flying.
  final _flights = <OverlayEntry>[];

  /// Where [key]'s widget is on the screen, or null.
  static Offset? _centerOf(GlobalKey key) {
    final r = key.currentContext?.findRenderObject();
    if (r is! RenderBox || !r.attached || !r.hasSize) return null;
    return r.localToGlobal(r.size.center(Offset.zero));
  }

  /// How long after the ball's let go a tap is still the throw's.
  static const ballTapGrace = Duration(milliseconds: 400);

  /// What it says as the music's turned off.
  static const musicOffNote = 'Music off';

  /// What it says as the ball drops in.
  static const ballNote = 'A ball to play with! Hold it to power up';

  /// Buys the ball from the shop ([TerrariumGame.buyBall]): the shop
  /// closes and the jar shows where it can be dropped in, or the shop
  /// says why not.
  void _buyBall() {
    final why = game.buyBall();
    if (why != null) {
      _showNote(why);
      return;
    }
    _hintReset?.cancel();
    setState(() {
      _trayOpen = false;
      _hint = ballSpotHint;
    });
  }

  /// What it says while picking where to drop the ball, and once a spot
  /// is picked.
  static const ballSpotHint = 'Pick a spot to drop the ball';
  static const ballPickedHint = 'Tap again to let it go';

  /// Whether playing ball is the milestone on show and the jar has no
  /// ball yet: the shop opens on Items and tags it.
  bool get _wantsBall =>
      game.isLoaded &&
      game.ball == null &&
      _keepsMilestones &&
      _milestones.current == Milestone.play &&
      !_milestones.ready;

  /// What it says as the caretaker level goes up.
  static String levelNote(int level) => 'Caretaker level $level!';

  void _saveMilestones() => ref
      .read(saveStoreProvider)
      .write(Milestones.section, _milestones.toJson());

  /// The first bug's name, once it has one, for the milestones.
  String? get _firstBugName => game.nursery?.critters.firstOrNull?.name;

  /// The food the first bug's kind loves, as its letter names it.
  String get _firstFood {
    final kind = game.nursery?.critters.firstOrNull?.kind;
    final eats = kind == null ? null : game.content.critter(kind).eats;
    if (eats == null || eats.isEmpty) return 'food';
    return game.content.plant(eats.first).name;
  }

  /// The nursling [k] came with, if it's still in the jar.
  Nursling? _keepsakeBug(Keepsake k) => game.nursery?.critters
      .where((n) => n.arrivedAt != null && n.arrivedAt == k.egg)
      .firstOrNull;

  /// What the Keepsakes call [k]: its bug's letter once it's hatched and
  /// named ("Dotty's letter"), till then who it's from, so the egg's kind
  /// stays a surprise.
  String _keepsakeTitle(Keepsake k) {
    final n = _keepsakeBug(k);
    final named = n?.name;
    if (n == null || named == null) {
      return 'A letter from ${Letters.from(k.letter)}';
    }
    return "$named's letter";
  }

  /// Opens [k] again from the Keepsakes, with Get seeds for its bug's
  /// food.
  void _openKeepsake(Keepsake k) {
    final kind =
        _keepsakeBug(k)?.kind ?? game.nursery?.critters.firstOrNull?.kind;
    final eats = kind == null ? null : game.content.critter(kind).eats;
    final food = eats == null || eats.isEmpty
        ? null
        : game.content.plant(eats.first);
    LetterSheet.show(
      context,
      letter: k.letter,
      food: food?.name ?? 'leaves',
      onGetSeeds: food == null
          ? null
          : () {
              _closeBook();
              _openSeedsFor(food);
            },
    );
  }

  /// A tap on an egg's unread letter ([TerrariumGame.letterAt]): it
  /// unfolds ([LetterSheet]); closed, it's read ([TerrariumGame.readLetter])
  /// and the letter's milestone is done.
  Future<void> _openLetter(CritterSprite egg) async {
    final letter = game.letterOf(egg);
    if (letter == null) return;
    HapticFeedback.lightImpact();
    await LetterSheet.show(context, letter: letter, food: game.foodOf(egg));
    if (!mounted) return;
    game.readLetter(egg);
    _did(const [Milestone.letter]);
  }

  /// The book's button, where a crossed-off moment flies to.
  final _bookKey = GlobalKey();

  /// Pages just crossed off, waiting their turn for their moment
  /// ([CrossedOffMoment]), the one showing first.
  final _crossing = <BookPage>[];

  /// Pages just crossed off, by id: the book opens on them, marked new.
  final _fresh = <String>{};

  /// A page was crossed off for the first time (a plant grown all the way
  /// up, a bug hatched or grown up a stage): a happy tap and its moment,
  /// then the book opens on its entry; with Reduce Motion the book opens
  /// on it at once.
  void _crossedOff(BookPage page) {
    if (!mounted) return;
    HapticFeedback.mediumImpact();
    _fresh.add(page.id);
    if (game.reduceMotion) {
      _openBook();
      return;
    }
    setState(() => _crossing.add(page));
  }

  /// A crossed-off moment ended, in the book's button: the next one, or
  /// once they're all done, the book opens on them.
  void _crossingDone() {
    setState(() => _crossing.removeAt(0));
    if (_crossing.isEmpty) _openBook();
  }

  /// A plant was drawn growing all the way up: a heavy tap, and a note
  /// unless it's the first of its kind (the field book's moment follows).
  void _grownUp(String name, {required bool firstTime}) {
    if (!mounted) return;
    HapticFeedback.heavyImpact();
    if (!firstTime) _showNote(grownNote(name));
  }

  /// What the note says as a plant grows all the way up.
  static String grownNote(String name) => '$name is all grown!';

  void _openBook() {
    _closeCard();
    game.stopHideAndSeek();
    setState(() {
      _trayOpen = false;
      _bookOpen = true;
    });
  }

  void _closeBook() => setState(() {
    _bookOpen = false;
    _fresh.clear();
  });

  /// While planting, what the hint at the bottom says.
  String? _hint;
  Timer? _hintReset;

  bool get _planting =>
      game.planting != null || game.placing != null || game.droppingBall;

  /// Whether the jar is feeding: the bugs that can eat glow.
  bool get _feeding => game.feeding;

  /// What the feeding hint says, or null when it isn't showing.
  String? _feedHint;
  Timer? _feedHintReset;

  /// What the hint says while feeding.
  static const feedHint = 'Pick a bug to feed';

  /// What it says when nobody has room for nectar.
  static const allFullHint = "Everyone's full";

  /// What it says when the bug tapped is too full for more.
  static const fullHint = "That one's full";

  /// What it says when the bug tapped is in the air.
  static const airHint = 'Wait till it lands';

  /// What it says when the bug tapped is grown: only babies are fed.
  static const grownHint = 'Grown-ups find their own food';

  /// What it says when the jar has no nectar left.
  static const noNectarHint = 'Out of nectar';

  /// Starts feeding, or says why not: nobody's hungry, or there's no
  /// nectar.
  void _startFeeding() {
    if (!game.isLoaded) return;
    _feedHintReset?.cancel();
    if (game.startFeeding()) {
      setState(() => _feedHint = feedHint);
      return;
    }
    final why = game.anyoneHasRoom && !game.hasNectar
        ? noNectarHint
        : allFullHint;
    _flashFeedHint(why, thenClose: true);
  }

  void _cancelFeeding() {
    game.stopFeeding();
    _feedHintReset?.cancel();
    setState(() => _feedHint = null);
  }

  /// Shows [text] for a moment, then the steady hint (or nothing, if
  /// [thenClose] or feeding has ended).
  void _flashFeedHint(String text, {bool thenClose = false}) {
    _feedHintReset?.cancel();
    setState(() => _feedHint = text);
    _feedHintReset = Timer(const Duration(seconds: 2), () {
      if (!mounted) return;
      setState(() => _feedHint = !thenClose && _feeding ? feedHint : null);
    });
  }

  /// A tap on the jar while feeding.
  void _feedTap(Offset at) {
    switch (game.feedTap(at)) {
      case FeedTap.fed:
      case FeedTap.missed:
        break;
      case FeedTap.allFed:
        _feedHintReset?.cancel();
        setState(() => _feedHint = null);
      case FeedTap.full:
        _flashFeedHint(fullHint);
      case FeedTap.busy:
        _flashFeedHint(airHint);
      case FeedTap.grown:
        _flashFeedHint(grownHint);
      case FeedTap.lastDrop:
        _flashFeedHint(noNectarHint, thenClose: true);
    }
  }

  /// What the hint says while planting, before a spot is picked.
  static const plantHint = 'Pick a spot to plant';

  /// What it says once a spot is picked.
  static const pickedHint = 'Tap again to plant here';

  /// What the hint says when nothing's gone wrong.
  String get _steadyHint => game.droppingBall
      ? (game.plantingPick == null ? ballSpotHint : ballPickedHint)
      : game.plantingPick == null
      ? (game.placing != null ? _placeHint : plantHint)
      : (game.placing != null ? placedHint : pickedHint);

  /// What it says while placing: whose bed it is, for a bed.
  String get _placeHint => switch (game.placingFor) {
    final bug? => bedHint(game.nameOf(bug)),
    null => placeHint,
  };

  /// What it says while placing [name]'s bed.
  static String bedHint(String name) => "Pick a spot for $name's bed";

  /// What it says while placing a thing, and once a spot is picked.
  static const placeHint = 'Pick a spot for it';
  static const placedHint = 'Tap again to put it here';

  /// A moment's note over the jar's buttons, or null.
  String? _note;
  Timer? _noteReset;

  /// What the Water button says when every plant is wet or grown.
  static const nothingToWater = 'Nothing needs water right now';

  /// What the hint says while watering.
  static const waterHint = 'Tap a plant to water it';

  /// What the note says once, as the first session settles
  /// ([TerrariumGame.settledForAWhile]).
  static const awayHint = 'They\'ll keep growing while you\'re away';

  /// Shows [text] over the jar's buttons for a moment ([forHow] long).
  void _showNote(String text, {Duration forHow = const Duration(seconds: 3)}) {
    _noteReset?.cancel();
    setState(() => _note = text);
    _noteReset = Timer(forHow, () {
      if (mounted) setState(() => _note = null);
    });
  }

  /// Whether the paintbrush is out: each tap on a plant gives it its next
  /// color.
  bool _painting = false;

  /// While painting, the color name of the plant tapped last, shown at the
  /// top for a moment ([ColorToast]), or null before one is.
  String? _painted;

  /// How many colors have been shown, so each tap pops a fresh toast.
  int _paintedCount = 0;

  void _startPainting() => setState(() {
    _paintedOnce = true;
    _painting = true;
    _painted = null;
  });

  void _stopPainting() => setState(() {
    _painting = false;
    _painted = null;
  });

  /// Whether the Terrain tool is out: the terrain picked over the tool
  /// bar ([TerrainPicker]) is laid on each tile of ground tapped or
  /// swiped over (`TerrariumGame.terrainTap`, `terrainStart`).
  bool _terraining = false;

  /// Whether ground's been laid since the Terrain tool came out, so its
  /// hint goes.
  bool _terrainLaidNow = false;

  /// While the Terrain tool is out, why the last tap changed nothing, for
  /// a moment, or null.
  String? _terrainWhy;
  Timer? _terrainWhyReset;

  void _startTerrain() => setState(() {
    _terraining = true;
    _terrainLaidNow = false;
    _painted = null;
  });

  void _stopTerrain() => setState(() {
    game.terrainEnd();
    _terraining = false;
    _painted = null;
    _terrainWhy = null;
  });

  /// Picks the terrain the tool lays.
  void _pickTerrain(TerrainKind kind) => setState(() {
    game.terrainPick = kind;
    _terrainWhy = null;
  });

  void _terrainTap(Offset at) => _terrainLaid(game.terrainTap(at));

  /// A drag with the Terrain tool out lays one terrain along it.
  void _terrainStart(Offset at) => _terrainLaid(game.terrainStart(at));
  void _terrainMove(Offset at) => _terrainLaid(game.terrainMove(at));

  /// Says what a tap or a drag's step laid ([tap]), or why not.
  void _terrainLaid(TerrainTap? tap) {
    if (tap == null) return;
    if (tap.why case final why?) {
      if (why != _terrainWhy) HapticFeedback.selectionClick();
      _terrainWhyReset?.cancel();
      setState(() => _terrainWhy = why);
      _terrainWhyReset = Timer(const Duration(seconds: 2), () {
        if (mounted) setState(() => _terrainWhy = null);
      });
      return;
    }
    HapticFeedback.lightImpact();
    if (game.terrainLaid) _did(const [Milestone.terrain]);
    _terrainWhyReset?.cancel();
    setState(() {
      _terrainWhy = null;
      _terrainLaidNow = true;
    });
  }

  bool get _watering => game.watering;

  /// The plot of the plant whose card is open, or null.
  String? _cardPlot;
  Timer? _cardTick;

  /// Opens [plant]'s card, refreshed every second while it's open (its
  /// watering soaks in as you watch).
  void _openCard(PlantSprite plant) {
    _cardTick?.cancel();
    _cardTick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
    setState(() => _cardPlot = plant.plant.plot);
  }

  void _closeCard() {
    _cardTick?.cancel();
    _cardTick = null;
    setState(() {
      _cardPlot = null;
      _cardBug = null;
    });
  }

  /// The bug whose card is open, or null.
  CritterSprite? _cardBug;

  /// Bugs waiting to be named, the one being named first: each just
  /// hatched, or (`false`) asked to be renamed from its card.
  final _naming = <(CritterSprite, bool)>[];

  /// Whether the naming sheet is up (not while a crossed-off moment plays
  /// or the book is open on it).
  bool get _namingOpen =>
      _naming.isNotEmpty && _crossing.isEmpty && !_bookOpen && _growing == null;

  /// [bug] came out of its egg, named already: the sheet asks the player
  /// to keep its name or give their own.
  void _hatched(CritterSprite bug) {
    if (!mounted) return;
    _closeCard();
    setState(() {
      _trayOpen = false;
      _naming.add((bug, true));
    });
  }

  /// Renames [bug], from its card.
  void _renameFromCard(CritterSprite bug) {
    _closeCard();
    setState(() => _naming.add((bug, false)));
  }

  /// The sheet's done with the first bug waiting: named [name], or closed
  /// (null), keeping the name it had.
  void _named(String? name) {
    if (_naming.isEmpty) return;
    final (bug, hatched) = _naming.first;
    if (name != null && game.rename(bug, name)) {
      HapticFeedback.lightImpact();
      if (hatched) _showNote('Hello, ${game.nameOf(bug)}!');
    }
    setState(() => _naming.removeAt(0));
  }

  /// Whether a plant's or a bug's card is open.
  bool get _cardOpen => _cardPlot != null || _cardBug != null;

  /// Opens [bug]'s card, refreshed every second while it's open (its belly
  /// and growing as you watch).
  void _openBugCard(CritterSprite bug) {
    _cardTick?.cancel();
    _cardTick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
    setState(() {
      _cardPlot = null;
      _cardBug = bug;
      _bugCardSeen = true;
    });
  }

  /// A bug's stat went up a block: a moment's note, and a happy tap.
  /// The carpenter ants have finished building [kind].
  void _thingBuilt(ThingKind kind) {
    if (kind.bounces) _did(const [Milestone.trampoline]);
    HapticFeedback.mediumImpact();
    _showNote(kind.flows ? "${kind.name}'s flowing!" : "${kind.name}'s ready!");
  }

  /// What it says as a thing's placed and the carpenter ants come.
  static const builderHint = 'The carpenter ants are coming to build it';

  /// What it says as a light thing's placed and the ants bring it in.
  static const moverHint = 'Randy and Chip are bringing it over';

  /// A bug grew up a stage: its intro ([GrowUpIntro]), which has its own
  /// haptics; with Reduce Motion, a heavy tap and a note.
  void _grewUp(CritterSprite bug) {
    if (!mounted) return;
    final stages = bug.type.stages;
    final at = stages.indexOf(bug.stage);
    if (game.reduceMotion || at < 1) {
      HapticFeedback.heavyImpact();
      _showNote('${bug.type.name} grew up!');
      return;
    }
    setState(
      () => _growing = (
        name: game.nameOf(bug),
        type: bug.type,
        from: stages[at - 1],
        to: bug.stage,
      ),
    );
  }

  /// Whether a grow-up's screens are still up (its intro, a crossed-off
  /// moment, the book, the naming sheet): a bug's first flight waits till
  /// they're done, so it's seen back in the jar.
  bool _grewUpScreensUp() =>
      _growing != null || _crossing.isNotEmpty || _bookOpen || _namingOpen;

  /// A bug that just grew its wings is off on its first flight: a happy
  /// tap and a note.
  void _firstFlight(CritterSprite bug) {
    if (!mounted) return;
    HapticFeedback.mediumImpact();
    _showNote(firstFlightNote(game.nameOf(bug)));
  }

  /// Whether a hello waits: while the milestone's help, a card or sheet,
  /// the book or a grow-up's screens are over the jar.
  bool _greetingWaits() => _grewUpScreensUp() || _cardOpen || _trayOpen;

  /// The bugs are saying hello, the player back: a note for a big one.
  void _greeting(List<CritterSprite> bugs, GreetSize size) {
    if (!mounted || bugs.isEmpty) return;
    HapticFeedback.lightImpact();
    final note = Greeting.noteFor([for (final b in bugs) game.nameOf(b)], size);
    if (note != null) _showNote(note);
  }

  /// A hello's hops you can feel: a tick as it springs, a tap as it
  /// lands, the last one firmer.
  void _greetBeat(CritterSprite bug, GreetBeat beat) {
    switch (beat) {
      case GreetBeat.sprang:
        HapticFeedback.selectionClick();
      case GreetBeat.landed:
        HapticFeedback.lightImpact();
      case GreetBeat.landedLast:
        HapticFeedback.mediumImpact();
    }
  }

  /// What the note says as a bug takes its first flight.
  static String firstFlightNote(String name) => "$name's first flight!";

  /// The bug whose grow-up intro is playing ([GrowUpIntro]): its book
  /// moment and naming wait for it.
  ({String name, CritterType type, CritterStage from, CritterStage to})?
  _growing;

  /// The bug card's Get one: closes the card and opens the shop on its
  /// Items, which have what the bug wants.
  void _getThingFromCard() {
    final bug = _cardBug;
    _closeCard();
    _openShop(tab: ShopTab.items);
    _bedFor = bug;
  }

  /// The bug a bed bought now is for, if the shop was opened from its
  /// card; null otherwise.
  CritterSprite? _bedFor;

  /// The bed being bought while the shop asks whose it is ([_pick]), or
  /// null.
  ThingKind? _bedPick;

  /// Opens the seed tray, where [food] is tagged as a bug's food.
  void _openSeedsFor(PlantType food) {
    if (_activeTool != JarTool.shop) _toolTap(JarTool.shop);
  }

  /// Grows up the bug whose card is open, from its card's [_GrowUpCall].
  void _growFromCard(CritterSprite bug) {
    if (game.growUp(bug)) {
      _closeCard();
    } else {
      _showNote(airHint);
    }
  }

  /// Whether no tool that drags is out (the rake, the shears, Move, the
  /// Terrain tool), so a drag on the bed can pull its covers.
  bool get _noDragTool => !_raking && !_trimming && !_moving && !_terraining;

  /// How to tuck the sleepy bug in, for a moment over the buttons.
  void _tuckHint() {
    final bug = game.sleeper, tuck = game.tuckIn;
    if (bug == null || tuck == null) return;
    final name = game.nameOf(bug);
    switch (tuck.phase) {
      case TuckPhase.sleepy:
        _showNote('$name is sleepy · Swipe down on the bed');
      case TuckPhase.inBed:
        _showNote('Swipe up to tuck $name in');
      default:
        break;
    }
  }

  /// A nap goes on ([TuckEvent]): a haptic, and a note at its turns.
  void _tuck(CritterSprite bug, TuckEvent event) {
    final name = game.nameOf(bug);
    switch (event) {
      case TuckEvent.sleepy:
        _tuckHint();
      case TuckEvent.opened:
        HapticFeedback.lightImpact();
      case TuckEvent.inBed:
        HapticFeedback.selectionClick();
        _tuckHint();
      case TuckEvent.tucked:
        _pulseHaptics();
        _showNote('Sweet dreams, $name');
      case TuckEvent.asleep:
        _did(const [Milestone.nap]);
      case TuckEvent.dozed:
        _showNote('$name dozed off by the bed');
      case TuckEvent.woke:
        HapticFeedback.selectionClick();
    }
    if (_cardBug != null || _tuckGuide != null) setState(() {});
  }

  /// The bed's pulse, felt ([BedPulse.beats]): a tap on each beat, as
  /// strong as it, and a tick in its buzz.
  void _pulseHaptics() {
    for (final b in BedPulse.beats) {
      final at = (b.start * 1000).round();
      Future.delayed(Duration(milliseconds: at), switch (b.strength) {
        >= 0.9 => HapticFeedback.heavyImpact,
        >= 0.5 => HapticFeedback.mediumImpact,
        _ => HapticFeedback.lightImpact,
      });
      Future.delayed(
        Duration(milliseconds: at + (BedPulse.beatFor * 400).round()),
        HapticFeedback.selectionClick,
      );
    }
  }

  void _statFilled(CritterSprite bug, Stat stat) {
    HapticFeedback.mediumImpact();
    _showNote('${game.nameOf(bug)} is ${stat.more}!');
  }

  /// Feeds the bug whose card is open, from its card.
  void _feedFromCard(CritterSprite bug) {
    if (game.feed(bug)) HapticFeedback.lightImpact();
    setState(() {});
  }

  /// Waters the plant whose card is open, from its card.
  void _waterFromCard(PlantSprite plant) {
    final tap = game.water(plant);
    _haptic(tap.step);
    setState(() {});
  }

  static void _haptic(int step) {
    switch (WateringRun.tap(step)) {
      case 0:
        HapticFeedback.lightImpact();
      case 1:
        HapticFeedback.mediumImpact();
      default:
        HapticFeedback.heavyImpact();
    }
  }

  /// The Water button: picks up the watering can, if any plant wants water.
  void _water() {
    if (!game.anyToWater) return _showNote(nothingToWater);
    game.startWatering();
    _noteReset?.cancel();
    setState(() {
      _note = null;
      _hint = waterHint;
    });
  }

  void _stopWatering() {
    game.stopWatering();
    _hintReset?.cancel();
    setState(() => _hint = null);
  }

  /// A tap on the jar while watering: waters the plant there, or says why
  /// not, in the hint for a moment. Once nothing's left to water, the can
  /// is put away and the last note stays a moment over the buttons.
  void _waterTap(Offset at) {
    final tap = game.waterTap(at);
    if (tap.kind == WateringTapKind.watered) {
      _haptic(tap.step);
      if (!game.anyToWater) {
        _stopWatering();
        return _showNote(tap.note!);
      }
    }
    final note = tap.note;
    if (note == null) return;
    _hintReset?.cancel();
    setState(() => _hint = note);
    _hintReset = Timer(const Duration(seconds: 3), () {
      if (mounted && _watering) setState(() => _hint = waterHint);
    });
  }

  bool get _raking => game.raking;

  /// What the hint says while raking: first gathering, then once it's
  /// all in a glowing pile.
  static const rakeHint = 'Pull the leaves into a pile';
  static const sweepHint = 'All piled up! Fling it away';

  /// What the hint says when the pile's behind the shooting line.
  static const lineHint = 'Pull the pile past the line to aim';

  /// What the hint says once a pile has started.
  static const gatherHint = 'Bring the rest to the pile';

  /// What the Rake button says when the moss is bare.
  static const nothingToRake = 'Nothing to rake right now';

  /// What it says when the pile is swept off.
  static const allRaked = 'Swept away!';

  /// The Rake button: takes the rake out, if there's anything to rake.
  void _startRaking() {
    if (!game.startRaking()) return _showNote(nothingToRake);
    _noteReset?.cancel();
    setState(() {
      _note = null;
      _hint = game.litter.ready != null
          ? sweepHint
          : game.litter.pile != null
          ? lineHint
          : game.gathering.forming
          ? gatherHint
          : rakeHint;
    });
  }

  void _stopRaking() {
    game.stopRaking();
    _hintReset?.cancel();
    setState(() => _hint = null);
  }

  /// A pull of the rake: the finger feels it comb and catch.
  void _rakeStep(RakeStep step) {
    if (step.tick) HapticFeedback.selectionClick();
  }

  /// Pieces joined the forming pile, which holds [inPile] now: a tap,
  /// firmer as it grows, and the hint says to bring the rest.
  void _pileGrew(int inPile) {
    if (inPile <= 2) {
      HapticFeedback.lightImpact();
    } else {
      HapticFeedback.mediumImpact();
    }
    if (mounted && _raking && game.litter.pile == null) {
      setState(() => _hint = gatherHint);
    }
  }

  /// The litter's all in one pile, glowing gold: a heavy tap and a second
  /// just after it, plainly more than a piece joining, and the hint says
  /// to fling it off.
  void _piled() {
    HapticFeedback.heavyImpact();
    Future.delayed(
      const Duration(milliseconds: 140),
      HapticFeedback.mediumImpact,
    );
    if (mounted && _raking) setState(() => _hint = sweepHint);
  }

  /// The pile's together but behind the shooting line: a light tap, and
  /// the hint says to pull it past.
  void _pileBehindLine() {
    HapticFeedback.lightImpact();
    if (mounted && _raking) setState(() => _hint = lineHint);
  }

  /// The glowing pile was swept off: a heavy thump, and the rake is put
  /// away.
  void _pileSwept() {
    HapticFeedback.heavyImpact();
    if (!mounted) return;
    if (_raking) _stopRaking();
    // With Reduce Motion no basket comes, so a sweep is a bullseye.
    if (game.reduceMotion) _did(const [Milestone.bullseye]);
    _showNote(allRaked);
  }

  /// The flung pile dropped into the basket: a heavy thump
  /// rolling into a drumroll of lighter ones, its exp toward the level (a
  /// level up says so) and a cheer.
  void _basketHit() {
    HapticFeedback.heavyImpact();
    Future.delayed(
      const Duration(milliseconds: 140),
      HapticFeedback.mediumImpact,
    );
    Future.delayed(
      const Duration(milliseconds: 260),
      HapticFeedback.lightImpact,
    );
    if (!mounted) return;
    _showBullseye();
    _did(const [Milestone.bullseye]);
    if (!_keepsMilestones) return;
    final level = _milestones.level;
    final got = _milestones.gained(RopeBasket.exp);
    setState(() => _milestones = got);
    _saveMilestones();
    if (got.level > level) _milestoneLanded(true, 0);
  }

  /// "Bullseye!" bursts up over the window's sill with the bonus it pays
  /// and the leaf toss level it cleared
  /// ([BullseyeBanner]), or, if it can't say where, the note.
  void _showBullseye() {
    final o = RopeBasket.opening;
    final at = _screenOfArt(Offset(o.center.dx, o.bottom + 34));
    if (at == null) return _showNote(RopeBasket.hitNote);
    late final OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => BullseyeBanner(
        at: at,
        dew: Earning.basket.dew,
        level: game.basket.level,
        onDone: () {
          entry.remove();
          _flights.remove(entry);
        },
      ),
    );
    _flights.add(entry);
    Overlay.of(context).insert(entry);
  }

  /// The finger lifts off the rake.
  void _rakeLifted() => game.rakeEnd();

  bool get _misting => game.misting;

  /// What the hint says while the mister's out.
  static const mistHint = 'Mist a grown plant all over';

  /// What the Mist button says with nothing grown to mist.
  static const nothingToMist = 'Mist grown plants · None yet';

  /// What it says once every grown plant's misted.
  static String get allMisted => Shelf.nectar
      ? 'All misted! Fresh as dew'
      : "All misted! Nectar's on its way";

  /// How many plants the mister has misted since it came out, and how
  /// many of those weren't misted (so start making nectar now).
  int _mistedCount = 0;

  /// The Mist button: takes the mister out, if anything's grown to mist.
  void _startMisting() {
    if (!game.startMisting()) return _showNote(nothingToMist);
    _mistedCount = 0;
    Sounds.instance.load();
    _noteReset?.cancel();
    setState(() {
      _note = null;
      _hint = mistHint;
    });
  }

  void _stopMisting() {
    game.stopMisting();
    _mistPointer = null;
    _hintReset?.cancel();
    setState(() => _hint = null);
  }

  /// The finger spraying, while it's down.
  int? _mistPointer;

  /// A squeeze of the trigger: a soft "psst" and the lightest tap.
  void _mistPuff(int puff) {
    Sounds.instance.mist();
    HapticFeedback.selectionClick();
  }

  /// A plant misted: a sparkle, a light tap, and a note in the hint for a
  /// moment ("Fern · Misted", or with nectar "Fern · Misted · Nectar for
  /// 24h").
  void _misted(PlantSprite plant, {required bool refreshed, int link = 1}) {
    Sounds.instance.shimmer(volume: DewChain.volume(link));
    switch (DewChain.tap(link)) {
      case 0:
        HapticFeedback.lightImpact();
      case 1:
        HapticFeedback.mediumImpact();
      default:
        HapticFeedback.heavyImpact();
    }
    _mistedCount++;
    if (!mounted) return;
    _hintReset?.cancel();
    setState(
      () =>
          _hint = mistedNote(plant.type.name, refreshed: refreshed, link: link),
    );
    _hintReset = Timer(const Duration(milliseconds: 2400), () {
      if (mounted && _misting) setState(() => _hint = mistHint);
    });
  }

  /// A drop of a plant's mist zones filled: a plink a step higher each
  /// drop, a light tap, and "Fern · 2 of 3" in the hint for a moment.
  void _mistZone(PlantSprite plant, int filled, int count) {
    Sounds.instance.drop(filled - 1);
    if (filled < count) HapticFeedback.lightImpact();
    if (!mounted || filled >= count) return;
    _hintReset?.cancel();
    setState(() => _hint = zoneNote(plant.type.name, filled, count));
    _hintReset = Timer(const Duration(milliseconds: 1800), () {
      if (mounted && _misting) setState(() => _hint = mistHint);
    });
  }

  /// What the hint says as [filled] of a plant's [count] drops are full.
  static String zoneNote(String name, int filled, int count) =>
      '$name · $filled of $count';

  /// The mist passed over a plant still growing: the hint says so.
  void _mistGrowing(PlantSprite plant) {
    if (!mounted) return;
    _hintReset?.cancel();
    setState(() => _hint = growingNote(plant.type.name));
    _hintReset = Timer(const Duration(milliseconds: 1800), () {
      if (mounted && _misting) setState(() => _hint = mistHint);
    });
  }

  /// What the hint says as the mist passes over a plant still growing.
  static String growingNote(String name) => '$name · Still growing';

  /// What the hint says as [name] is misted.
  /// [link] is its link of a dew chain ([DewChain]), said from the second.
  static String mistedNote(
    String name, {
    required bool refreshed,
    int link = 1,
  }) {
    if (DewChain.noteOf(link) case final chain?) {
      return '$name · ${refreshed ? 'Freshly misted' : 'Misted'} · $chain';
    }
    return refreshed
        ? '$name · Freshly misted'
        : Shelf.nectar
        ? '$name · Misted'
        : '$name · Misted · Nectar for ${Plant.mistTime.inHours}h';
  }

  /// The finger lifts off the mister: once nothing grown is left
  /// unmisted and it misted something, the hint says so for a moment.
  /// The mister stays out till the player puts it away, so they can keep
  /// misting (dew chains, glows) as long as they like.
  void _mistLifted() {
    _mistPointer = null;
    game.mistEnd();
    if (!_misting || _mistedCount == 0 || game.anyWantsMisting) return;
    Timer(const Duration(milliseconds: 900), () {
      if (!mounted || !_misting || game.spraying) return;
      _hintReset?.cancel();
      setState(() => _hint = allMisted);
      _hintReset = Timer(const Duration(milliseconds: 2400), () {
        if (mounted && _misting) setState(() => _hint = mistHint);
      });
    });
  }

  bool get _trimming => game.trimming;

  /// What the hint says while the shears are out.
  static const trimHint = 'Saw across a dotted line';

  /// What the Shears button says with nothing overgrown.
  static const nothingToTrim = 'Nothing needs a trim right now';

  /// The Shears button: takes the shears out, if anything's overgrown.
  void _startTrimming() {
    if (!game.startTrimming()) return _showNote(nothingToTrim);
    _noteReset?.cancel();
    setState(() {
      _note = null;
      _hint = trimHint;
    });
  }

  void _stopTrimming() {
    game.stopTrimming();
    _hintReset?.cancel();
    setState(() => _hint = null);
  }

  /// What the move sawing this drag has done: strokes given and pieces cut.
  int _sawStrokes = 0, _sawCuts = 0;

  void _sawStart(Offset at) {
    _sawStrokes = _sawCuts = 0;
    game.sawStart(at);
  }

  /// A move of the shears: a click for each stroke across a line.
  void _sawStep(SawStep step) {
    _sawStrokes += step.strokes;
    if (step.strokes > 0) HapticFeedback.selectionClick();
  }

  /// The finger lifts off the shears: one pass across a line only starts
  /// the cut, so it says to keep going.
  void _sawLifted() {
    game.sawEnd();
    if (!_trimming || _sawCuts > 0 || _sawStrokes == 0) return;
    _flashHint('Keep sawing back and forth', trimHint);
  }

  /// A piece is sawn off [plant]: a firm tap, and a note: "Snip!", or
  /// once it's tidy, so; once nothing's left, the shears are put away.
  void _snipped(PlantSprite plant, {required bool tidy}) {
    HapticFeedback.mediumImpact();
    _sawCuts++;
    if (!mounted) return;
    final left = game.cutLines.length;
    if (left == 0) {
      _stopTrimming();
      return _showNote(
        game.anyToRake ? 'All trimmed! Rake up the clippings' : 'All trimmed!',
      );
    }
    _flashHint(
      tidy ? '${plant.type.name} · All tidy · $left to go' : 'Snip!',
      trimHint,
    );
  }

  /// Shows [note] in the hint for a moment, then [back] while the shears
  /// are still out.
  void _flashHint(String note, String back) {
    _hintReset?.cancel();
    setState(() => _hint = note);
    _hintReset = Timer(const Duration(seconds: 2), () {
      if (mounted && _trimming) setState(() => _hint = back);
    });
  }

  bool get _moving => game.moving;

  /// What the hint says while the Move tool is out: with a thing in the
  /// jar too, [moveAnyHint].
  static const moveHint = 'Drag a plant to a new spot';
  static const moveAnyHint = 'Drag a plant or item to a new spot';

  /// What it says while a plant is held over a spot it can go, and a
  /// thing ([dropThingHint]).
  static const dropHint = 'Let go to plant it here';
  static const dropThingHint = 'Let go to put it here';

  String get _moveHint => game.thingSprites.isEmpty ? moveHint : moveAnyHint;
  String get _dropHint => game.heldThing == null ? dropHint : dropThingHint;

  /// The Move button: takes the Move tool out, if there's a plant to move
  /// and somewhere to move it.
  void _startMoving() {
    if (!game.startMoving()) return _showNote(game.whyNotMoving!);
    _noteReset?.cancel();
    setState(() {
      _note = null;
      _hint = _moveHint;
    });
  }

  void _stopMoving() {
    game.stopMoving();
    _hintReset?.cancel();
    setState(() => _hint = null);
  }

  /// A finger down with the Move tool out: picks up the plant under it,
  /// or says why it can't be moved.
  void _liftPlant(Offset at) {
    final f = game.fit;
    if (f == null) return;
    if (game.moveStart(f.toArt(at)) case final why?) {
      return _flashMoveHint(why);
    }
    if (!game.holding) return;
    HapticFeedback.selectionClick();
    _hintReset?.cancel();
    setState(() => _hint = _dropHint);
  }

  /// The finger moves holding a plant: the hint says whether it can go on
  /// the spot under it, and why not; a click as it comes onto a new spot.
  void _carryPlant(Offset at) {
    final f = game.fit;
    if (f == null || !game.holding) return;
    final was = game.movePick;
    final why = game.moveOver(f.toArt(at));
    final now = game.movePick;
    if (now != null && now != was) HapticFeedback.selectionClick();
    final hint = why ?? (now == null ? _moveHint : _dropHint);
    if (hint != _hint) setState(() => _hint = hint);
  }

  /// The finger lifts holding a plant: it's planted on the spot under it,
  /// or goes back where it was.
  Future<void> _dropPlant() async {
    if (!game.holding) return;
    final moved = await game.moveEnd();
    if (!mounted) return;
    if (moved) HapticFeedback.mediumImpact();
    setState(() => _hint = _moveHint);
  }

  void _cancelCarry() {
    game.moveCancel();
    if (mounted && _moving) setState(() => _hint = _moveHint);
  }

  /// Shows [note] in the hint for a moment, then the Move tool's hint.
  void _flashMoveHint(String note) {
    _hintReset?.cancel();
    setState(() => _hint = note);
    _hintReset = Timer(const Duration(seconds: 2), () {
      if (mounted && _moving && !game.holding) {
        setState(() => _hint = _moveHint);
      }
    });
  }

  /// Opens the shop from the Shop button: on Items when a bug wants a
  /// thing or it's time for the ball ([_wantsBall]), else on Plants.
  void _openTray() => setState(() {
    _trayOpen = true;
    _bedPick = null;
    _bedFor = null;
    _shopTab = game.isLoaded && (game.wantsAThing || _wantsBall)
        ? ShopTab.items
        : ShopTab.plants;
  });
  void _closeTray() => setState(() {
    _trayOpen = false;
    _bedPick = null;
    _bedFor = null;
    _cdPick = false;
  });

  /// Opens the boombox's CD picker.
  void _openCdPicker() {
    _putAway();
    setState(() {
      _trayOpen = true;
      _cdPick = true;
      _bedPick = null;
    });
  }

  /// Plays [cd] in the boombox; the picker closes.
  void _playCd(CdKind cd) {
    _closeTray();
    if (game.playCd(cd)) HapticFeedback.mediumImpact();
  }

  /// Buys [cd] from the shop: once the boombox is built it plays at once;
  /// else the shop says why not.
  void _buyCd(CdKind cd) {
    final why = game.buyCd(cd);
    if (why != null) {
      _showNote(why);
      return;
    }
    _closeTray();
    if (game.playCd(cd)) {
      HapticFeedback.mediumImpact();
    } else {
      _showNote('${cd.name} is yours! It plays once the boombox is built');
    }
  }

  /// The music started ([cd]) or stopped (null).
  void _music(CdKind? cd) {
    if (!mounted) return;
    if (cd != null) {
      _showNote(musicNote(cd));
    } else {
      setState(() {});
    }
  }

  /// What it says as a CD starts.
  static String musicNote(CdKind cd) => 'Now playing ${cd.name} · Dance party!';

  /// Opens the shop (from the bank, or the bug card's Get one) on [tab].
  void _openShop({ShopTab tab = ShopTab.plants}) {
    if (!game.isLoaded) return;
    _putAway();
    game.stopHideAndSeek();
    setState(() {
      _trayOpen = true;
      _shopTab = tab;
    });
  }

  /// Puts away whatever tool is out, as tapping its button again would.
  void _putAway() {
    if (_activeTool case final tool?) _toolTap(tool);
  }

  /// Earnings still floating up out of the bank ([Bank.gains]), by key.
  final _gains = <int, int>{};
  int _gainKey = 0;

  /// Nectar picked, still floating up out of the bank ([Bank.nectarGains]),
  /// keyed as [_gains] is.
  final _nectarGains = <int, int>{};

  /// A drop of nectar was picked into the jar: a light tap, and "+1"
  /// floats up out of the bank.
  void _nectarPicked(Offset at) {
    if (!mounted) return;
    HapticFeedback.lightImpact();
    setState(() => _nectarGains[_gainKey++] = 1);
    _did(const [Milestone.nectar]);
  }

  /// Picks [plant]'s drop of nectar (from a tap or its card); a full jar
  /// says so.
  void _pickNectar(PlantSprite plant) {
    if (game.pickNectar(plant).note case final note?) _showNote(note);
    setState(() {});
  }

  /// Something paid ([Earning]): it floats up into the bank.
  void _earned(Earning earning, int dew, Offset at) {
    if (!mounted) return;
    // A milestone's shows as its drops land (_collectMilestone), and the
    // basket's bonus flies in from it.
    if (earning == Earning.basket) {
      final from = _screenOfArt(at), to = _centerOf(_bankDewKey);
      if (from != null && to != null) {
        // Off the bank's count now; it flies in once the basket's
        // burst of joy has had a moment.
        setState(() => _dewInFlight += dew);
        Future.delayed(RopeBasket.bonusAfter, () {
          if (!mounted) return;
          _dewInFlight -= dew;
          _flyDew(from, to, dew);
        });
        if (Milestone.forEarning(earning) case final m?) _did([m]);
        return;
      }
    }
    if (earning != Earning.milestone) setState(() => _gains[_gainKey++] = dew);
    if (Milestone.forEarning(earning) case final m?) _did([m]);
  }

  /// What an egg still incubating says, tapped or held: its home comes
  /// first (`docs/onboarding-plan.md`).
  static const incubatingNote = 'Snug in its shell · Get its home ready';

  /// What it says as an incubating egg stirs, its home ready.
  static const stirredNote = 'Your egg is stirring! Hold it to warm it';

  /// What a first jar says as it opens: the egg's here and wants warming
  /// (the first milestone).
  static const welcomeNote = 'An egg, and a letter from Scout!';

  /// What it says as a breeze blows the "tidy up" step's leaves in.
  static const breezeNote = 'A breeze blew some leaves in';

  /// An incubating egg stirs: its home is ready, so it wants warming.
  void _eggStirred(CritterSprite egg) {
    if (!mounted) return;
    HapticFeedback.lightImpact();
    _showNote(stirredNote, forHow: const Duration(seconds: 4));
  }

  /// A drift fell in: during the "tidy up" step, it says so.
  void _drifted(int pieces) {
    if (!mounted || _milestones.current != Milestone.rake) return;
    _showNote(breezeNote);
  }

  /// What a quick tap on an egg says.
  static const warmHint = 'Hold your finger on it to warm it';

  /// What it says as an egg is warmed all the way, [done] of [of] times.
  static String warmedNote(int done, int of) => 'Warm and cozy · $done of $of';

  /// What it says as an egg still toasty from its last warming is held,
  /// with how long until it wants another.
  static String toastyNote(Duration left) =>
      'Toasty and snug · Warm it again in ${WateringTap.waitLabel(left)}';

  /// The finger warming an egg ([TerrariumGame.warmStart]), or null.
  int? _warmPointer;

  /// The egg the last finger down warmed, if it did: one that hatched
  /// under it isn't tapped as the finger lifts (no card over its name).
  CritterSprite? _heldEgg;

  /// A finger down on the jar: with no tool out, on an egg, it warms it.
  void _pointerDown(PointerDownEvent e) {
    if (_misting) {
      if (_mistPointer != null) return;
      _mistPointer = e.pointer;
      game.mistStart(e.localPosition);
      return;
    }
    if (_warmPointer != null || _ballPointer != null) return;
    _heldEgg = null;
    if (_activeTool != null) return;
    // A bug on the trampoline: a tap counts as the finger comes down, so
    // its timing is the finger's, not its lifting's.
    if (game.hideAndSeek == null && !_planting) {
      if (game.bounceTap(e.localPosition) case final good?) {
        _bounceTappedAt = DateTime.now();
        if (!good) HapticFeedback.selectionClick();
        return;
      }
    }
    // On the ball, a finger held charges a throw; let go, it flies.
    if (game.ballHold(e.localPosition)) {
      _ballPointer = e.pointer;
      return;
    }
    if (!game.warmStart(e.localPosition)) return;
    _warmPointer = e.pointer;
    _heldEgg = game.warming;
    final egg = game.warming;
    if (egg != null && game.incubating(egg)) {
      _showNote(incubatingNote);
    } else if (egg != null && (egg.egg?.warmth.resting ?? false)) {
      _showNote(toastyNote(game.warmRestLeft(egg)));
    }
  }

  void _pointerMove(PointerMoveEvent e) {
    if (e.pointer == _mistPointer) game.mistMove(e.localPosition);
    if (e.pointer == _warmPointer) game.warmMove(e.localPosition);
  }

  /// When a finger last came down on a bouncing bug ([_pointerDown]), so
  /// the tap as it lifts doesn't land on whatever's under it.
  DateTime? _bounceTappedAt;
  static const bounceTapGrace = Duration(milliseconds: 600);

  /// A bouncing bug's combo moved on: each good tap bumps firmer, the
  /// flip's rolls heavy into lighter ones, as does landing it.
  void _bounceCombo(CritterSprite bug, BounceEvent e) {
    switch (e.kind) {
      case BounceEventKind.good when e.level >= Bounce.streakForFlip:
        _rollHaptics();
      case BounceEventKind.good:
        e.level >= 2
            ? HapticFeedback.heavyImpact()
            : HapticFeedback.mediumImpact();
      case BounceEventKind.lost:
        break;
      case BounceEventKind.landed:
        _rollHaptics();
    }
  }

  /// A heavy haptic rolling into a medium and a light one.
  void _rollHaptics() {
    HapticFeedback.heavyImpact();
    Future.delayed(const Duration(milliseconds: 120), () {
      if (mounted) HapticFeedback.mediumImpact();
    });
    Future.delayed(const Duration(milliseconds: 240), () {
      if (mounted) HapticFeedback.lightImpact();
    });
  }

  /// The finger charging the ball ([TerrariumGame.ballHold]), or null.
  int? _ballPointer;

  /// When the ball was last let go, so the tap that lifts the finger
  /// doesn't land on whatever's under it once the ball's flown.
  DateTime? _ballLetGo;

  void _pointerUp(PointerEvent e) {
    if (e.pointer == _mistPointer) return _mistLifted();
    if (e.pointer == _ballPointer) {
      _ballPointer = null;
      _ballLetGo = DateTime.now();
      game.ballRelease();
      return;
    }
    if (e.pointer != _warmPointer) return;
    _warmPointer = null;
    game.warmEnd();
  }

  /// A heartbeat under the finger, a lub-dub, firmer as the ring fills.
  void _eggBeat(double fill) {
    if (fill < 0.4) {
      HapticFeedback.mediumImpact();
    } else {
      HapticFeedback.heavyImpact();
    }
    Future.delayed(eggDub, () {
      if (!mounted) return;
      fill < 0.4 ? HapticFeedback.lightImpact() : HapticFeedback.mediumImpact();
    });
  }

  /// How long after a heartbeat's first tap its softer second one comes.
  static const eggDub = Duration(milliseconds: 140);

  /// An egg warmed all the way once; the last time it hatches, and the
  /// name sheet says the rest.
  void _eggWarmed(CritterSprite egg, int done) {
    HapticFeedback.heavyImpact();
    _did(const [Milestone.warm]);
    if (done < EggWarmth.warmingsToHatch) {
      _showNote(warmedNote(done, EggWarmth.warmingsToHatch));
    }
  }

  /// Picks a [kind] from the tray: the jar shows where it can go.
  ///
  /// A bed is one bug's: it's for the bug whose card opened the shop, or
  /// the only one without a bed, or the shop asks whose it is
  /// ([_bedPick], then [_pickBedFor]).
  void _pick(Placeable kind) {
    if (kind is ThingKind && kind.isBed) {
      final bugs = game.bugsWithoutABed;
      final owner = bugs.contains(_bedFor)
          ? _bedFor
          : bugs.length == 1
          ? bugs.single
          : null;
      if (owner == null) {
        setState(() => _bedPick = kind);
        return;
      }
      _pickBedFor(kind, owner);
      return;
    }
    game.startPlanting(kind.id);
    setState(() {
      _trayOpen = false;
      _bedPick = null;
      _hint = kind is ThingKind ? placeHint : plantHint;
    });
  }

  /// Buys [kind], a bed, for [owner]: the jar shows where it can go.
  void _pickBedFor(ThingKind kind, CritterSprite owner) {
    game.startPlanting(kind.id, owner: owner);
    setState(() {
      _trayOpen = false;
      _bedPick = null;
      _bedFor = null;
      _hint = _steadyHint;
    });
  }

  bool get _sowing => game.sowing != null;

  /// What the hint says while sowing, by the step it's on.
  static const digHint = 'Tap to dig a hole';
  static const sowHint = 'Tap to drop the seed in';
  static const patHint = 'Tucking it in…';

  /// What it says once the seed is patted down and the can comes out.
  static const wakeHint = 'Water it to wake the seed';

  /// The sowing hint for the step the seed being sown is on.
  String get _sowHint {
    final steps = game.sowing?.plant.sowing ?? 0;
    return switch (Sowing.phaseOf(steps)) {
      SowPhase.dig => digHint,
      SowPhase.sow => sowHint,
      SowPhase.pat || SowPhase.water => patHint,
    };
  }

  /// Starts (or picks up) sowing [seed], with its step's hint.
  void _startSowing(PlantSprite seed) {
    game.startSowing(seed);
    _hintReset?.cancel();
    _noteReset?.cancel();
    setState(() {
      _note = null;
      _hint = _sowHint;
    });
  }

  void _stopSowing() {
    game.stopSowing();
    _hintReset?.cancel();
    setState(() => _hint = null);
  }

  /// A tap on the jar while sowing: the trowel plays the next step; the
  /// finger feels it when it strikes ([_sowStruck]).
  void _sowTap(Offset at) => game.sowTap(at);

  /// The trowel struck a step: a firm thunk in the finger as each scoop
  /// bites in and each pat lands (firmer as the hole's dug and as it's
  /// patted down), a click as the seed drops in, and the next step's hint.
  void _sowStruck(SowTap tap) {
    if (!mounted) return;
    switch (tap) {
      case SowTap.missed:
        return;
      case SowTap.dug:
      case SowTap.patted:
        HapticFeedback.mediumImpact();
      case SowTap.holeDug:
      case SowTap.covered:
        HapticFeedback.heavyImpact();
      case SowTap.seeded:
        HapticFeedback.selectionClick();
    }
    _hintReset?.cancel();
    setState(() => _hint = tap == SowTap.covered ? coveredHint : _sowHint);
  }

  /// A scoop turned up a surprise (a worm, a pebble): a light tap in the
  /// finger.
  void _sowSurprised(SoilSurpriseKind kind) => HapticFeedback.lightImpact();

  /// What it says as the seed is patted down, while the trowel goes.
  static const coveredHint = 'All tucked in';

  /// Sowing's done and the trowel's gone: the can comes out to wake the
  /// seed.
  void _sowDone() {
    if (!mounted) return;
    _did(const [Milestone.sow]);
    _revealTools();
    game.startWatering();
    _hintReset?.cancel();
    setState(() => _hint = wakeHint);
  }

  void _cancelPlanting() {
    game.stopPlanting();
    _hintReset?.cancel();
    setState(() => _hint = null);
  }

  /// The tool that's out (its button lit), or null.
  JarTool? get _activeTool {
    if (_trayOpen || _planting || _sowing) return JarTool.shop;
    if (_watering) return JarTool.water;
    if (_misting) return JarTool.mist;
    if (_painting) return JarTool.paint;
    if (_terraining) return JarTool.terrain;
    if (_feeding) return JarTool.feed;
    if (_raking) return JarTool.rake;
    if (_trimming) return JarTool.shears;
    if (_moving) return JarTool.move;
    return null;
  }

  /// Whether [tool] has anything to do just now; one that hasn't is
  /// dimmed on the bar.
  bool _ready(JarTool tool) => switch (tool) {
    JarTool.shop || JarTool.paint => true,
    JarTool.terrain => game.hasTerrain,
    JarTool.water => game.isLoaded && game.anyToWater,
    JarTool.mist => game.anyToMist,
    JarTool.feed => game.isLoaded && game.anyoneHasRoom && game.hasNectar,
    JarTool.rake => game.anyToRake,
    JarTool.shears => game.anyToTrim,
    JarTool.move => game.whyNotMoving == null,
  };

  /// How many things [tool] has waiting, for its button's badge: the
  /// pieces to saw off, on the Shears.
  int _count(JarTool tool) => switch (tool) {
    JarTool.shears => game.piecesToTrim,
    _ => 0,
  };

  /// A tap on [tool]'s button: puts it away if it's out; otherwise puts
  /// away whatever is and takes [tool] out.
  void _toolTap(JarTool tool) {
    final was = _activeTool;
    if (_trayOpen) _closeTray();
    if (_planting) _cancelPlanting();
    if (_sowing) _stopSowing();
    if (_watering) _stopWatering();
    if (_misting) _stopMisting();
    if (_painting) _stopPainting();
    if (_terraining) _stopTerrain();
    if (_feeding) _cancelFeeding();
    if (_raking) _stopRaking();
    if (_trimming) _stopTrimming();
    if (_moving) _stopMoving();
    if (was == tool) return;
    switch (tool) {
      case JarTool.shop:
        _openTray();
      case JarTool.water:
        _water();
      case JarTool.mist:
        _startMisting();
      case JarTool.paint:
        _startPainting();
      case JarTool.terrain:
        _startTerrain();
      case JarTool.feed:
        _startFeeding();
      case JarTool.rake:
        _startRaking();
      case JarTool.shears:
        _startTrimming();
      case JarTool.move:
        _startMoving();
    }
  }

  /// What the hint over the tool bar says: what to do with the tool
  /// that's out (or why that won't do), else a moment's note, or null.
  String? get _toolHint {
    if (_planting) return _hint ?? plantHint;
    if (_sowing) return _hint ?? _sowHint;
    if (_watering) return _hint ?? waterHint;
    if (_misting) return _hint ?? mistHint;
    if (_painting) {
      return TerrariumScreen.paintingHint(painted: _painted != null);
    }
    if (_terraining) {
      return _terrainWhy ??
          (_terrainLaidNow ? null : TerrariumScreen.terrainHint);
    }
    if (_raking) return _hint ?? rakeHint;
    if (_trimming) return _hint ?? trimHint;
    if (_moving) return _hint ?? _moveHint;
    if (_tuckGuide case final text?) return text;
    if (_seekGuide case final text?) return text;
    return _feedHint ?? _note;
  }

  /// What to do with the covers while a bug waits for them, or null.
  String? get _tuckGuide {
    final bug = game.sleeper, tuck = game.tuckIn;
    if (bug == null || tuck == null) return null;
    return switch (tuck.phase) {
      TuckPhase.sleepy => tuckBackHint,
      TuckPhase.inBed => 'Swipe up to tuck ${game.nameOf(bug)} in',
      _ => null,
    };
  }

  /// What to do playing hide and seek, or null when there's no game.
  String? get _seekGuide {
    final g = game.hideAndSeek, bug = game.seeker;
    if (g == null || bug == null) return null;
    final name = game.nameOf(bug);
    return switch (g.phase) {
      SeekPhase.found => 'Found $name!',
      SeekPhase.seeking =>
        _seekWord ?? "Where's $name? · ${g.round + 1} of ${g.rounds}",
      _ => null,
    };
  }

  /// How near a miss was, said for a moment while seeking ([_seekTap]).
  String? _seekWord;
  Timer? _seekWordReset;

  /// Debug: starts a game of hide and seek with the first bug that can
  /// play, or says why not.
  Future<void> _startSeek([CritterSprite? bug]) async {
    _putAway();
    _closeCard();
    final why = await game.startHideAndSeek(bug);
    if (!mounted) return;
    if (why != null) {
      _showNote(why);
    } else {
      HapticFeedback.selectionClick();
      setState(() {});
    }
  }

  /// A bug asks to play hide and seek: a soft tap and a note.
  void _seekInvite(CritterSprite? bug) {
    if (!mounted) return;
    if (bug == null) return setState(() {});
    HapticFeedback.lightImpact();
    _showNote(
      '${game.nameOf(bug)} wants to play hide and seek! Tap to play',
      forHow: const Duration(seconds: 5),
    );
  }

  /// A tap while playing: found, it's a medium thump; a miss says how
  /// near it was, a firmer tap the nearer.
  void _seekTap(Offset at) {
    final result = game.seekTap(at);
    if (result == null) return;
    switch (result) {
      case SeekTap.found:
        HapticFeedback.heavyImpact();
      case SeekTap.warm:
        HapticFeedback.mediumImpact();
      case SeekTap.cool:
        HapticFeedback.lightImpact();
      case SeekTap.cold:
        HapticFeedback.selectionClick();
    }
    _seekWordReset?.cancel();
    setState(
      () => _seekWord = switch (result) {
        SeekTap.found => null,
        SeekTap.warm => 'So close!',
        SeekTap.cool => 'Warmer…',
        SeekTap.cold => 'Not there',
      },
    );
    if (result == SeekTap.found) return;
    _seekWordReset = Timer(const Duration(milliseconds: 1400), () {
      if (mounted) setState(() => _seekWord = null);
    });
  }

  /// A game's over: found every time, it says so (a block filled says
  /// so itself, [_statFilled]).
  void _seekEnded(
    CritterSprite bug, {
    required bool won,
    required bool filled,
  }) {
    _seekWordReset?.cancel();
    _seekWord = null;
    if (!mounted) return;
    if (won) _did(const [Milestone.seek]);
    if (won && !filled) {
      _showNote('You found ${game.nameOf(bug)} every time!');
    } else {
      setState(() {});
    }
  }

  /// The hint while a sleepy bug waits by its bed, its covers up.
  static const tuckBackHint = 'Swipe down to pull the covers back';

  /// Rebuilds now and then, so a tool dims or wakes as the jar changes (a
  /// plant gets thirsty, a bug gets peckish), and the idle nudge comes on.
  Timer? _readyTick;
  List<bool> _wasReady = const [];

  void _checkReady() {
    if (game.isLoaded) {
      game.invitesOpen =
          _stress == null && _activeTool == null && !_cardOpen && !_trayOpen;
    }
    _maybeHintAway();
    _didInJar();
    _checkLongWait();
    _breezeForTidying();
    _revealTools();
    final now = [for (final t in JarTool.values) _ready(t)];
    final (:spot, :tool) = _nudgeNow();
    game.tapHint = spot;
    if (!listEquals(now, _wasReady) || tool != _nudge || spot != _nudgeSpot) {
      setState(() {
        _wasReady = now;
        _nudge = tool;
        _nudgeSpot = spot;
      });
    }
  }

  /// How long the milestone on show waits on time, if it's a long wait
  /// ([LongWait.of]): its pill says the jar's caught up for now.
  Duration? _milestoneWait;

  /// Keeps the quest on show and [_milestoneWait] up to date: while the
  /// next in order waits on time, a quest of a thing the jar has shows in
  /// its place ([QuestQueue.aside]); with none to do, a long wait's pill.
  /// Rebuilds only when what the pill says changes (a quest steps in or
  /// out, a wait starts or ends, or turns from later today to tomorrow).
  void _checkLongWait() {
    Duration? wait;
    if (_keepsMilestones) {
      final waits = game.waits;
      final aside = QuestQueue.aside(_milestones, waits, game.itemQuests);
      if (aside != _milestones.aside) {
        setState(() => _milestones = _milestones.withAside(aside));
      }
      final m = _milestones.current;
      if (m != null && aside == null && !_milestones.ready) {
        wait = LongWait.of(m, waits);
      }
    }
    String? said(Duration? d) => d == null ? null : LongWait.later(d);
    if (said(wait) == said(_milestoneWait)) {
      _milestoneWait = wait;
      return;
    }
    setState(() => _milestoneWait = wait);
  }

  /// Once ever, after a visit's watering, when the jar settles: says the
  /// plants keep growing while the player's away.
  void _maybeHintAway() {
    if (_stress != null || !game.isLoaded || _activeTool != null) return;
    if (game.wateredThisVisit == 0 || _note != null) return;
    if (ref.read(settingsProvider).awayHinted) return;
    if (!game.settledForAWhile) return;
    ref.read(settingsProvider.notifier).awayHinted();
    _showNote(awayHint, forHow: const Duration(seconds: 6));
  }

  /// How long without a touch before the tool with work waiting pulses.
  static const nudgeAfter = Duration(seconds: 6);

  /// When the screen was last touched.
  DateTime _touchedAt = DateTime.now();

  /// The tool pulsing on the bar, or null ([toolToNudge]).
  JarTool? _nudge;

  /// Where the finger taps in the jar, or null ([spotToNudge]).
  JarSpot? _nudgeSpot;

  /// Whether a bug's card has been opened this visit, so the finger stops
  /// pointing at a bug to see what it wants.
  bool _bugCardSeen = false;

  /// Whether a color's been tried this visit, so Paint is nudged only once.
  bool _paintedOnce = false;

  void _touched() {
    _touchedAt = DateTime.now();
    if (game.isLoaded) game.tapHint = null;
    if (_nudge != null || _nudgeSpot != null) {
      setState(() {
        _nudge = null;
        _nudgeSpot = null;
      });
    }
  }

  /// What the idle nudge points at, one thing at a time: a spot in the
  /// jar to tap ([spotToNudge]), then a tool on the bar ([toolToNudge]).
  /// A milestone done waits on nothing: it collects itself
  /// ([MilestoneCard.collectAfter]).
  ({JarSpot? spot, JarTool? tool}) _nudgeNow() {
    const none = (spot: null, tool: null);
    if (!game.isLoaded || _stress != null) return none;
    if (_activeTool != null || _cardOpen || _trayOpen) return none;
    if (DateTime.now().difference(_touchedAt) < nudgeAfter) return none;
    if (_keepsMilestones && _milestones.ready) return none;
    final tool = toolToNudge(
      hungry: game.anyoneHungry && game.hasNectar,
      toWater: game.anyToWater,
      toMist: game.anyWantsMisting,
      toRake: game.anyToRake,
      toTrim: game.anyToTrim,
      plants: game.plants.length,
      painted: _paintedOnce,
      canBuy: game.content.plants.any(
        (p) =>
            p.price != null &&
            game.canAfford(p.price) &&
            game.whyNoMore(p) == null,
      ),
      wantsThing:
          game.wantsAThing ||
          // The trampoline's next.
          (_milestones.current == Milestone.trampoline &&
              game.content.things.any(
                (k) =>
                    k.bounces && !game.hasThing(k) && game.canAfford(k.price),
              )) ||
          // The ball's next.
          (_wantsBall && game.canAfford(Ball.price)),
    );
    final shown = tool != null && _shownTools.contains(tool) ? tool : null;
    final spot = spotToNudge(
      letter: game.eggLetters.any((l) => game.letterOf(l.critter) != null),
      ball: game.ball?.catchable ?? false,
      quest: _keepsMilestones ? _milestones.current : null,
      cardSeen: _bugCardSeen,
      wantsThing: game.wantsAThing,
      readyBug: game.anyReadyToGrow,
      nectar: game.nectarDrops().isNotEmpty && game.nectarRoom,
      toolNudged: shown != null,
    );
    return (spot: spot, tool: spot == null ? shown : null);
  }

  /// A tap on the jar: plants there while planting, paints the plant
  /// there while painting, feeds a bug there while feeding, otherwise a
  /// critter there cheers.
  Future<void> _tap(Offset at) async {
    if (game.hideAndSeek != null) return _seekTap(at);
    // The bug asking to play: a tap says yes.
    if (game.seekInviter case final bug?
        when _activeTool == null && identical(game.critterAtScreen(at), bug)) {
      return _startSeek(bug);
    }
    if (_raking || _misting) return;
    if (_moving) {
      // Plants and things are dragged; a tap on one says how.
      final f = game.fit;
      if (game.plantAtScreen(at) != null ||
          (f != null && game.thingAt(f.toArt(at)) != null)) {
        _flashMoveHint('Hold it and drag it to a new spot');
      }
      return;
    }
    if (_trimming) {
      // The shears saw back and forth; a tap on a line says how.
      if (game.nearCut(at)) {
        _flashHint('Saw back and forth across it', trimHint);
      }
      return;
    }
    if (_sowing) return _sowTap(at);
    if (_watering) return _waterTap(at);
    if (_feeding) {
      _feedTap(at);
      return;
    }
    if (_terraining) return _terrainTap(at);
    if (_painting) {
      final plant = game.paintTap(at);
      if (plant != null) {
        setState(() {
          _painted = plant.colorName;
          _paintedCount++;
        });
        _did(const [Milestone.paint]);
      }
      return;
    }
    if (!_planting) {
      // A tap on the bed, or on the bug waiting by it, while its covers
      // want pulling says how.
      if (game.bedAtScreen(at) ||
          (game.sleeper != null &&
              game.critterAtScreen(at) == game.sleeper &&
              (game.tuckIn?.grabbable ?? false))) {
        _tuckHint();
        return;
      }
      // A tap on a bug on the trampoline was counted as the finger came
      // down (`_pointerDown`).
      if (_bounceTappedAt case final t?
          when DateTime.now().difference(t) < bounceTapGrace) {
        _bounceTappedAt = null;
        return;
      }
      // The boombox: playing, it stops; else its CDs come up to pick from.
      if (game.boomboxAtScreen(at)) {
        if (game.party != null) {
          game.stopMusic();
          HapticFeedback.selectionClick();
          _showNote(musicOffNote);
        } else {
          HapticFeedback.selectionClick();
          _openCdPicker();
        }
        return;
      }
      // The ball's held and let go (`_pointerUp`).
      if (game.ballAtScreen(at)) return;
      if (_ballLetGo case final t?
          when DateTime.now().difference(t) < ballTapGrace) {
        return;
      }
      // An egg's letter, unread, unfolds.
      if (game.letterAtScreen(at) case final egg?) {
        _openLetter(egg);
        return;
      }
      // A bug cheers, and (once it's out of its egg) shows its card.
      final bug = game.critterAtScreen(at);
      if (bug != null) {
        // Just hatched under the finger warming it: its name sheet's up.
        if (identical(bug, _heldEgg) && bug.egg == null) return;
        game.tapAt(at);
        final egg = bug.egg;
        if (egg == null) {
          _openBugCard(bug);
        } else if (game.incubating(bug)) {
          // Not ready for warming yet: its home comes first.
          _showNote(incubatingNote);
        } else if (!egg.hatching &&
            !egg.warmth.resting &&
            egg.warmth.glow < 0.15) {
          // A quick tap: say how to warm it.
          _showNote(warmHint);
        }
        return;
      }
      // A drop of nectar ready over a plant is picked.
      if (game.nectarTap(at) case final pick?) {
        if (pick.note case final note?) _showNote(note);
        return;
      }
      final plant = game.plantAtScreen(at);
      if (plant == null) return;
      // A seed half sown picks up where it was; one patted down wants water.
      if (plant.plant.isSeed) {
        if (!plant.plant.sown) return _startSowing(plant);
        _water();
        if (_watering) setState(() => _hint = wakeHint);
        return;
      }
      _openCard(plant);
      return;
    }
    final ball = game.droppingBall;
    final tap = await game.plantTap(at);
    if (!mounted) return;
    _hintReset?.cancel();
    switch (tap.kind) {
      case PlantingTapKind.planted when ball:
        HapticFeedback.mediumImpact();
        setState(() => _hint = null);
        _showNote(ballNote, forHow: const Duration(seconds: 4));
      case PlantingTapKind.planted:
        setState(() => _hint = _sowing ? _sowHint : null);
        final built = _sowing ? null : game.beingBuilt;
        if (built != null) {
          if (built.kind.bounces) _did(const [Milestone.trampoline]);
          _showNote(builderHint);
        } else if (!_sowing && game.beingDelivered != null) {
          _showNote(moverHint);
        }
      case PlantingTapKind.picked:
      case PlantingTapKind.missed:
        setState(() => _hint = _steadyHint);
      case PlantingTapKind.refused:
        setState(() => _hint = tap.why);
        _hintReset = Timer(const Duration(seconds: 2), () {
          if (mounted && _planting) setState(() => _hint = _steadyHint);
        });
    }
  }

  /// Whether the app went into the background: back from it, the window
  /// shows a new day (`TerrariumGame.freshWindowDay`).
  bool _wasAway = false;

  /// When it went into the background, so the bugs' hello back from it
  /// is as big as the time away (`TerrariumGame.greetAfter`).
  DateTime? _awaySince;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      _wasAway = true;
      _awaySince ??= game.now();
    }
    if (state == AppLifecycleState.resumed && _wasAway) {
      _wasAway = false;
      game.freshWindowDay();
      if (_awaySince case final since?) {
        game.greetAfter(game.now().difference(since));
      }
      _awaySince = null;
    }
  }

  @override
  void dispose() {
    _terrainWhyReset?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _readyTick?.cancel();
    _hintReset?.cancel();
    _noteReset?.cancel();
    _feedHintReset?.cancel();
    _cardTick?.cancel();
    for (final f in _flights) {
      f.remove();
    }
    super.dispose();
  }

  /// Debug: which of [StressScene.levels] is showing, or null for the jar
  /// as it is, without frame stats.
  int? _stress;

  /// `--dart-define=STRESS=<bugs>` starts at that stress level (0 is the
  /// jar with frame stats), for benchmarking without tapping.
  static const _startStress = int.fromEnvironment('STRESS', defaultValue: -1);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _milestones = Milestones.fromJson(
      ref.read(saveStoreProvider).read(Milestones.section),
    );
    if (!kReleaseMode && _startStress >= 0) {
      _stress = _startStress;
      game = _stressGame(_startStress);
    } else {
      game = _jarGame();
      game.openTerraces = Terraces.openAt(_milestones.level);
      game.holdsWelcome = WelcomeBackCard.enabled;
    }
    _readTools();
    _logLoad();
    game.loaded.then((_) {
      _didInJar();
      if (mounted && _stress == null) {
        final settings = ref.read(settingsProvider.notifier);
        if (ref.read(settingsProvider).toolsShown == null) {
          settings.showTools([for (final t in _shownTools) t.name]);
        }
        _revealTools();
      }
      // A first jar: the egg's here, wanting warming.
      if (mounted && _firstJar && _stress == null) {
        _showNote(welcomeNote, forHow: const Duration(seconds: 5));
      }
      _welcomeBack();
    });
    _readyTick = Timer.periodic(
      const Duration(seconds: 1),
      (_) => _checkReady(),
    );
    isDebugInIosSimulator().then((on) {
      _devSimulator = on;
      if (mounted) game.devSimulator = on;
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _configure();
  }

  void _configure() {
    game
      ..onPileGrew = _pileGrew
      ..onPiled = _piled
      ..onPileSwept = _pileSwept
      ..onPileBehindLine = _pileBehindLine
      ..onBasketHit = _basketHit
      ..onBasketFirework = HapticFeedback.lightImpact
      ..onBasketPop = HapticFeedback.mediumImpact
      ..onSnipped = _snipped
      ..onMistPuff = _mistPuff
      ..onMisted = _misted
      ..onMistZone = _mistZone
      ..onMistGrowing = _mistGrowing
      ..onSowStrike = _sowStruck
      ..onSowDone = _sowDone
      ..onSprout = HapticFeedback.mediumImpact
      ..onSowSurprise = _sowSurprised
      ..onEarned = _earned
      ..onNectarPicked = _nectarPicked
      ..onStatFilled = _statFilled
      ..onSeekChanged = (() {
        if (mounted) setState(() {});
      })
      ..onSeekEnded = _seekEnded
      ..onMusic = _music
      ..onDanced = ((_) => _did(const [Milestone.dance]))
      ..onBallTouched = ((touch, _) {
        if (touch == BallTouch.header) _did(const [Milestone.header]);
      })
      // Tiny feet scurrying off to hide.
      ..onSeekScurry = HapticFeedback.selectionClick
      ..onSeekInvite = _seekInvite
      // A giggle you can feel; a peek, a tick.
      ..onSeekTell = ((tell) => switch (tell) {
        SeekTell.giggle => HapticFeedback.lightImpact(),
        SeekTell.peek => HapticFeedback.selectionClick(),
        _ => null,
      })
      ..onTuck = _tuck
      ..onGrewUp = _grewUp
      ..firstFlightWaits = _grewUpScreensUp
      ..greetingWaits = _greetingWaits
      ..onGreeting = _greeting
      ..onGreetBeat = _greetBeat
      ..onFirstFlight = _firstFlight
      ..onThingBuilt = _thingBuilt
      ..onCrossedOff = _crossedOff
      ..onHatched = _hatched
      ..onEggBeat = _eggBeat
      ..onEggWarmed = _eggWarmed
      ..onEggStirred = _eggStirred
      ..onBallThrown = ((power) {
        if (power >= 1) _did(const [Milestone.power]);
        power > 0.85
            ? HapticFeedback.heavyImpact()
            : power > 0.4
            ? HapticFeedback.mediumImpact()
            : HapticFeedback.lightImpact();
      })
      ..onBallCaught = (() => _did(const [Milestone.catchBall]))
      ..onFlip = ((_) => _did(const [Milestone.flip]))
      ..onBounceCombo = _bounceCombo
      ..onMoved = ((_) => _did(const [Milestone.move]))
      ..onThingMoved = ((_) => _did(const [Milestone.move]))
      ..onBallCharging = ((charge) => charge < 0.5
          ? HapticFeedback.selectionClick()
          : HapticFeedback.lightImpact())
      ..onBallCharged = HapticFeedback.mediumImpact
      ..onBallReturned = ((_) => HapticFeedback.lightImpact())
      ..onBallBounced = ((first) => first
          ? HapticFeedback.lightImpact()
          : HapticFeedback.selectionClick())
      ..onBallGame = ((_) => _did(const [Milestone.play]))
      ..onAte = ((_, _) => _did(const [Milestone.eat]))
      ..onNibbledWatered = ((_) => _did(const [Milestone.regrow]))
      ..onDrift = _drifted
      ..onGrownUp = _grownUp
      ..devSimulator = _devSimulator
      ..setDevicePixelRatio(MediaQuery.devicePixelRatioOf(context))
      // iOS's Reduce Motion is `reduceMotion`; Android's Remove animations
      // is `disableAnimations`. Either holds the scene still.
      ..reduceMotion =
          MediaQuery.reduceMotionOf(context) ||
          MediaQuery.disableAnimationsOf(context);
  }

  /// Debug: steps to the next stress level (none, then each of
  /// [StressScene.levels], then none again), with a new game for it.
  void _nextStress() {
    final levels = StressScene.levels;
    final i = _stress == null ? 0 : levels.indexOf(_stress!) + 1;
    final next = i < levels.length ? levels[i] : null;
    setState(() {
      _stress = next;
      game = _stressGame(next ?? 0);
      _configure();
      _logLoad();
    });
  }

  /// The jar, with its garden and nursery as saved (a first jar's
  /// otherwise), saving them as they change.
  TerrariumGame _jarGame() {
    final store = ref.read(saveStoreProvider);
    final garden = Garden.fromJson(store.read(Garden.section));
    _firstJar = garden == null;
    return TerrariumGame(
      plants: garden?.plants,
      things: garden?.things ?? const [],
      ball: garden?.ball,
      cds: garden?.cds ?? const [],
      cd: garden?.cd,
      terrain: garden?.terrain ?? const {},
      // A first jar's first drift waits for its "tidy up" step to call it
      // in (`_breezeForTidying`).
      litter:
          garden?.litter ??
          LitterState(next: DateTime.now().add(Litter.firstWait)),
      nursery:
          Nursery.fromJson(store.read(Nursery.section)) ??
          Nursery.starting(DateTime.now()),
      ahead: GardenClock.read(store.read(GardenClock.section)),
      lastOpen: GardenClock.lastOpen(store.read(GardenClock.section)),
      onOpen: (at) => store.write(
        GardenClock.section,
        GardenClock.withOpenAt(store.read(GardenClock.section), at),
      ),
      lastWindowDay: GardenClock.windowDay(store.read(GardenClock.section)),
      onWindowDay: (day) => store.write(
        GardenClock.section,
        GardenClock.withWindowDay(store.read(GardenClock.section), day),
      ),
      playRate: ref.read(settingsProvider).playRate,
      wallet: Wallet.fromJson(store.read(Wallet.section)) ?? Wallet.starting,
      onWalletChanged: (wallet) {
        store.write(Wallet.section, wallet.toJson());
        if (mounted) setState(() {});
      },
      onClockChanged: (ahead) => store.write(
        GardenClock.section,
        GardenClock.withAhead(store.read(GardenClock.section), ahead),
      ),
      onGardenChanged: (garden) => store.write(Garden.section, garden.toJson()),
      onNurseryChanged: (nursery) =>
          store.write(Nursery.section, nursery.toJson()),
      book: FieldBook.fromJson(store.read(FieldBook.section)),
      onBookChanged: (book) => store.write(FieldBook.section, book.toJson()),
    );
  }

  /// Back after a while: the summary of what happened while away
  /// ([TerrariumGame.welcomeBack]), and once it's closed what the plants
  /// grew plays ([TerrariumGame.endWelcomeBack]).
  Future<void> _welcomeBack() async {
    final report = game.welcomeBack;
    if (_welcomeOpen) return;
    if (!mounted || report == null || _stress != null) {
      game.endWelcomeBack();
      return;
    }
    _welcomeOpen = true;
    HapticFeedback.lightImpact();
    await WelcomeBackCard.show(context, report: report, content: game.content);
    _welcomeOpen = false;
    game.endWelcomeBack();
  }

  /// Whether the welcome-back summary is up, so it's never shown twice.
  bool _welcomeOpen = false;

  /// Debug: moves the jar's clock an hour on, so the plants grow.
  void _skipHour() {
    game.skipAhead(const Duration(hours: 1));
    setState(() {});
  }

  /// For tuning: plays the opening cinematic again, over the jar.
  void _replayIntro() => Navigator.of(context).push(
    PageRouteBuilder<void>(
      pageBuilder: (context, _, _) =>
          IntroScreen(onDone: () => Navigator.of(context).pop()),
      transitionsBuilder: (_, animation, _, child) =>
          FadeTransition(opacity: animation, child: child),
    ),
  );

  /// Debug: a bite out of a grown plant ([TerrariumGame.biteAny]), as a
  /// critter will take, or says there's none to take.
  void _biteOne() {
    if (!game.biteAny()) _showNote('Nothing grown to nibble');
  }

  TerrariumGame _stressGame(int bugs) {
    if (bugs == 0) return _jarGame();
    final scene = StressScene.of(bugs);
    return TerrariumGame(
      map: scene.map,
      plants: scene.plants,
      critters: scene.critters,
      withLitter: false,
    );
  }

  /// Debug: logs how long the jar took to load, with the stress test on.
  void _logLoad() {
    if (kReleaseMode || _stress == null) return;
    final level = _stress;
    final since = Stopwatch()..start();
    final before = Offscreen.count;
    game.loaded.then((_) {
      debugPrint(
        '[load] ${level == 0 ? 'jar' : '$level bugs'}: '
        '${since.elapsedMilliseconds} ms, '
        '${Offscreen.count - before} offscreen images',
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final showMap = ref.watch(settingsProvider.select((s) => s.showMap));
    final playRate = ref.watch(settingsProvider.select((s) => s.playRate));
    // Not the stress test's jars, which don't grow.
    if (_stress == null) game.playRate = playRate;
    // The top right: the field book in the corner, the rest of the row
    // (36 high) centered on it, to its left.
    final showsBook = _stress == null && game.book != null;
    final top = MediaQuery.paddingOf(context).top;
    final devTop = top + 6 + (showsBook ? (BookButton.size - 36) / 2 : 0);
    final devRight = 10.0 + (showsBook ? BookButton.size + 6 : 0);
    if (game.isLoaded) {
      game.showMap = showMap;
    } else {
      game.loaded.then(
        (_) => game.showMap = ref.read(settingsProvider).showMap,
      );
    }
    return Listener(
      onPointerDown: (_) => _touched(),
      child: Scaffold(
        body: Stack(
          fit: StackFit.expand,
          children: [
            // A finger held on an egg warms it (taps still go through).
            Listener(
              onPointerDown: _pointerDown,
              onPointerMove: _pointerMove,
              onPointerUp: _pointerUp,
              onPointerCancel: _pointerUp,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                // A drag starts where the finger touched, not a pan's slop
                // further on: the rake (or saw) lands under the finger, so a
                // leaf lying right at a wall's foot is still caught.
                dragStartBehavior: DragStartBehavior.down,
                onTapUp: (d) => _tap(d.localPosition),
                // While the rake is out, a drag pulls it; while the
                // shears are, a drag saws.
                onPanStart: _raking
                    ? (d) => game.rakeStart(d.localPosition)
                    : _trimming
                    ? (d) => _sawStart(d.localPosition)
                    : _moving
                    ? (d) => _liftPlant(d.localPosition)
                    : _terraining
                    ? (d) => _terrainStart(d.localPosition)
                    // With no tool out, a drag on the bed pulls its covers.
                    : _noDragTool
                    ? (d) => game.tuckStart(d.localPosition)
                    : null,
                onPanUpdate: _raking
                    ? (d) => _rakeStep(game.rakeMove(d.localPosition))
                    : _trimming
                    ? (d) => _sawStep(game.sawMove(d.localPosition))
                    : _moving
                    ? (d) => _carryPlant(d.localPosition)
                    : _terraining
                    ? (d) => _terrainMove(d.localPosition)
                    : _noDragTool
                    ? (d) => game.tuckMove(d.localPosition)
                    : null,
                onPanEnd: _raking
                    ? (_) => _rakeLifted()
                    : _trimming
                    ? (_) => _sawLifted()
                    : _moving
                    ? (_) => _dropPlant()
                    : _terraining
                    ? (_) => game.terrainEnd()
                    : _noDragTool
                    ? (_) => game.tuckEnd()
                    : null,
                onPanCancel: _raking
                    ? _rakeLifted
                    : _trimming
                    ? _sawLifted
                    : _moving
                    ? _cancelCarry
                    : _terraining
                    ? game.terrainEnd
                    : _noDragTool
                    ? game.tuckEnd
                    : null,
                child: KeyedSubtree(
                  key: _jarKey,
                  child: GameWidget(key: ObjectKey(game), game: game),
                ),
              ),
            ),
            // The field book sits in the top right corner, the debug
            // buttons and the play speed in a row to its left.
            if (showsBook)
              Positioned(
                top: MediaQuery.paddingOf(context).top + 6,
                right: 10,
                child: BookButton(key: _bookKey, onTap: _openBook),
              ),
            if (kDebugMode)
              Positioned(
                top: devTop,
                right: devRight,
                child: _MapToggle(on: showMap),
              ),
            // Not in release builds; in profile builds too, to measure.
            if (!kReleaseMode)
              Positioned(
                top: devTop,
                right: devRight + (kDebugMode ? 42 : 0),
                child: _StressToggle(level: _stress, onTap: _nextStress),
              ),
            if (!kReleaseMode)
              Positioned(
                top: devTop,
                right: devRight + (kDebugMode ? 84 : 42),
                child: _ClockSkip(
                  hours: game.skipped.inHours,
                  onTap: _skipHour,
                ),
              ),
            if (!kReleaseMode)
              Positioned(
                top: devTop,
                right: devRight + (kDebugMode ? 126 : 84),
                child: _BiteDebug(onTap: _biteOne),
              ),
            // In release builds too, while the opening is being tuned;
            // under the bank, clear of the full row and the milestone.
            Positioned(
              top: devTop + 46,
              left: 10,
              child: _ReplayIntro(onTap: _replayIntro),
            ),
            // In release builds too, while the days are being made: turns
            // the window to its next day.
            Positioned(
              top: devTop + 46,
              left: 52,
              child: _NextDay(onTap: game.nextWindowDay),
            ),
            if (!kReleaseMode)
              Positioned(
                top: devTop + 92,
                left: 10,
                child: _HurryCat(onTap: () => game.roomCat.hurry()),
              ),
            // In release builds too, while the rate is being tuned.
            Positioned(
              top: devTop,
              right: devRight + (kDebugMode ? 168 : (kReleaseMode ? 0 : 126)),
              child: _PlayRate(
                rate: playRate,
                onTap: () => ref.read(settingsProvider.notifier).nextPlayRate(),
              ),
            ),
            if (_stress == null && game.wallet != null)
              Positioned(
                top: MediaQuery.paddingOf(context).top + 6,
                left: 10,
                // The caretaker level in the corner, always on show, then
                // the bank.
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_keepsMilestones) ...[
                      LevelBadge(
                        exp: _milestones.exp - _expInFlight,
                        onTap: () =>
                            LevelCard.show(context, exp: _milestones.exp),
                      ),
                      const SizedBox(width: 8),
                    ],
                    Bank(
                      dew: game.wallet!.dew - _dewInFlight,
                      dewKey: _bankDewKey,
                      bumps: _bankBumps,
                      nectar: Shelf.nectar ? null : game.wallet!.nectar,
                      gains: Map.of(_gains),
                      nectarGains: Map.of(_nectarGains),
                      onTap: _openShop,
                      onGainShown: (key) => setState(() {
                        _gains.remove(key);
                        _nectarGains.remove(key);
                      }),
                    ),
                  ],
                ),
              ),
            if (_keepsMilestones &&
                game.hideAndSeek == null &&
                !_trayOpen &&
                !_cardOpen &&
                !_bookOpen &&
                !_namingOpen &&
                _crossing.isEmpty)
              // Centered on the screen under the top row, out of the jar.
              Positioned(
                top: MediaQuery.paddingOf(context).top + 54,
                left: 10,
                right: 10,
                child: Center(
                  child: MilestoneCard(
                    milestones: _milestones,
                    bug: _firstBugName,
                    food: _firstFood,
                    wait: _milestoneWait,
                    onCollect: _collectMilestone,
                    onDemo: demoFor(_milestones.current) == null
                        ? null
                        : _showDemo,
                  ),
                ),
              ),
            if (_painting)
              if (_painted case final text?)
                Positioned(
                  left: 16,
                  right: 16,
                  // Below the debug buttons and the play speed.
                  top: MediaQuery.paddingOf(context).top + 52,
                  child: Center(
                    child: ColorToast(key: ValueKey(_paintedCount), text: text),
                  ),
                ),
            if (_stress == null &&
                !_trayOpen &&
                !_cardOpen &&
                !_bookOpen &&
                !_namingOpen)
              Positioned(
                left: 16,
                right: 16,
                bottom: MediaQuery.paddingOf(context).bottom + 16,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_toolHint case final text?) ...[
                      _Note(key: const ValueKey('toolHint'), text: text),
                      const SizedBox(height: 10),
                    ],
                    if (_terraining && game.hideAndSeek == null) ...[
                      TerrainPicker(
                        kinds: game.content.terrains,
                        picked: game.terrainPick,
                        onPick: _pickTerrain,
                      ),
                      const SizedBox(height: 10),
                    ],
                    if (game.hideAndSeek == null)
                      _ToolBar(
                        lit: _activeTool,
                        shown: (t) => _shownTools.contains(t) && !t.shelved,
                        popping: _newTools.contains,
                        nudge: _nudge,
                        ready: _ready,
                        count: _count,
                        onTap: _toolTap,
                      ),
                  ],
                ),
              ),
            if (_trayOpen) ...[
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: _closeTray,
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: _Shop(
                  game: game,
                  tab: _shopTab,
                  onPick: _pick,
                  bedPick: _bedPick,
                  onBedFor: _pickBedFor,
                  onTab: (t) => setState(() {
                    _shopTab = t;
                    _bedPick = null;
                    _cdPick = false;
                  }),
                  onBuyBall: _buyBall,
                  cdPick: _cdPick,
                  onPlayCd: _playCd,
                  onBuyCd: _buyCd,
                  onMoreCds: () => setState(() {
                    _cdPick = false;
                    _shopTab = ShopTab.items;
                  }),
                  ballFor: _wantsBall ? (_firstBugName ?? 'Your bug') : null,
                  onClose: _closeTray,
                ),
              ),
            ],
            if (_cardPlot case final plot?)
              if (game.plantOnPlot(plot) case final plant?) ...[
                Positioned.fill(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: _closeCard,
                  ),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: _PlantCard(
                    plant: plant,
                    now: game.gardenTime,
                    onWater: () => _waterFromCard(plant),
                    onPick: () => _pickNectar(plant),
                    onClose: _closeCard,
                  ),
                ),
              ],
            if (_cardBug case final bug?) ...[
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: _closeCard,
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: _BugCard(
                  bug: bug,
                  name: game.nameOf(bug),
                  onRename: game.canName(bug)
                      ? () => _renameFromCard(bug)
                      : null,
                  nursling: game.nurslingOf(bug),
                  food: [
                    for (final id in bug.type.eats)
                      ?game.content.plants.where((p) => p.id == id).firstOrNull,
                  ],
                  now: game.gardenTime,
                  thing: game.trampoline?.kind,
                  // Only what bugs play on or in fills their stats (the
                  // waterfall not yet: `ThingKind.playable`).
                  things: game.content.things.where((k) => k.playable),
                  have: [
                    for (final t in game.thingSprites)
                      if (t.ready && !t.kind.isBed && t.kind.playable) t.kind,
                  ],
                  building: switch (game.beingBuilt) {
                    final t? when !t.kind.playable => null,
                    final t? when !t.kind.isBed => t.kind,
                    final t?
                        when t.thing.owner ==
                            game.critterSprites.indexOf(bug) =>
                      t.kind,
                    _ => null,
                  },
                  bed: game.bedOf(bug)?.kind,
                  napping: bug.wander.tuck?.phase,
                  canFeed: game.canEat(bug) && game.hasNectar,
                  canGrow: game.readyToGrow(bug),
                  onGrow: () => _growFromCard(bug),
                  foodReady: !game.nothingToEat(bug),
                  onFeed: () => _feedFromCard(bug),
                  onPlay: game.canSeek(bug) && game.hideAndSeek == null
                      ? () => _startSeek(bug)
                      : null,
                  onGetThing: game.wantsAThingNow(bug)
                      ? _getThingFromCard
                      : null,
                  onClose: _closeCard,
                ),
              ),
            ],
            if (_bookOpen)
              if (game.book case final book?) ...[
                Positioned.fill(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: _closeBook,
                  ),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: FieldBookSheet(
                    book: book,
                    pages: game.isLoaded
                        ? BookPage.all(
                            game.content.plants,
                            game.content.critters,
                          )
                        : const [],
                    fresh: Set.of(_fresh),
                    onClose: _closeBook,
                    letters: [
                      for (final k in book.keepsakes)
                        (title: _keepsakeTitle(k), readAt: k.readAt),
                    ],
                    onOpenLetter: (i) => _openKeepsake(book.keepsakes[i]),
                  ),
                ),
              ],
            if (_growing case final g?)
              Positioned.fill(
                child: GrowUpIntro(
                  key: ObjectKey(g),
                  name: g.name,
                  type: g.type,
                  from: g.from,
                  to: g.to,
                  onDone: () => setState(() => _growing = null),
                ),
              )
            else if (_crossing.isNotEmpty)
              Positioned.fill(
                child: CrossedOffMoment(
                  key: ValueKey(_crossing.first.id),
                  page: _crossing.first,
                  target: _bookKey,
                  onDone: _crossingDone,
                ),
              ),
            if (_namingOpen) ...[
              // Taps on the jar wait till it's named.
              const Positioned.fill(
                child: AbsorbPointer(child: SizedBox.expand()),
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: NameSheet(
                  key: ObjectKey(_naming.first),
                  kindName: _naming.first.$1.type.name,
                  initial: game.nameOf(_naming.first.$1),
                  hatched: _naming.first.$2,
                  another: (current) =>
                      game.suggestNameFor(_naming.first.$1, except: current),
                  onName: _named,
                  onClose: () => _named(null),
                ),
              ),
            ],
            if (_stress != null)
              Positioned(
                left: 0,
                right: 0,
                bottom: MediaQuery.paddingOf(context).bottom + 4,
                child: Center(
                  child: FrameStatsOverlay(
                    label: _stress == 0 ? 'jar' : '$_stress bugs',
                  ),
                ),
              ),
            // Playing hide and seek, the player's eyes are covered while
            // the bug counts and hides (a placeholder for the plan's
            // leaves).
            if (game.hideAndSeek case final g?)
              if (game.seeker case final bug?)
                Positioned.fill(
                  child: _EyesCovered(
                    covered: g.eyesCovered,
                    name: game.nameOf(bug),
                    count: g.counting,
                  ),
                ),
          ],
        ),
      ),
    );
  }
}

/// Covers the jar while a bug counts and hides ([HideAndSeek.eyesCovered]):
/// two big leaves close over it like hands ([LeafHands]), the count in a
/// bubble over them; taps on it do nothing.
class _EyesCovered extends StatelessWidget {
  const _EyesCovered({
    required this.covered,
    required this.name,
    required this.count,
  });

  final bool covered;
  final String name;
  final int count;

  @override
  Widget build(BuildContext context) {
    return LeafHands(
      covered: covered,
      child: Center(
        child: Container(
          padding: const EdgeInsets.fromLTRB(28, 14, 28, 16),
          decoration: BoxDecoration(
            color: _Cozy.panel,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: _Cozy.edge, width: 2),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '$count',
                style: const TextStyle(
                  color: _Cozy.text,
                  fontSize: 56,
                  height: 1.1,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                '$name is hiding…',
                style: const TextStyle(color: _Cozy.soft, fontSize: 17),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Debug: shows or hides the paths, planting spots and hill fronts.
class _MapToggle extends ConsumerWidget {
  const _MapToggle({required this.on});
  final bool on;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Semantics(
    button: true,
    label: on ? 'Hide map' : 'Show map',
    child: Material(
      color: Colors.black.withValues(alpha: on ? 0.55 : 0.3),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: () => ref.read(settingsProvider.notifier).toggleMap(),
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Icon(
            on ? Icons.layers : Icons.layers_outlined,
            size: 20,
            color: Colors.white.withValues(alpha: on ? 1 : 0.7),
          ),
        ),
      ),
    ),
  );
}

/// Debug: steps through the stress levels ([StressScene.levels]). Shows
/// the level's number of ladybugs, or a gauge when off.
class _StressToggle extends StatelessWidget {
  const _StressToggle({required this.level, required this.onTap});
  final int? level;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final on = level != null;
    return Semantics(
      button: true,
      label: on ? 'Stress test: ${level!} bugs' : 'Start stress test',
      child: Material(
        color: Colors.black.withValues(alpha: on ? 0.55 : 0.3),
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox.square(
            dimension: 36,
            child: Center(
              child: on && level! > 0
                  ? Text(
                      '$level',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    )
                  : Icon(
                      Icons.speed,
                      size: 20,
                      color: Colors.white.withValues(alpha: on ? 1 : 0.7),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Debug: moves the jar's clock an hour on each tap, so the plants'
/// stages can be checked without waiting. Shows the hours skipped.
class _ClockSkip extends StatelessWidget {
  const _ClockSkip({required this.hours, required this.onTap});
  final int hours;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final on = hours > 0;
    return Semantics(
      button: true,
      excludeSemantics: true,
      label: on ? 'Clock: ${hours}h ahead' : 'Move the clock an hour on',
      child: Material(
        color: Colors.black.withValues(alpha: on ? 0.55 : 0.3),
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox.square(
            dimension: 36,
            child: Center(
              child: on
                  ? Text(
                      '+${hours}h',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    )
                  : Icon(
                      Icons.schedule,
                      size: 20,
                      color: Colors.white.withValues(alpha: 0.7),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

/// For tuning (in every build for now): how fast the garden's clock runs
/// while the jar is open; each tap steps to the next of [Settings.playRates].
class _PlayRate extends StatelessWidget {
  const _PlayRate({required this.rate, required this.onTap});
  final double rate;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final label = '${rate.round()}×';
    return Semantics(
      button: true,
      excludeSemantics: true,
      label: 'Play speed $label',
      child: Material(
        color: Colors.black.withValues(alpha: rate > 1 ? 0.55 : 0.3),
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox.square(
            dimension: 36,
            child: Center(
              child: Text(
                label,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: rate > 1 ? 1 : 0.7),
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// For tuning: plays the opening cinematic again.
class _ReplayIntro extends StatelessWidget {
  const _ReplayIntro({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    excludeSemantics: true,
    label: 'Play the opening again',
    child: Material(
      color: Colors.black.withValues(alpha: 0.3),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox.square(
          dimension: 36,
          child: Icon(
            Icons.movie_outlined,
            size: 20,
            color: Colors.white.withValues(alpha: 0.7),
          ),
        ),
      ),
    ),
  );
}

/// For tuning (in every build for now): turns the window's view to its
/// next day (`TerrariumGame.nextWindowDay`), dissolving into it.
class _NextDay extends StatelessWidget {
  const _NextDay({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    excludeSemantics: true,
    label: 'Show the next day through the window',
    child: Material(
      color: Colors.black.withValues(alpha: 0.3),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox.square(
          dimension: 36,
          child: Icon(
            Icons.wb_sunny_outlined,
            size: 20,
            color: Colors.white.withValues(alpha: 0.7),
          ),
        ),
      ),
    ),
  );
}

/// Debug: has the room's cat get up and leave, or come if it's away
/// (`RoomCat.hurry`).
class _HurryCat extends StatelessWidget {
  const _HurryCat({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    excludeSemantics: true,
    label: 'Hurry the cat',
    child: Material(
      color: Colors.black.withValues(alpha: 0.3),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox.square(
          dimension: 36,
          child: Icon(
            Icons.pets,
            size: 20,
            color: Colors.white.withValues(alpha: 0.7),
          ),
        ),
      ),
    ),
  );
}

/// Debug: takes a bite out of a grown plant each tap, to check the
/// bitten looks and their growing back without a hungry bug.
class _BiteDebug extends StatelessWidget {
  const _BiteDebug({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    excludeSemantics: true,
    label: 'Take a bite out of a plant',
    child: Material(
      color: Colors.black.withValues(alpha: 0.3),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox.square(
          dimension: 36,
          child: Icon(
            Icons.cookie_outlined,
            size: 20,
            color: Colors.white.withValues(alpha: 0.7),
          ),
        ),
      ),
    ),
  );
}

/// Cozy colors for the jar's own buttons, from the palette.
abstract final class _Cozy {
  static const panel = Palette.wood2;
  static const edge = Palette.wood8;
  static const text = Palette.cream3;
  static const soft = Palette.cream1;
  static const litPanel = Palette.cream2;
  static const litEdge = Palette.glow3;
}

/// Picks up the watering can, to water the plants.
class _WaterButton extends StatelessWidget {
  const _WaterButton({
    required this.onTap,
    this.label = 'Water',
    this.icon = const PixelIcon(PixelIcon.wateringCan, height: 31),
  });
  final VoidCallback onTap;

  /// What it says and shows: the watering can's Water by default.
  final String label;
  final Widget icon;

  @override
  Widget build(BuildContext context) => Material(
    color: _Cozy.panel.withValues(alpha: 0.92),
    shape: const StadiumBorder(side: BorderSide(color: _Cozy.edge, width: 2)),
    child: InkWell(
      customBorder: const StadiumBorder(),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 18, 8),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            icon,
            const SizedBox(width: 8),
            Text(
              label,
              style: const TextStyle(
                color: _Cozy.text,
                fontSize: 15,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// A pixel icon's file and its size in art pixels.
typedef PixelIconArt = ({String asset, int width, int height});

/// A pixel-art icon from `assets/images/icons/` (`build_icons.py`), drawn
/// crisp: each art pixel a whole number of physical pixels, as many as fit
/// in about [height] logical pixels (at least one).
class PixelIcon extends StatelessWidget {
  const PixelIcon(this.icon, {super.key, required this.height});

  /// The watering can, 48 × 31 art pixels.
  static const wateringCan = (
    asset: 'assets/images/icons/watering_can.png',
    width: 48,
    height: 31,
  );

  /// The tool bar's icons ([JarTool]), drawn by `art/source/draw_icons.py`
  /// on one 20 × 20 canvas, so they scale alike and their pixels match.
  static const shopTool = (
    asset: 'assets/images/icons/tool_shop.png',
    width: 20,
    height: 20,
  );
  static const waterTool = (
    asset: 'assets/images/icons/tool_water.png',
    width: 20,
    height: 20,
  );
  static const mistTool = (
    asset: 'assets/images/icons/tool_mist.png',
    width: 20,
    height: 20,
  );
  static const paintTool = (
    asset: 'assets/images/icons/tool_paint.png',
    width: 20,
    height: 20,
  );
  static const terrainTool = (
    asset: 'assets/images/icons/tool_terrain.png',
    width: 20,
    height: 20,
  );
  static const feedTool = (
    asset: 'assets/images/icons/tool_feed.png',
    width: 20,
    height: 20,
  );
  static const rakeTool = (
    asset: 'assets/images/icons/tool_rake.png',
    width: 20,
    height: 20,
  );
  static const shearsTool = (
    asset: 'assets/images/icons/tool_shears.png',
    width: 20,
    height: 20,
  );
  static const moveTool = (
    asset: 'assets/images/icons/tool_move.png',
    width: 20,
    height: 20,
  );

  final PixelIconArt icon;
  final double height;

  /// Physical pixels per art pixel at [ratio] physical pixels per logical.
  int scaleAt(double ratio) =>
      (height * ratio / icon.height).floor().clamp(1, 1 << 20);

  @override
  Widget build(BuildContext context) {
    final ratio = MediaQuery.devicePixelRatioOf(context);
    final scale = scaleAt(ratio);
    return Image.asset(
      icon.asset,
      width: icon.width * scale / ratio,
      height: icon.height * scale / ratio,
      // Without a fit the image never scales up past one art pixel a
      // logical pixel.
      fit: BoxFit.fill,
      filterQuality: FilterQuality.none,
      excludeFromSemantics: true,
    );
  }
}

/// A plant's card, opened by tapping it: its name and stage, how its soil
/// is (wet and for how long, or wanting water), and one slot per watering
/// its stage takes to grow ([_WateringSlots]), with a Water button while
/// it wants water. After v1's growth card.
class _PlantCard extends StatelessWidget {
  const _PlantCard({
    required this.plant,
    required this.now,
    required this.onWater,
    required this.onPick,
    required this.onClose,
  });
  final PlantSprite plant;
  final DateTime now;
  final VoidCallback onWater;

  /// Picks its drop of nectar.
  final VoidCallback onPick;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final type = plant.type;
    final p = plant.plant;
    final stage = p.stageAt(type, now);
    final steps = p.wateringSteps(type, now);
    final last = type.stages.length;
    return Container(
      padding: EdgeInsets.fromLTRB(
        20,
        12,
        12,
        MediaQuery.paddingOf(context).bottom + 16,
      ),
      decoration: const BoxDecoration(
        color: _Cozy.panel,
        border: Border(top: BorderSide(color: _Cozy.edge, width: 2)),
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  type.name,
                  style: const TextStyle(
                    color: _Cozy.text,
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Close',
                onPressed: onClose,
                icon: const Icon(Icons.close, color: _Cozy.soft),
              ),
            ],
          ),
          Text(
            '${type.stageLabel(stage)} · Stage ${stage + 1} of $last',
            style: const TextStyle(color: _Cozy.soft, fontSize: 14),
          ),
          const SizedBox(height: 6),
          Text(
            soilNote(type, p, now),
            style: const TextStyle(color: _Cozy.text, fontSize: 15),
          ),
          // Grown: water it so its bites grow back or it makes nectar, or
          // pick the drop it made.
          if (steps == null && p.nectarReady(type, now))
            Align(
              alignment: Alignment.centerRight,
              child: Padding(
                padding: const EdgeInsets.only(right: 8),
                child: _WaterButton(
                  label: 'Pick',
                  icon: const NectarIcon(size: 24),
                  onTap: onPick,
                ),
              ),
            ),
          if (steps == null && p.canWater(type, now))
            Align(
              alignment: Alignment.centerRight,
              child: Padding(
                padding: const EdgeInsets.only(right: 8),
                child: _WaterButton(onTap: onWater),
              ),
            ),
          if (steps != null) ...[
            const SizedBox(height: 12),
            Text(
              steps.needed == 1 ? 'Watering to grow' : 'Waterings to grow',
              style: TextStyle(color: _Cozy.soft, fontSize: 13),
            ),
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: _WateringSlots(
                    done: steps.done,
                    needed: steps.needed,
                    current: steps.current,
                    sprite: 'assets/images/${type.stages.last.sprite}',
                    size: type.size,
                  ),
                ),
                if (p.canWater(type, now))
                  Padding(
                    padding: const EdgeInsets.only(left: 8, right: 8),
                    child: _WaterButton(onTap: onWater),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// A bug's card, opened by tapping it: its kind and stage, how it's doing
/// ([bugNote]: hungry, fed and growing, or grown), a Feed button while it
/// can eat, and what it likes to eat ([food], its kind's
/// `CritterType.eats`), each shown grown, so it's plain which plant to buy
/// for it.
class _BugCard extends StatelessWidget {
  const _BugCard({
    required this.bug,
    required this.name,
    this.onRename,
    required this.nursling,
    required this.food,
    required this.now,
    this.thing,
    this.things = const [],
    this.have = const [],
    this.building,
    this.bed,
    this.napping,
    required this.canFeed,
    this.canGrow = false,
    this.onGrow,
    this.foodReady = true,
    required this.onFeed,
    this.onPlay,
    this.onGetThing,
    required this.onClose,
  });
  final CritterSprite bug;

  /// Opens the shop for a thing it wants (a stat a thing fills, with none
  /// in the jar), from a Get one button beside that stat; null if it
  /// wants none it can have now (`TerrariumGame.bugWantingAThing`).
  final VoidCallback? onGetThing;

  /// What it's called (`TerrariumGame.nameOf`): its name, or its kind's.
  final String name;

  /// Renames it; null if it can't be named (an egg, a bug not raised).
  final VoidCallback? onRename;

  /// Whether a plant it eats has a bite to give (`TerrariumGame.
  /// nothingToEat`), for its note.
  final bool foodReady;
  final Nursling? nursling;
  final List<PlantType> food;
  final DateTime now;

  /// The thing in the jar that fills a stat (the trampoline), if any, and
  /// every kind there is, for its stats' notes ([statNote]).
  final ThingKind? thing;
  final Iterable<ThingKind> things;

  /// The kinds of thing built in the jar.
  final Iterable<ThingKind> have;

  /// The thing the carpenter ants are building, if any.
  final ThingKind? building;

  /// The bed built in the jar, if any, and where this bug's nap in it is
  /// ([TuckIn.phase]; null if it isn't napping).
  final ThingKind? bed;
  final TuckPhase? napping;
  final bool canFeed;

  /// Starts a game of hide and seek with it, or null if it can't play now.
  final VoidCallback? onPlay;
  final VoidCallback onFeed;

  /// Whether it's ready to grow up, glowing: a [_GrowUpCall] in place of
  /// its note.
  final bool canGrow;
  final VoidCallback? onGrow;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final type = bug.type;
    final (at, of) = stageCount(type, bug.stage);
    return Container(
      padding: EdgeInsets.fromLTRB(
        20,
        12,
        12,
        MediaQuery.paddingOf(context).bottom + 16,
      ),
      decoration: const BoxDecoration(
        color: _Cozy.panel,
        border: Border(top: BorderSide(color: _Cozy.edge, width: 2)),
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Flexible(
                child: Text(
                  name,
                  style: const TextStyle(
                    color: _Cozy.text,
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (onRename case final rename?)
                IconButton(
                  tooltip: 'Rename',
                  visualDensity: VisualDensity.compact,
                  onPressed: rename,
                  icon: const Icon(
                    Icons.edit_outlined,
                    color: _Cozy.soft,
                    size: 18,
                  ),
                ),
              const Spacer(),
              IconButton(
                tooltip: 'Close',
                onPressed: onClose,
                icon: const Icon(Icons.close, color: _Cozy.soft),
              ),
            ],
          ),
          Text(
            [
              if (name != type.name) type.name,
              '${stageLabel(bug.stage)} · Stage $at of $of',
            ].join(' · '),
            style: const TextStyle(color: _Cozy.soft, fontSize: 14),
          ),
          const SizedBox(height: 6),
          if (canGrow && onGrow != null)
            _GrowUpCall(
              name: name,
              from: stageLabel(bug.stage),
              to: switch (type.stages.indexOf(bug.stage) + 1) {
                final i when i < type.stages.length => stageLabel(
                  type.stages[i],
                ),
                _ => null,
              },
              onTap: onGrow!,
            )
          else
            Row(
              children: [
                Expanded(
                  child: Text(
                    bugNote(
                      type,
                      nursling,
                      now,
                      food: food.firstOrNull?.name,
                      foodReady: foodReady,
                    ),
                    style: const TextStyle(color: _Cozy.text, fontSize: 15),
                  ),
                ),
                if (canFeed)
                  Padding(
                    padding: const EdgeInsets.only(left: 8, right: 8),
                    child: _FeedButton(onTap: onFeed),
                  ),
                if (onPlay case final play?)
                  Padding(
                    padding: const EdgeInsets.only(left: 8, right: 8),
                    child: Semantics(
                      label: 'Play hide and seek',
                      child: _FeedButton(onTap: play, label: 'Play'),
                    ),
                  ),
              ],
            ),
          if (nursling?.sipsIn(type, now) case (final done, final current)?)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: _SipSlots(
                done: done,
                needed: type.stages[nursling!.stageIn(type)].sips,
                current: current,
              ),
            ),
          if (nursling case final n?) ...[
            const SizedBox(height: 10),
            for (final stat in Stat.values)
              _StatRow(
                stat: stat,
                blocks: n.stats.blocks(stat),
                need: bug.stage.needs[stat],
                note: statNote(
                  stat,
                  n,
                  thing,
                  things,
                  now,
                  building: building,
                  have: have,
                  bed: bed,
                  napping: napping,
                ),
                onGet:
                    !have.any((k) => k.fills == stat) &&
                        building?.fills != stat &&
                        !n.stats.full(stat) &&
                        (bug.stage.needs[stat] ?? 0) > n.stats.blocks(stat) &&
                        things.any((k) => k.fills == stat)
                    ? onGetThing
                    : null,
              ),
          ],
          if (food.isNotEmpty) ...[
            const SizedBox(height: 12),
            const Text(
              'Likes to eat',
              style: TextStyle(color: _Cozy.soft, fontSize: 13),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [for (final kind in food) _FoodTile(kind: kind)],
            ),
          ],
        ],
      ),
    );
  }
}

/// One of a bug's stats on its card: its name, a row of [Stats.most]
/// blocks with [blocks] filled, a notch after the [need] blocks its stage
/// needs to grow up (if any), and a few words ([note]).
class _StatRow extends StatelessWidget {
  const _StatRow({
    required this.stat,
    required this.blocks,
    required this.need,
    required this.note,
    this.onGet,
  });
  final Stat stat;
  final int blocks;
  final int? need;
  final String note;

  /// Opens the shop for the thing its [note] says it wants: a Get one
  /// button after it.
  final VoidCallback? onGet;

  static const _filled = Palette.cream3, _empty = Palette.wood0;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(
      children: [
        Expanded(
          child: Semantics(
            label:
                '${stat.label}: $blocks of ${Stats.most}'
                '${need != null && need! > blocks ? ', needs $need to grow' : ''}'
                '${note.isEmpty ? '' : ', $note'}',
            excludeSemantics: true,
            child: Row(
              children: [
                SizedBox(
                  width: 64,
                  child: Text(
                    stat.label,
                    style: const TextStyle(color: _Cozy.text, fontSize: 14),
                  ),
                ),
                for (var i = 0; i < Stats.most; i++)
                  Container(
                    width: 14,
                    height: 14,
                    margin: EdgeInsets.only(right: i + 1 == need ? 8 : 3),
                    decoration: BoxDecoration(
                      color: i < blocks ? _filled : _empty,
                      border: Border.all(
                        color: i < (need ?? 0) ? Palette.rose6 : _Cozy.edge,
                        width: 2,
                      ),
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    note,
                    style: const TextStyle(color: _Cozy.soft, fontSize: 13),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
        ),
        if (onGet case final get?) _FeedButton(onTap: get, label: getOneLabel),
      ],
    ),
  );

  /// The button for a thing a bug wants.
  static const getOneLabel = 'Get one';
}

/// One slot per meal a growing stage takes, like the plant card's
/// [_WateringSlots]: a leaf a bite (a nectar drop a sip, with nectar not
/// shelved, [Shelf.nectar]); those done are whole, the one it's on fills
/// from the bottom as it grows on it ([current]), and the rest are faint.
class _SipSlots extends StatelessWidget {
  const _SipSlots({
    required this.done,
    required this.needed,
    required this.current,
  });
  final int done, needed;
  final double current;

  /// About how tall a drop is, in logical pixels.
  static const height = 26.0;

  static Widget _icon({bool faded = false}) => Shelf.nectar
      ? LeafIcon(size: height, faded: faded)
      : NectarIcon(size: height, faded: faded);

  @override
  Widget build(BuildContext context) => Semantics(
    label:
        '${Shelf.nectar ? 'Meal' : 'Sip'} ${math.min(done + 1, needed)} of $needed',
    child: Wrap(
      spacing: 10,
      children: [
        for (var i = 0; i < needed; i++)
          KeyedSubtree(
            key: ValueKey('sip-slot-$i'),
            child: i < done
                ? _icon()
                : Stack(
                    alignment: Alignment.bottomCenter,
                    children: [
                      _icon(faded: true),
                      if (i == done && current > 0)
                        ClipRect(
                          child: Align(
                            alignment: Alignment.bottomCenter,
                            heightFactor: current,
                            child: _icon(),
                          ),
                        ),
                    ],
                  ),
          ),
      ],
    ),
  );
}

/// A bug's card, once it glows ready to grow up: a lit gold panel saying
/// so ("Dotty is ready to grow!", "Baby → Adolescent") over a big
/// breathing gold button, "Grow Dotty" (still with Reduce Motion).
class _GrowUpCall extends StatefulWidget {
  const _GrowUpCall({
    required this.name,
    required this.from,
    required this.to,
    required this.onTap,
  });

  /// What it's called, and the stage it's in and the one it grows into.
  final String name;
  final String from;
  final String? to;
  final VoidCallback onTap;

  /// How long the button takes to breathe in and out.
  static const breath = Duration(milliseconds: 1400);

  @override
  State<_GrowUpCall> createState() => _GrowUpCallState();
}

class _GrowUpCallState extends State<_GrowUpCall>
    with SingleTickerProviderStateMixin {
  late final _breath = AnimationController(
    vsync: this,
    duration: _GrowUpCall.breath,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final still =
        MediaQuery.maybeReduceMotionOf(context) == true ||
        MediaQuery.maybeDisableAnimationsOf(context) == true;
    if (still) {
      _breath.value = 0.5;
    } else if (!_breath.isAnimating) {
      _breath.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _breath.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    margin: const EdgeInsets.only(right: 8, top: 2),
    padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
    decoration: BoxDecoration(
      color: Palette.wood0.withValues(alpha: 0.55),
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: _Cozy.litEdge, width: 2),
    ),
    child: Column(
      children: [
        Text(
          '${widget.name} is ready to grow!',
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: _Cozy.text,
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
        ),
        if (widget.to case final to?)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              '${widget.from} → $to',
              style: const TextStyle(color: _Cozy.soft, fontSize: 13),
            ),
          ),
        const SizedBox(height: 10),
        AnimatedBuilder(
          animation: _breath,
          builder: (context, child) {
            final t = Curves.easeInOut.transform(_breath.value);
            return Transform.scale(
              scale: 1 + 0.04 * t,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(30),
                  boxShadow: [
                    BoxShadow(
                      color: _Cozy.litEdge.withValues(alpha: 0.25 + 0.35 * t),
                      blurRadius: 8 + 10 * t,
                      spreadRadius: 1 + 2 * t,
                    ),
                  ],
                ),
                child: child,
              ),
            );
          },
          child: Material(
            color: _Cozy.litEdge,
            shape: const StadiumBorder(
              side: BorderSide(color: Palette.glow0, width: 2),
            ),
            child: InkWell(
              customBorder: const StadiumBorder(),
              onTap: widget.onTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 22,
                  vertical: 11,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.auto_awesome,
                      size: 18,
                      color: Palette.wood2,
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        'Grow ${widget.name}',
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Palette.wood2,
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

/// Feeds a bug nectar from its card, like the plant card's [_WaterButton].
class _FeedButton extends StatelessWidget {
  const _FeedButton({required this.onTap, this.label});
  final VoidCallback onTap;

  /// Its words in place of "Feed", with no icon.
  final String? label;

  @override
  Widget build(BuildContext context) => Material(
    color: _Cozy.panel.withValues(alpha: 0.92),
    shape: const StadiumBorder(side: BorderSide(color: _Cozy.edge, width: 2)),
    child: InkWell(
      customBorder: const StadiumBorder(),
      onTap: onTap,
      child: Padding(
        padding: EdgeInsets.fromLTRB(label == null ? 12 : 18, 8, 18, 8),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (label == null) ...const [
              PixelIcon(PixelIcon.feedTool, height: 24),
              SizedBox(width: 8),
            ],
            Text(
              label ?? 'Feed',
              style: const TextStyle(
                color: _Cozy.text,
                fontSize: 15,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// A plant a bug likes to eat, on its card: the plant grown, and its name.
class _FoodTile extends StatelessWidget {
  const _FoodTile({required this.kind});
  final PlantType kind;

  /// About how many logical pixels one of the plant's pixels is shown.
  static const zoom = 1.0;

  @override
  Widget build(BuildContext context) {
    final ratio = MediaQuery.devicePixelRatioOf(context);
    final pixel = math.max(1, (zoom * ratio).round()) / ratio;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 14, 8),
      decoration: BoxDecoration(
        color: Palette.wood0.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _Cozy.edge),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Image.asset(
            'assets/images/${kind.stages.last.sprite}',
            width: kind.size.width * pixel,
            height: kind.size.height * pixel,
            fit: BoxFit.contain,
            filterQuality: FilterQuality.none,
          ),
          const SizedBox(width: 10),
          Text(
            kind.name,
            style: const TextStyle(
              color: _Cozy.text,
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

/// One plant silhouette per watering a stage takes: the ones done show the
/// plant, the one soaking in fills with it from the soil up ([current]),
/// and the rest are faint silhouettes. Crisp, whole physical pixels.
class _WateringSlots extends StatelessWidget {
  const _WateringSlots({
    required this.done,
    required this.needed,
    required this.current,
    required this.sprite,
    required this.size,
  });
  final int done, needed;
  final double current;

  /// The plant's sprite (grown), [size] of its own pixels (each shown as
  /// whole physical pixels).
  final String sprite;
  final Size size;

  /// About how tall a slot is, in logical pixels.
  static const height = 36.0;

  @override
  Widget build(BuildContext context) {
    final ratio = MediaQuery.devicePixelRatioOf(context);
    final k = math.max(1, (height * ratio / size.height).floor()) / ratio;
    final w = size.width * k, h = size.height * k;
    Widget image({Color? tint}) => Image.asset(
      sprite,
      width: w,
      height: h,
      filterQuality: FilterQuality.none,
      color: tint,
      colorBlendMode: tint == null ? null : BlendMode.srcIn,
      excludeFromSemantics: true,
    );
    return Semantics(
      label: 'Watering ${math.min(done + 1, needed)} of $needed',
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (var i = 0; i < needed; i++)
            SizedBox(
              key: ValueKey('watering-slot-$i'),
              width: w,
              height: h,
              child: i < done
                  ? image()
                  : Stack(
                      alignment: Alignment.bottomCenter,
                      children: [
                        image(tint: _Cozy.edge.withValues(alpha: 0.7)),
                        if (i == done && current > 0)
                          ClipRect(
                            child: Align(
                              alignment: Alignment.bottomCenter,
                              heightFactor: current,
                              child: image(),
                            ),
                          ),
                      ],
                    ),
            ),
        ],
      ),
    );
  }
}

/// A moment's note over the jar's buttons, or what to do with the tool
/// that's out.
class _Note extends StatelessWidget {
  const _Note({super.key, required this.text});
  final String text;

  @override
  Widget build(BuildContext context) => Material(
    color: _Cozy.panel.withValues(alpha: 0.92),
    shape: const StadiumBorder(side: BorderSide(color: _Cozy.edge, width: 2)),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
      child: Text(
        text,
        style: const TextStyle(color: _Cozy.text, fontSize: 15),
      ),
    ),
  );
}

/// The shop's two sections.
enum ShopTab {
  plants('Plants'),
  items('Items');

  const ShopTab(this.label);
  final String label;
}

/// The shop: two tabs, Plants (every kind of plant that's sold, shown
/// grown) and Items (the ball first, then things for the bugs, like the
/// trampoline), each a
/// row of tiles with a picture, a name, what it's for and a price button.
/// One the bank can't pay for yet, or with no room for it in the jar,
/// says why and can't be bought. A seed is paid for as it's planted, a
/// thing as it's placed, the ball as it's bought (it drops straight in).
class _Shop extends StatelessWidget {
  const _Shop({
    required this.game,
    required this.tab,
    required this.onTab,
    required this.onPick,
    required this.onBuyBall,
    required this.onClose,
    required this.onBedFor,
    this.ballFor,
    this.bedPick,
    this.cdPick = false,
    this.onPlayCd,
    this.onBuyCd,
    this.onMoreCds,
  });

  /// Whether it's the boombox's CD picker: the jar's CDs to play
  /// ([onPlayCd]), and more in the shop ([onMoreCds]).
  final bool cdPick;
  final ValueChanged<CdKind>? onPlayCd, onBuyCd;
  final VoidCallback? onMoreCds;
  final TerrariumGame game;
  final ShopTab tab;
  final ValueChanged<ShopTab> onTab;
  final ValueChanged<Placeable> onPick;

  /// Buys the ball ([Ball.price]), Items' first tile.
  final VoidCallback onBuyBall;

  /// The bug the ball's for, tagged on its tile while playing ball is
  /// the milestone on show, or null.
  final String? ballFor;
  final VoidCallback onClose;

  /// The bed being bought while it asks whose it is, or null: it shows
  /// the bugs without a bed of their own to pick from ([onBedFor]).
  final ThingKind? bedPick;
  final void Function(ThingKind bed, CritterSprite owner) onBedFor;

  @override
  Widget build(BuildContext context) {
    final loaded = game.isLoaded;
    final bed = bedPick;
    final kinds = loaded
        ? game.content.plants
              .where((p) => p.price != null || game.wallet == null)
              .toList()
        : <PlantType>[];
    final things = loaded ? game.content.things.toList() : <ThingKind>[];
    final owned = {for (final t in game.thingSprites) t.kind.id};
    // The food each bug being raised loves (its kind's first `eats`),
    // tagged in the shop: an egg's before it hatches, so the letter's
    // advice shows where the player buys.
    final foodFor = <String, String>{};
    for (final n in game.nursery?.critters ?? const <Nursling>[]) {
      final type = game.content.critter(n.kind);
      final food = type.eats.firstOrNull;
      if (food == null || foodFor.containsKey(food)) continue;
      foodFor[food] = n.isEggIn(type)
          ? "Your egg's food"
          : "${n.name ?? type.name}'s food";
    }
    // Who, of the bugs being raised, wants a thing (needs the stat it
    // fills, with none in the jar).
    String? wantedBy(ThingKind kind) {
      final bug = loaded ? game.bugWanting(kind) : null;
      return bug == null ? null : game.nameOf(bug);
    }

    String? whyNot(int? price) {
      final w = game.wallet;
      if (w == null || price == null || w.canAfford(price)) return null;
      return 'Need ${w.shortOf(price)} more';
    }

    // What a plant's for: bug food, without naming the bug (an egg's
    // kind is the hatch's reveal).
    String eaters(PlantType kind) =>
        game.content.critters.any((c) => c.eats.contains(kind.id))
        ? 'Bugs love to eat it'
        : 'A plant';

    Widget disc(CdKind cd) => PixelSprite(
      asset: 'assets/images/${cd.picture}',
      size: const Size(20, 20),
      zoom: 3,
    );
    final cdIn = loaded ? game.cdIn : null;
    final tiles = switch (tab) {
      _ when cdPick => [
        for (final cd in loaded ? game.ownedCds : const <CdKind>[])
          _ShopTile(
            name: cd.name,
            about: 'A song and a dance',
            price: null,
            action: 'Play',
            tag: cd.id == cdIn?.id ? 'In the boombox' : null,
            why: null,
            picture: disc(cd),
            onTap: () => onPlayCd?.call(cd),
          ),
        _ShopTile(
          name: 'More CDs',
          about: 'New songs and dances',
          price: null,
          action: 'Shop',
          why: null,
          picture: const Icon(Icons.storefront, color: _Cozy.soft, size: 48),
          onTap: () => onMoreCds?.call(),
        ),
      ],
      _ when bed != null => [
        for (final bug in game.bugsWithoutABed)
          _ShopTile(
            name: game.nameOf(bug),
            about: "${game.nameOf(bug)}'s own bed",
            price: bed.price,
            tag: identical(game.bugWanting(bed), bug)
                ? '${game.nameOf(bug)} wants one'
                : null,
            why: whyNot(bed.price),
            picture: PixelSprite(
              asset: 'assets/images/${bug.stage.look.sprite}',
              size: bug.stage.size,
              frames: bug.stage.poses.length,
            ),
            onTap: () => onBedFor(bed, bug),
          ),
      ],
      ShopTab.plants => [
        for (final kind in kinds)
          _ShopTile(
            name: kind.name,
            about: eaters(kind),
            price: kind.price,
            tag: foodFor[kind.id],
            why:
                game.whyNoMore(kind) ??
                (game.openSpotsFor(kind).isEmpty
                    ? game.moreRoomLater(kind) ?? 'No room left'
                    : whyNot(kind.price)),
            picture: PixelSprite(
              asset: 'assets/images/${kind.stages.last.sprite}',
              size: kind.size,
            ),
            onTap: () => onPick(kind),
          ),
      ],
      ShopTab.items => [
        _ShopTile(
          name: 'Ball',
          about: 'Play ball with your bugs',
          price: Ball.price,
          tag: ballFor == null ? null : '$ballFor wants to play',
          why: !loaded
              ? null
              : game.ball != null
              ? 'In the jar'
              : whyNot(Ball.price),
          picture: const BallPicture(),
          onTap: onBuyBall,
        ),
        for (final kind in things)
          _ShopTile(
            name: kind.name,
            about: kind.isBoombox
                ? 'Bugs dance to its music'
                : !kind.playable
                ? kind.flows
                      ? 'Soothing, splashing water'
                      : kind.name
                : 'Makes bugs ${kind.fills.more}',
            price: kind.price,
            tag: switch (wantedBy(kind)) {
              final who? => '$who wants one',
              null => null,
            },
            why: kind.isBed && loaded && game.whyNoBed != null
                ? game.whyNoBed
                : !kind.isBed && owned.contains(kind.id)
                ? 'In the jar'
                : game.openSpotsFor(kind).isEmpty
                ? game.moreRoomLater(kind) ?? 'No room left'
                : whyNot(kind.price),
            picture: PixelSprite(
              asset: 'assets/images/${kind.sheet}',
              size: kind.size,
              frames: kind.frames.length,
            ),
            onTap: () => onPick(kind),
          ),
        // The CDs, for the boombox: each a new song and dance.
        if (loaded)
          for (final cd in game.content.cds.where((c) => !c.bundled))
            _ShopTile(
              name: cd.name,
              about: 'CD · A new song and dance',
              price: cd.price,
              why: game.whyNoCd(cd),
              picture: disc(cd),
              onTap: () => onBuyCd?.call(cd),
            ),
      ],
    };

    return Container(
      padding: EdgeInsets.fromLTRB(
        20,
        12,
        12,
        MediaQuery.paddingOf(context).bottom + 16,
      ),
      decoration: const BoxDecoration(
        color: _Cozy.panel,
        border: Border(top: BorderSide(color: _Cozy.edge, width: 2)),
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  cdPick
                      ? 'Pick a CD'
                      : bed == null
                      ? 'Shop'
                      : 'Whose bed is it?',
                  style: TextStyle(
                    color: _Cozy.text,
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (game.wallet case final w?) ...[
                Price(w.dew),
                const SizedBox(width: 4),
              ],
              IconButton(
                tooltip: 'Close',
                onPressed: onClose,
                icon: const Icon(Icons.close, color: _Cozy.soft),
              ),
            ],
          ),
          const SizedBox(height: 4),
          if (!cdPick)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Row(
                children: [
                  for (final t in ShopTab.values) ...[
                    if (t != ShopTab.values.first) const SizedBox(width: 8),
                    Expanded(
                      child: _ShopTabButton(
                        label: t.label,
                        lit: t == tab,
                        dot: t == ShopTab.items && loaded && game.wantsAThing,
                        onTap: () => onTab(t),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          const SizedBox(height: 12),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (final (i, tile) in tiles.indexed) ...[
                  if (i > 0) const SizedBox(width: 12),
                  tile,
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// One of the shop's tabs: lit cream when it's the one open, and with a
/// dot when something there is wanted ([dot]).
class _ShopTabButton extends StatelessWidget {
  const _ShopTabButton({
    required this.label,
    required this.lit,
    required this.onTap,
    this.dot = false,
  });
  final String label;
  final bool lit, dot;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: lit,
    label: dot ? '$label, something here is wanted' : label,
    excludeSemantics: true,
    child: Material(
      color: lit ? _Cozy.litPanel : Palette.wood0.withValues(alpha: 0.6),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: lit ? _Cozy.litEdge : _Cozy.edge, width: 2),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                label,
                style: TextStyle(
                  color: lit ? Palette.wood0 : _Cozy.text,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (dot) ...[
                const SizedBox(width: 6),
                Container(
                  width: 8,
                  height: 8,
                  decoration: const BoxDecoration(
                    color: Palette.glow2,
                    shape: BoxShape.circle,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    ),
  );
}

/// One thing in the shop: its picture, its name, what it's for ([about])
/// and a button with its price, or why it can't be had yet ([why]: dimmed
/// and not tappable).
/// The ball's picture in the shop: its first frame ([BallSprite.frames]),
/// crisp.
class BallPicture extends StatelessWidget {
  const BallPicture({super.key, this.pixel = 6});

  /// How big each of its pixels is, in logical pixels.
  final double pixel;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size(BallSprite.cols * pixel, BallSprite.rows * pixel),
    painter: _BallPainter(pixel),
  );
}

class _BallPainter extends CustomPainter {
  _BallPainter(this.pixel);
  final double pixel;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..isAntiAlias = false;
    final rows = BallSprite.frames.first;
    for (var y = 0; y < rows.length; y++) {
      for (var x = 0; x < rows[y].length; x++) {
        final c = BallSprite.colors[rows[y][x]];
        if (c == null) continue;
        paint.color = c;
        canvas.drawRect(
          Rect.fromLTWH(x * pixel, y * pixel, pixel, pixel),
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_BallPainter old) => old.pixel != pixel;
}

class _ShopTile extends StatelessWidget {
  const _ShopTile({
    required this.name,
    required this.about,
    required this.price,
    required this.why,
    required this.picture,
    required this.onTap,
    this.tag,
    this.action = 'Buy',
  });

  /// What its button says ("Buy", "Play").
  final String action;
  final String name, about;
  final int? price;
  final String? why;

  /// A little note over it ("Your egg's food"), or null.
  final String? tag;
  final Widget picture;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ok = why == null;
    final cost = price;
    return Semantics(
      button: true,
      enabled: ok,
      label: [
        name,
        ?tag,
        about,
        if (cost != null) '$cost ${cost == 1 ? 'dewdrop' : 'dewdrops'}',
        ?why,
      ].join(', '),
      excludeSemantics: true,
      child: SizedBox(
        width: 150,
        child: Material(
          color: Palette.wood0.withValues(alpha: 0.6),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(
              color: tag != null && ok ? _Cozy.litEdge : _Cozy.edge,
              width: tag != null && ok ? 2 : 1,
            ),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: ok ? onTap : null,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 10, 10, 10),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    height: 20,
                    child: tag == null
                        ? null
                        : Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: Palette.glow2,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              tag!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Palette.wood0,
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                  ),
                  const SizedBox(height: 6),
                  SizedBox(
                    height: 72,
                    child: Center(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Opacity(opacity: ok ? 1 : 0.45, child: picture),
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    name,
                    style: TextStyle(
                      color: _Cozy.text.withValues(alpha: ok ? 1 : 0.6),
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  SizedBox(
                    height: 32,
                    child: Text(
                      about,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: _Cozy.soft, fontSize: 12),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    decoration: BoxDecoration(
                      color: ok ? _Cozy.litPanel : Colors.transparent,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: ok ? _Cozy.litEdge : _Cozy.edge,
                        width: 2,
                      ),
                    ),
                    child: Center(
                      child: ok
                          ? Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  action,
                                  style: const TextStyle(
                                    color: Palette.wood0,
                                    fontSize: 14,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                if (cost != null) ...[
                                  const SizedBox(width: 8),
                                  const DewIcon(size: 14),
                                  const SizedBox(width: 3),
                                  Text(
                                    '$cost',
                                    style: const TextStyle(
                                      color: Palette.wood0,
                                      fontSize: 14,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ],
                              ],
                            )
                          : Text(
                              why!,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: _Cozy.soft,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The jar's tools, one round icon button each on [_ToolBar].
/// The tool to pulse on the bar when the player has been idle a while
/// ([_TerrariumScreenState.nudgeAfter]), so there's always a next thing:
/// a hungry bug first, then a dry plant, then litter, then an overgrown
/// plant ([toTrim]), then a thing a bug
/// wants (the ball or the trampoline: [wantsThing]), then a second plant, then trying
/// a color once, then a third plant, the plants only once the bank can
/// buy one ([canBuy]). Null for none.
JarTool? toolToNudge({
  required bool hungry,
  required bool toWater,
  bool toMist = false,
  required bool toRake,
  bool toTrim = false,
  required int plants,
  required bool painted,
  bool canBuy = true,
  bool wantsThing = false,
}) {
  if (hungry) return JarTool.feed;
  if (toWater) return JarTool.water;
  if (toMist) return JarTool.mist;
  if (toRake) return JarTool.rake;
  if (toTrim) return JarTool.shears;
  if (wantsThing) return JarTool.shop;
  if (plants < 2 && canBuy) return JarTool.shop;
  if (!painted) return JarTool.paint;
  if (plants < 3 && canBuy) return JarTool.shop;
  return null;
}

/// The spot in the jar for the idle nudge's finger to tap ([TapHint]),
/// paired with the milestones it teaches, or null: a bug glowing ready to
/// grow up ([readyBug]) first (after an egg's unread [letter]); on "See what your bug wants" ([quest]
/// [Milestone.trampoline]), a bug that wants a thing ([wantsThing]) until
/// a bug's card has been opened ([cardSeen]), then the Shop button takes
/// over; a drop of nectar ([nectar]) on "Pick nectar", or later whenever
/// no tool has work waiting ([toolNudged]).
JarSpot? spotToNudge({
  bool letter = false,
  bool ball = false,
  required Milestone? quest,
  required bool cardSeen,
  required bool wantsThing,
  required bool readyBug,
  required bool nectar,
  required bool toolNudged,
}) {
  if (letter) return JarSpot.letter;
  if (readyBug) return JarSpot.readyBug;
  if (ball &&
      const {
        Milestone.play,
        Milestone.power,
        Milestone.catchBall,
        Milestone.header,
      }.contains(quest)) {
    return JarSpot.ball;
  }
  if ((quest == Milestone.trampoline || quest == Milestone.nap) &&
      wantsThing &&
      !cardSeen) {
    return JarSpot.wantsBug;
  }
  if (nectar && (quest == Milestone.nectar || !toolNudged)) {
    return JarSpot.nectar;
  }
  return null;
}

/// Whether [tool] belongs on the tool bar yet, so the tools come up one
/// at a time rather than all at once: each as the milestone that
/// introduces it comes up ([reached], null in a jar without milestones),
/// or once the jar first gives it something to do. Plant is always
/// there; water once a seed is patted down or a plant's up ([toWater],
/// [sprouted]); the rake once litter lands ([toRake]); feeding once a bug
/// has hatched; the mister once a grown plant wants misting ([toMist]);
/// the shears once one's overgrown ([toTrim]); paint at its milestone
/// (or, without milestones, once a plant's up); moving once two have
/// sprouted; the Terrain tool at its milestone or once a plant's grown all
/// the way up ([grown]; without milestones, once a plant's up).
bool toolWanted(
  JarTool tool, {
  required bool Function(Milestone)? reached,
  required bool toWater,
  required int sprouted,
  required bool toRake,
  required bool hatched,
  required bool toMist,
  required bool toTrim,
  bool grown = false,
}) {
  bool at(Milestone m) => reached?.call(m) ?? false;
  return switch (tool) {
    JarTool.shop => true,
    JarTool.water => at(Milestone.water) || toWater || sprouted > 0,
    JarTool.rake => at(Milestone.rake) || toRake,
    JarTool.feed => !Shelf.nectar && (at(Milestone.feed) || hatched),
    JarTool.mist => at(Milestone.mist) || toMist,
    JarTool.paint => reached == null ? sprouted > 0 : at(Milestone.paint),
    JarTool.terrain =>
      reached == null ? sprouted > 0 : grown || at(Milestone.terrain),
    JarTool.shears => at(Milestone.trim) || toTrim,
    JarTool.move => sprouted >= 2 || (at(Milestone.move) && sprouted > 0),
  };
}

enum JarTool {
  shop('Shop', PixelIcon.shopTool),
  water('Water', PixelIcon.waterTool),
  mist('Mist', PixelIcon.mistTool),
  paint('Paint', PixelIcon.paintTool),
  terrain('Terrain', PixelIcon.terrainTool),
  feed('Feed', PixelIcon.feedTool),
  rake('Rake', PixelIcon.rakeTool),
  shears('Shears', PixelIcon.shearsTool),
  move('Move', PixelIcon.moveTool);

  const JarTool(this.label, this.icon);

  /// Its name, for its tooltip (a long press) and screen readers.
  final String label;
  final PixelIconArt icon;

  /// Whether it's shelved for now ([Shelf.nectar]: feeding), so it's never
  /// on the bar.
  bool get shelved => Shelf.nectar && this == feed;

  /// The bar's slots, its rows bottom first (`docs/tool-bar-slots-plan.md`):
  /// every tool has one place for good, so a tool coming up never moves
  /// another and a player learns where each lives. The bottom row is the
  /// first tools in the order they come up; a row on top appearing never
  /// moves the one under it. Shelved tools have no slot.
  static List<List<JarTool>> get rows => [
    for (final row in _rows)
      [
        for (final t in row)
          if (!t.shelved) t,
      ],
  ];

  static const _rows = [
    [shop, water, rake, paint, move],
    [terrain, shears, mist, feed],
  ];

  /// The most slots a row has room for: five fit an iPhone SE's width.
  static const rowMost = 5;
}

/// The jar's tools as a row of round icon buttons, after v1's: no words,
/// just the icon (a long press says its name). Tap one to take that tool
/// out: its button lights up, with a little x in its corner, and the
/// hint over the bar says what to do. Tap it again to put it away, or
/// another to swap. A tool with nothing to do just now ([ready] false:
/// no plant wants water, nobody has room for nectar) is dimmed; a tap
/// still says why. Each tool has a slot of its own ([JarTool.rows]), so
/// one coming up never moves another: a slot whose tool isn't up yet is a
/// faint socket, and a row with none up isn't drawn.
class _ToolBar extends StatelessWidget {
  const _ToolBar({
    required this.lit,
    required this.shown,
    required this.popping,
    required this.nudge,
    required this.ready,
    required this.onTap,
    this.count,
    this.keyOf,
  });

  /// A key for each tool's button, to find where it is (a demo's finger
  /// taps one), or null for none.
  final Key Function(JarTool)? keyOf;

  /// How many things a tool has waiting, shown on its button (the pieces
  /// to saw off, on the Shears), or null.
  final int Function(JarTool)? count;

  /// The tool that's out, or null.
  final JarTool? lit;

  /// Whether a tool has come up on the bar yet (one that's out always
  /// shows), and whether it came up this visit, so it pops in.
  final bool Function(JarTool) shown;
  final bool Function(JarTool) popping;

  /// The tool pulsing for attention, or null.
  final JarTool? nudge;
  final bool Function(JarTool) ready;
  final void Function(JarTool) onTap;

  /// The space between slots, across and between rows.
  static const spacing = 14.0;
  static const rowSpacing = 10.0;

  /// How wide the bar's widest row is, so a narrower screen scales the
  /// whole bar down rather than wrapping it (the slots never reflow).
  static double get width =>
      JarTool.rowMost * _ToolButton.size + (JarTool.rowMost - 1) * spacing;

  @override
  Widget build(BuildContext context) {
    bool up(JarTool t) => shown(t) || t == lit;
    // Bottom row last, so the bar grows upward from it.
    final rows = [
      for (final row in JarTool.rows.reversed)
        if (row.any(up)) row,
    ];
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: SizedBox(
        width: width,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (i, row) in rows.indexed) ...[
              if (i > 0) const SizedBox(height: rowSpacing),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (final (j, tool) in row.indexed) ...[
                    if (j > 0) const SizedBox(width: spacing),
                    if (up(tool))
                      _PopIn(
                        key: ValueKey(tool),
                        on: popping(tool),
                        child: _ToolButton(
                          key: keyOf?.call(tool),
                          tool: tool,
                          lit: tool == lit,
                          nudged: tool == nudge,
                          ready: ready(tool),
                          count: count?.call(tool) ?? 0,
                          onTap: () => onTap(tool),
                        ),
                      )
                    else
                      _EmptySlot(key: ValueKey('slot:${tool.name}')),
                  ],
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// A slot on the bar whose tool hasn't come up yet: a faint socket, so the
/// gap reads as a rack waiting to be filled. Not tappable, and screen
/// readers skip it.
class _EmptySlot extends StatelessWidget {
  const _EmptySlot({super.key});

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: IgnorePointer(
      child: Container(
        width: _ToolButton.size,
        height: _ToolButton.size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: _Cozy.panel.withValues(alpha: 0.22),
          border: Border.all(
            color: _Cozy.edge.withValues(alpha: 0.35),
            width: 2,
          ),
        ),
      ),
    ),
  );
}

/// A tool button coming up on the bar for the first time ([on]): it
/// springs up from nothing with a little overshoot. Already there, or
/// with Reduce Motion, it's just there.
class _PopIn extends StatelessWidget {
  const _PopIn({super.key, required this.on, required this.child});
  final bool on;
  final Widget child;

  /// How long the pop takes.
  static const time = Duration(milliseconds: 650);

  @override
  Widget build(BuildContext context) {
    final still =
        MediaQuery.reduceMotionOf(context) ||
        MediaQuery.disableAnimationsOf(context);
    if (!on || still) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: time,
      curve: Curves.elasticOut,
      child: child,
      builder: (context, t, child) =>
          Transform.scale(scale: math.max(0, t), child: child),
    );
  }
}

/// A soft pulse round a tool button that has work waiting
/// ([toolToNudge]): a cream ring breathing out and the button swelling a
/// little. With Reduce Motion the ring holds still.
class _Nudge extends StatefulWidget {
  const _Nudge({required this.on, required this.still, required this.child});
  final bool on;
  final bool still;
  final Widget child;

  /// One breath, out and back.
  static const period = Duration(milliseconds: 1400);

  @override
  State<_Nudge> createState() => _NudgeState();
}

class _NudgeState extends State<_Nudge> with SingleTickerProviderStateMixin {
  late final _pulse = AnimationController(vsync: this, duration: _Nudge.period);

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(_Nudge old) {
    super.didUpdateWidget(old);
    _sync();
  }

  void _sync() {
    if (widget.on && !widget.still) {
      if (!_pulse.isAnimating) _pulse.repeat(reverse: true);
    } else {
      _pulse
        ..stop()
        ..value = widget.on ? 1 : 0;
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.on) return widget.child;
    return AnimatedBuilder(
      animation: _pulse,
      child: widget.child,
      builder: (context, child) {
        final t = Curves.easeInOut.transform(_pulse.value);
        return Transform.scale(
          scale: 1 + 0.08 * t,
          child: DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: _Cozy.litEdge.withValues(alpha: 0.35 + 0.4 * t),
                  blurRadius: 8 + 10 * t,
                  spreadRadius: 1 + 3 * t,
                ),
              ],
            ),
            child: child,
          ),
        );
      },
    );
  }
}

/// One of [_ToolBar]'s buttons: a wooden disc with its tool's pixel icon,
/// lit up in cream while the tool is out.
class _ToolButton extends StatelessWidget {
  const _ToolButton({
    super.key,
    required this.tool,
    required this.lit,
    this.nudged = false,
    required this.ready,
    required this.onTap,
    this.count = 0,
  });
  final JarTool tool;
  final bool lit;

  /// How many things it has waiting, in a little badge (none at 0).
  final int count;

  /// Pulsing for attention ([_ToolBar.nudge]).
  final bool nudged;
  final bool ready;
  final VoidCallback onTap;

  /// Its width and height, in logical pixels: more than v1's 44 to tap.
  static const size = 56.0;

  @override
  Widget build(BuildContext context) {
    final reduceMotion =
        MediaQuery.reduceMotionOf(context) ||
        MediaQuery.disableAnimationsOf(context);
    final time = reduceMotion
        ? Duration.zero
        : const Duration(milliseconds: 160);
    return Tooltip(
      message: tool.label,
      triggerMode: TooltipTriggerMode.longPress,
      child: Semantics(
        button: true,
        selected: lit,
        label: tool.label,
        excludeSemantics: true,
        child: _Nudge(
          on: nudged && !lit,
          still: reduceMotion,
          child: AnimatedScale(
            scale: lit ? 1.08 : 1,
            duration: time,
            curve: Curves.easeOut,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                AnimatedContainer(
                  duration: time,
                  width: size,
                  height: size,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: lit
                        ? _Cozy.litPanel
                        : _Cozy.panel.withValues(alpha: 0.92),
                    border: Border.all(
                      color: lit ? _Cozy.litEdge : _Cozy.edge,
                      width: lit ? 3 : 2,
                    ),
                    boxShadow: [
                      if (lit)
                        BoxShadow(
                          color: _Cozy.litEdge.withValues(alpha: 0.55),
                          blurRadius: 12,
                        ),
                    ],
                  ),
                  child: Material(
                    type: MaterialType.transparency,
                    shape: const CircleBorder(),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () {
                        HapticFeedback.selectionClick();
                        onTap();
                      },
                      child: Center(
                        child: Opacity(
                          opacity: ready || lit ? 1 : 0.5,
                          child: PixelIcon(tool.icon, height: 40),
                        ),
                      ),
                    ),
                  ),
                ),
                // A soft count in its corner, after v1's on the Shears, so
                // it's plain how much is waiting without nagging. The x
                // takes the corner while the tool's out.
                if (count > 0 && !lit)
                  Positioned(
                    right: -2,
                    top: -2,
                    child: IgnorePointer(child: _CountBadge(count)),
                  ),
                // The x takes its own taps: its middle is outside the
                // round button's ink, so it would miss it. Its target is the
                // button's corner (a Stack only hit-tests inside its size),
                // with the x drawn a little past it.
                if (lit)
                  Positioned(
                    right: 0,
                    top: 0,
                    width: _PutAwayMark.target,
                    height: _PutAwayMark.target,
                    child: GestureDetector(
                      key: const ValueKey('putAway'),
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        onTap();
                      },
                      child: Align(
                        alignment: Alignment.topRight,
                        child: Transform.translate(
                          offset: const Offset(3, -3),
                          child: const _PutAwayMark(),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The count on a tool's button ([_ToolButton.count]): a little disc in
/// the overgrowth halo's pink ([PlantSprite.glowColor]), as v1's was in
/// its peach, so it reads as the same thing.
class _CountBadge extends StatelessWidget {
  const _CountBadge(this.count);
  final int count;

  @override
  Widget build(BuildContext context) => Container(
    key: const ValueKey('toolCount'),
    constraints: const BoxConstraints(minWidth: 20),
    height: 20,
    padding: const EdgeInsets.symmetric(horizontal: 5),
    decoration: BoxDecoration(
      color: PlantSprite.glowColor,
      borderRadius: BorderRadius.circular(10),
      border: Border.all(color: _Cozy.edge, width: 2),
    ),
    alignment: Alignment.center,
    child: Text(
      '$count',
      style: const TextStyle(
        color: _Cozy.panel,
        fontSize: 11,
        fontWeight: FontWeight.w700,
        height: 1,
      ),
    ),
  );
}

/// The little x on a lit tool's button: tap it (or the button) to put the
/// tool away.
class _PutAwayMark extends StatelessWidget {
  const _PutAwayMark();

  /// The size of its tap target in the button's corner, in logical pixels.
  static const target = 30.0;

  @override
  Widget build(BuildContext context) => Container(
    width: 20,
    height: 20,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: _Cozy.panel,
      border: Border.all(color: _Cozy.litEdge, width: 2),
    ),
    child: const Icon(Icons.close, size: 12, color: _Cozy.text),
  );
}
