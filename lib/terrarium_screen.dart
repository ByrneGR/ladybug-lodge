import 'package:flame/game.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'dev_simulator.dart';
import 'scene/terrarium_game.dart';
import 'settings.dart';

/// The terrarium, full screen.
class TerrariumScreen extends ConsumerStatefulWidget {
  const TerrariumScreen({super.key});

  @override
  ConsumerState<TerrariumScreen> createState() => _TerrariumScreenState();
}

class _TerrariumScreenState extends ConsumerState<TerrariumScreen> {
  final game = TerrariumGame();

  @override
  void initState() {
    super.initState();
    isDebugInIosSimulator().then((on) {
      if (mounted) game.devSimulator = on;
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    game
      ..setDevicePixelRatio(MediaQuery.devicePixelRatioOf(context))
      // iOS's Reduce Motion is `reduceMotion`; Android's Remove animations
      // is `disableAnimations`. Either holds the scene still.
      ..reduceMotion =
          MediaQuery.reduceMotionOf(context) ||
          MediaQuery.disableAnimationsOf(context);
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
            child: GameWidget(game: game),
          ),
          if (kDebugMode)
            Positioned(
              top: MediaQuery.paddingOf(context).top + 6,
              right: 10,
              child: _MapToggle(on: showMap),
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
