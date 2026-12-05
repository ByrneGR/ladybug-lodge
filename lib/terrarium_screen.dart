import 'package:flame/game.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'dev_simulator.dart';
import 'frame_stats.dart';
import 'scene/stress.dart';
import 'scene/terrarium_game.dart';
import 'settings.dart';

/// The terrarium, full screen.
class TerrariumScreen extends ConsumerStatefulWidget {
  const TerrariumScreen({super.key});

  @override
  ConsumerState<TerrariumScreen> createState() => _TerrariumScreenState();
}

class _TerrariumScreenState extends ConsumerState<TerrariumScreen> {
  TerrariumGame game = TerrariumGame();
  bool _devSimulator = false;

  /// Debug: which of [StressScene.levels] is showing, or null for the jar
  /// as it is, without frame stats.
  int? _stress;

  @override
  void initState() {
    super.initState();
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
      final n = next ?? 0;
      if (n == 0) {
        game = TerrariumGame();
      } else {
        final scene = StressScene.of(n);
        game = TerrariumGame(
          map: scene.map,
          plants: scene.plants,
          critters: scene.critters,
        );
      }
      _configure();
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
