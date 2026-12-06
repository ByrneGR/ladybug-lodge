import 'dart:async';
import 'dart:math' as math;

import 'package:flame/game.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'art/palette.dart';
import 'dev_simulator.dart';
import 'frame_stats.dart';
import 'save/save_store.dart';
import 'scene/offscreen.dart';
import 'scene/plant_sprite.dart';
import 'scene/planting_guide.dart';
import 'scene/stress.dart';
import 'scene/terrarium_game.dart';
import 'scene/watering.dart';
import 'settings.dart';
import 'world/garden.dart';
import 'world/nursery.dart';
import 'world/plants.dart';

/// The terrarium, full screen.
class TerrariumScreen extends ConsumerStatefulWidget {
  const TerrariumScreen({super.key});

  @override
  ConsumerState<TerrariumScreen> createState() => _TerrariumScreenState();
}

class _TerrariumScreenState extends ConsumerState<TerrariumScreen> {
  late TerrariumGame game;
  bool _devSimulator = false;

  /// Whether the seed tray is open.
  bool _trayOpen = false;

  /// While planting, what the hint at the bottom says.
  String? _hint;
  Timer? _hintReset;

  bool get _planting => game.planting != null;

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

  /// Starts feeding, or says nobody's hungry.
  void _startFeeding() {
    if (!game.isLoaded) return;
    _feedHintReset?.cancel();
    if (game.startFeeding()) {
      setState(() => _feedHint = feedHint);
      return;
    }
    _flashFeedHint(allFullHint, thenClose: true);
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
    }
  }

  /// What the hint says while planting, before a spot is picked.
  static const plantHint = 'Pick a spot to plant';

  /// What it says once a spot is picked.
  static const pickedHint = 'Tap again to plant here';

  /// What the hint says when nothing's gone wrong.
  String get _steadyHint => game.plantingPick == null ? plantHint : pickedHint;

  /// A moment's note over the jar's buttons, or null.
  String? _note;
  Timer? _noteReset;

  /// What the Water button says when every plant is wet or grown.
  static const nothingToWater = 'Nothing needs water right now';

  /// What the hint says while watering.
  static const waterHint = 'Tap a plant to water it';

  /// Shows [text] over the jar's buttons for a moment.
  void _showNote(String text) {
    _noteReset?.cancel();
    setState(() => _note = text);
    _noteReset = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => _note = null);
    });
  }

  /// Whether the paintbrush is out: each tap on a plant gives it its next
  /// color.
  bool _painting = false;

  /// While painting, the plant tapped last and its color, or null before
  /// one is.
  String? _painted;

  /// What the hint says while painting, before a plant is tapped.
  static const paintHint = 'Tap a plant to change its color';

  void _startPainting() => setState(() {
    _painting = true;
    _painted = null;
  });

  void _stopPainting() => setState(() {
    _painting = false;
    _painted = null;
  });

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
    setState(() => _cardPlot = null);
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

  void _openTray() => setState(() => _trayOpen = true);
  void _closeTray() => setState(() => _trayOpen = false);

  /// Picks a [kind] from the tray: the jar shows where it can go.
  void _pick(PlantType kind) {
    game.startPlanting(kind.id);
    setState(() {
      _trayOpen = false;
      _hint = plantHint;
    });
  }

  void _cancelPlanting() {
    game.stopPlanting();
    _hintReset?.cancel();
    setState(() => _hint = null);
  }

  /// A tap on the jar: plants there while planting, paints the plant
  /// there while painting, feeds a bug there while feeding, otherwise a
  /// critter there cheers.
  Future<void> _tap(Offset at) async {
    if (_watering) return _waterTap(at);
    if (_feeding) {
      _feedTap(at);
      return;
    }
    if (_painting) {
      final plant = game.paintTap(at);
      if (plant != null) {
        setState(() => _painted = '${plant.type.name}: ${plant.colorName}');
      }
      return;
    }
    if (!_planting) {
      if (game.tapAt(at)) return;
      final plant = game.plantAtScreen(at);
      if (plant != null) _openCard(plant);
      return;
    }
    final tap = await game.plantTap(at);
    if (!mounted) return;
    _hintReset?.cancel();
    switch (tap.kind) {
      case PlantingTapKind.planted:
        setState(() => _hint = null);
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

  @override
  void dispose() {
    _hintReset?.cancel();
    _noteReset?.cancel();
    _feedHintReset?.cancel();
    _cardTick?.cancel();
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
    if (!kReleaseMode && _startStress >= 0) {
      _stress = _startStress;
      game = _stressGame(_startStress);
    } else {
      game = _jarGame();
    }
    _logLoad();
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
    return TerrariumGame(
      plants: Garden.fromJson(store.read(Garden.section))?.plants,
      nursery:
          Nursery.fromJson(store.read(Nursery.section)) ??
          Nursery.starting(DateTime.now()),
      onGardenChanged: (garden) => store.write(Garden.section, garden.toJson()),
      onNurseryChanged: (nursery) =>
          store.write(Nursery.section, nursery.toJson()),
      lookAs: !kReleaseMode && ref.read(settingsProvider).freshLadybug
          ? TerrariumGame.freshLadybug
          : const {},
    );
  }

  /// Debug: swaps the jar's ladybugs between the first one and the fresh
  /// one ([TerrariumGame.freshLadybug]), with a new jar to show it.
  void _toggleFresh() {
    ref.read(settingsProvider.notifier).toggleFreshLadybug();
    setState(() {
      _stress = null;
      game = _jarGame();
      _configure();
    });
  }

  /// Debug: moves the jar's clock an hour on, so the plants grow.
  void _skipHour() {
    game.skipAhead(const Duration(hours: 1));
    setState(() {});
  }

  TerrariumGame _stressGame(int bugs) {
    if (bugs == 0) return _jarGame();
    final scene = StressScene.of(bugs);
    return TerrariumGame(
      map: scene.map,
      plants: scene.plants,
      critters: scene.critters,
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
    if (game.isLoaded) {
      game.showMap = showMap;
    } else {
      game.loaded.then(
        (_) => game.showMap = ref.read(settingsProvider).showMap,
      );
    }
    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: (d) => _tap(d.localPosition),
            child: GameWidget(key: ObjectKey(game), game: game),
          ),
          if (kDebugMode)
            Positioned(
              top: MediaQuery.paddingOf(context).top + 6,
              right: 10,
              child: _MapToggle(on: showMap),
            ),
          // Not in release builds; in profile builds too, to measure.
          if (!kReleaseMode)
            Positioned(
              top: MediaQuery.paddingOf(context).top + 6,
              right: kDebugMode ? 52 : 10,
              child: _StressToggle(level: _stress, onTap: _nextStress),
            ),
          if (!kReleaseMode)
            Positioned(
              top: MediaQuery.paddingOf(context).top + 6,
              right: kDebugMode ? 94 : 52,
              child: _ClockSkip(hours: game.skipped.inHours, onTap: _skipHour),
            ),
          if (!kReleaseMode)
            Positioned(
              top: MediaQuery.paddingOf(context).top + 6,
              right: kDebugMode ? 136 : 94,
              child: _FreshToggle(
                on: ref.watch(settingsProvider.select((s) => s.freshLadybug)),
                onTap: _toggleFresh,
              ),
            ),
          if (_stress == null &&
              !_trayOpen &&
              !_planting &&
              !_painting &&
              !_watering &&
              _cardPlot == null &&
              _feedHint == null)
            Positioned(
              left: 0,
              right: 0,
              bottom: MediaQuery.paddingOf(context).bottom + 16,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_note != null) ...[
                    _Note(text: _note!),
                    const SizedBox(height: 8),
                  ],
                  // Wraps on a narrow screen rather than running off it.
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 10,
                    runSpacing: 8,
                    children: [
                      _JarButton(
                        icon: Icons.spa_outlined,
                        label: 'Plant',
                        onTap: _openTray,
                      ),
                      _WaterButton(onTap: _water),
                      _PaintButton(onTap: _startPainting),
                      _JarButton(
                        icon: Icons.water_drop_outlined,
                        label: 'Feed',
                        onTap: _startFeeding,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          if (_planting)
            Positioned(
              left: 16,
              right: 16,
              bottom: MediaQuery.paddingOf(context).bottom + 16,
              child: Center(
                child: _PlantingHint(
                  text: _hint ?? plantHint,
                  onCancel: _cancelPlanting,
                ),
              ),
            ),
          if (_painting)
            Positioned(
              left: 16,
              right: 16,
              bottom: MediaQuery.paddingOf(context).bottom + 16,
              child: Center(
                child: _PlantingHint(
                  key: const ValueKey('paintHint'),
                  text: _painted ?? paintHint,
                  action: 'Done',
                  onCancel: _stopPainting,
                ),
              ),
            ),
          if (_watering)
            Positioned(
              left: 16,
              right: 16,
              bottom: MediaQuery.paddingOf(context).bottom + 16,
              child: Center(
                child: _PlantingHint(
                  key: const ValueKey('waterHint'),
                  text: _hint ?? waterHint,
                  action: 'Done',
                  onCancel: _stopWatering,
                ),
              ),
            ),
          if (_feedHint case final text?
              when !_planting && !_painting && !_watering)
            Positioned(
              left: 16,
              right: 16,
              bottom: MediaQuery.paddingOf(context).bottom + 16,
              child: Center(
                child: _PlantingHint(
                  key: const ValueKey('feedHint'),
                  text: text,
                  onCancel: _feeding ? _cancelFeeding : null,
                ),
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
              child: _SeedTray(game: game, onPick: _pick, onClose: _closeTray),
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
                  onClose: _closeCard,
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
        ],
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

/// Debug: swaps the jar's ladybugs for the fresh one and back, to
/// compare ([TerrariumGame.freshLadybug]).
class _FreshToggle extends StatelessWidget {
  const _FreshToggle({required this.on, required this.onTap});
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    excludeSemantics: true,
    label: on ? 'Show the first ladybug' : 'Show the fresh ladybug',
    child: Material(
      color: Colors.black.withValues(alpha: on ? 0.55 : 0.3),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Icon(
            on ? Icons.auto_awesome : Icons.auto_awesome_outlined,
            size: 20,
            color: Colors.white.withValues(alpha: on ? 1 : 0.7),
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
}

/// One of the jar's buttons: Plant (opens the seed tray), Feed (the bugs
/// that can eat glow).
class _JarButton extends StatelessWidget {
  const _JarButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: _Cozy.panel.withValues(alpha: 0.92),
    shape: const StadiumBorder(side: BorderSide(color: _Cozy.edge, width: 2)),
    child: InkWell(
      customBorder: const StadiumBorder(),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 18, color: _Cozy.text),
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

/// Picks up the watering can, to water the plants.
class _WaterButton extends StatelessWidget {
  const _WaterButton({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: _Cozy.panel.withValues(alpha: 0.92),
    shape: const StadiumBorder(side: BorderSide(color: _Cozy.edge, width: 2)),
    child: InkWell(
      customBorder: const StadiumBorder(),
      onTap: onTap,
      child: const Padding(
        padding: EdgeInsets.fromLTRB(12, 8, 18, 8),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            PixelIcon(PixelIcon.wateringCan, height: 22),
            SizedBox(width: 8),
            Text(
              'Water',
              style: TextStyle(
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

/// Gets the paintbrush out, to change the plants' colors.
class _PaintButton extends StatelessWidget {
  const _PaintButton({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: _Cozy.panel.withValues(alpha: 0.92),
    shape: const StadiumBorder(side: BorderSide(color: _Cozy.edge, width: 2)),
    child: InkWell(
      customBorder: const StadiumBorder(),
      onTap: onTap,
      child: const Padding(
        padding: EdgeInsets.symmetric(horizontal: 18, vertical: 10),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.brush_outlined, size: 18, color: _Cozy.text),
            SizedBox(width: 8),
            Text(
              'Paint',
              style: TextStyle(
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

  final ({String asset, int width, int height}) icon;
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
    required this.onClose,
  });
  final PlantSprite plant;
  final DateTime now;
  final VoidCallback onWater;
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
          if (steps != null) ...[
            const SizedBox(height: 12),
            const Text(
              'Waterings to grow',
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
                    size: type.cell,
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

/// A moment's note over the jar's buttons.
class _Note extends StatelessWidget {
  const _Note({required this.text});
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

/// The seeds to plant: every kind of plant there is (just the mushroom for
/// now), each shown grown. One with no room left in the jar can't be
/// picked.
class _SeedTray extends StatelessWidget {
  const _SeedTray({
    required this.game,
    required this.onPick,
    required this.onClose,
  });
  final TerrariumGame game;
  final ValueChanged<PlantType> onPick;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final kinds = game.isLoaded ? game.content.plants.toList() : <PlantType>[];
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
              const Expanded(
                child: Text(
                  'Seeds',
                  style: TextStyle(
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
          const SizedBox(height: 4),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              for (final kind in kinds)
                _SeedTile(
                  kind: kind,
                  hasRoom: game.openSpotsFor(kind).isNotEmpty,
                  onTap: () => onPick(kind),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// One kind of seed in the tray: the plant grown, crisp, and its name.
class _SeedTile extends StatelessWidget {
  const _SeedTile({
    required this.kind,
    required this.hasRoom,
    required this.onTap,
  });
  final PlantType kind;
  final bool hasRoom;
  final VoidCallback onTap;

  /// About how many logical pixels an art pixel of the plant is shown.
  static const zoom = 3.0;

  /// How many logical pixels one of its sprite's pixels is shown: about
  /// [zoom] an art pixel, as whole physical pixels so it stays crisp.
  double _pixel(BuildContext context) {
    final ratio = MediaQuery.devicePixelRatioOf(context);
    return math.max(1, (zoom * ratio / kind.density).round()) / ratio;
  }

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    enabled: hasRoom,
    label: hasRoom ? kind.name : '${kind.name}: no room left',
    excludeSemantics: true,
    child: Material(
      color: Palette.wood0.withValues(alpha: 0.6),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: _Cozy.edge),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: hasRoom ? onTap : null,
        child: Opacity(
          opacity: hasRoom ? 1 : 0.45,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Image.asset(
                  'assets/images/${kind.stages.last.sprite}',
                  width: kind.cell.width * _pixel(context),
                  height: kind.cell.height * _pixel(context),
                  fit: BoxFit.contain,
                  filterQuality: FilterQuality.none,
                ),
                const SizedBox(height: 6),
                Text(
                  hasRoom ? kind.name : 'No room left',
                  style: const TextStyle(
                    color: _Cozy.text,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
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

/// While planting or watering: what to do (or why that spot won't do),
/// and a way out. While painting, the same: what to do (or the plant
/// painted last and its color), and Done. While feeding, what to do (or why that bug won't do),
/// and Cancel; with nothing to cancel ([onCancel] null), just the words.
class _PlantingHint extends StatelessWidget {
  const _PlantingHint({
    super.key,
    required this.text,
    required this.onCancel,
    this.action = 'Cancel',
  });
  final String text;
  final VoidCallback? onCancel;

  /// What the way out says.
  final String action;

  @override
  Widget build(BuildContext context) => Material(
    color: _Cozy.panel.withValues(alpha: 0.92),
    shape: const StadiumBorder(side: BorderSide(color: _Cozy.edge, width: 2)),
    child: Padding(
      padding: const EdgeInsets.only(left: 18, right: 4),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Text(
              text,
              style: const TextStyle(color: _Cozy.text, fontSize: 15),
            ),
          ),
          const SizedBox(width: 4),
          if (onCancel != null)
            TextButton(
              onPressed: onCancel,
              style: TextButton.styleFrom(foregroundColor: _Cozy.soft),
              child: Text(action),
            )
          else
            const SizedBox(height: 48, width: 14),
        ],
      ),
    ),
  );
}
