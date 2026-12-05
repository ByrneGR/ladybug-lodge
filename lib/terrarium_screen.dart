import 'package:flame/game.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'dev_simulator.dart';
import 'frame_stats.dart';
import 'save/save_store.dart';
import 'scene/offscreen.dart';
import 'scene/stress.dart';
import 'scene/terrarium_game.dart';
import 'settings.dart';
import 'world/garden.dart';

/// The terrarium, full screen.
class TerrariumScreen extends ConsumerStatefulWidget {
  const TerrariumScreen({super.key});

  @override
  ConsumerState<TerrariumScreen> createState() => _TerrariumScreenState();
}

class _TerrariumScreenState extends ConsumerState<TerrariumScreen> {
  late TerrariumGame game;
  bool _devSimulator = false;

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

  /// The jar, with its garden as saved, saving it as it grows.
  TerrariumGame _jarGame() {
    final store = ref.read(saveStoreProvider);
    return TerrariumGame(
      plants: Garden.fromJson(store.read(Garden.section))?.plants,
      onGardenChanged: (garden) => store.write(Garden.section, garden.toJson()),
    );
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
            onTapUp: (d) => game.tapAt(d.localPosition),
            onHorizontalDragUpdate: (d) => game.dragBy(d.delta.dx),
            onHorizontalDragEnd: (_) => game.releaseDrag(),
            onHorizontalDragCancel: game.releaseDrag,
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
