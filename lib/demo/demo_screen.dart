import 'package:flame/game.dart' show GameWidget;
import 'package:material_ui/material_ui.dart';

import '../art/palette.dart';
import '../art/terrarium_art.dart';
import '../content/content.dart';
import '../scene/terrarium_game.dart';
import '../terrarium_screen.dart' show JarTool;
import 'demo.dart';
import 'demo_finger.dart';

/// Plays a [Demo] full screen: its practice jar, the jar's own tool bar and
/// notes ([toolBar], [note], so they look as they do in play), and the
/// guiding finger over them. Touches do nothing but close it, or play it
/// again once it's done.
class DemoScreen extends StatefulWidget {
  const DemoScreen({
    required this.demo,
    required this.content,
    required this.toolBar,
    required this.note,
    this.devSimulator = false,
    super.key,
  });

  final Demo demo;
  final ContentRegistry content;

  /// The tool bar with a tool lit, each button given its key.
  final Widget Function(JarTool? lit, Key Function(JarTool tool) keyOf) toolBar;

  /// A note over the tool bar.
  final Widget Function(String text) note;

  /// As the player's jar ([TerrariumGame.devSimulator]).
  final bool devSimulator;

  static const badge = 'Demo', close = 'Close demo';
  static const again = 'Watch again', done = 'Got it';

  /// Opens it over the screen; done once it's closed.
  static Future<void> show(
    BuildContext context, {
    required Demo demo,
    required ContentRegistry content,
    required Widget Function(JarTool? lit, Key Function(JarTool tool) keyOf)
    toolBar,
    required Widget Function(String text) note,
    bool devSimulator = false,
  }) {
    final time = _still(context)
        ? Duration.zero
        : const Duration(milliseconds: 300);
    return Navigator.of(context).push(
      PageRouteBuilder<void>(
        transitionDuration: time,
        reverseTransitionDuration: time,
        pageBuilder: (_, _, _) => DemoScreen(
          demo: demo,
          content: content,
          toolBar: toolBar,
          note: note,
          devSimulator: devSimulator,
        ),
        transitionsBuilder: (_, animation, _, child) =>
            FadeTransition(opacity: animation, child: child),
      ),
    );
  }

  static bool _still(BuildContext context) =>
      MediaQuery.reduceMotionOf(context) ||
      MediaQuery.disableAnimationsOf(context);

  @override
  State<DemoScreen> createState() => _DemoScreenState();
}

class _DemoScreenState extends State<DemoScreen> {
  late TerrariumGame _game;
  DemoStage? _stage;
  bool _over = false;

  final _area = GlobalKey();
  final _toolKeys = <JarTool, GlobalKey>{};

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _configure();
  }

  void _configure() => _game
    ..setDevicePixelRatio(MediaQuery.devicePixelRatioOf(context))
    ..reduceMotion = DemoScreen._still(context);

  /// A new practice jar, and the demo played in it once it's loaded.
  Future<void> _start() async {
    final game = _game = widget.demo.jar(widget.content)
      ..devSimulator = widget.devSimulator;
    _over = false;
    await game.loaded;
    if (!mounted || game != _game) return;
    final stage = DemoStage(game, toolSpot: _toolSpot);
    setState(() => _stage = stage);
    await widget.demo.play(stage);
    if (!mounted || stage != _stage) return;
    setState(() => _over = true);
  }

  void _again() {
    final old = _stage;
    setState(() {
      _stage = null;
      _start();
      _configure();
    });
    old?.dispose();
  }

  Offset? _toolSpot(JarTool tool) {
    final button = _toolKeys[tool]?.currentContext?.findRenderObject();
    final area = _area.currentContext?.findRenderObject();
    if (button is! RenderBox || area is! RenderBox) return null;
    if (!button.attached || !button.hasSize) return null;
    return button.localToGlobal(
      button.size.center(Offset.zero),
      ancestor: area,
    );
  }

  @override
  void dispose() {
    _stage?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final stage = _stage;
    return Scaffold(
      backgroundColor: Palette.wood0,
      body: Stack(
        key: _area,
        fit: StackFit.expand,
        children: [
          IgnorePointer(
            child: GameWidget(key: ObjectKey(_game), game: _game),
          ),
          if (stage != null)
            ListenableBuilder(
              listenable: stage,
              builder: (context, _) => _overlay(context, stage),
            ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Align(
                alignment: Alignment.topCenter,
                child: Row(
                  children: [
                    const SizedBox(width: 48),
                    Expanded(
                      child: Center(
                        heightFactor: 1,
                        child: widget.note(
                          '${DemoScreen.badge}: ${widget.demo.title}',
                        ),
                      ),
                    ),
                    IconButton.filled(
                      tooltip: DemoScreen.close,
                      onPressed: () => Navigator.of(context).pop(),
                      style: IconButton.styleFrom(
                        backgroundColor: Palette.wood2,
                        foregroundColor: Palette.cream3,
                      ),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _overlay(BuildContext context, DemoStage stage) {
    final fit = stage.game.fit;
    return Stack(
      fit: StackFit.expand,
      children: [
        Positioned(
          left: 16,
          right: 16,
          bottom: MediaQuery.paddingOf(context).bottom + 16,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (stage.says case final says?) ...[
                Semantics(liveRegion: true, child: widget.note(says)),
                const SizedBox(height: 10),
              ],
              if (_over)
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 12,
                  runSpacing: 8,
                  children: [
                    _button(DemoScreen.again, Palette.cream2, _again),
                    _button(
                      DemoScreen.done,
                      Palette.glow3,
                      () => Navigator.of(context).pop(),
                    ),
                  ],
                )
              else
                ExcludeSemantics(
                  child: IgnorePointer(
                    child: widget.toolBar(
                      stage.lit,
                      (tool) => _toolKeys.putIfAbsent(tool, GlobalKey.new),
                    ),
                  ),
                ),
            ],
          ),
        ),
        for (final shown in stage.shown)
          KeyedSubtree(key: ObjectKey(shown), child: shown),
        if (stage.finger case final at? when fit != null)
          IgnorePointer(
            child: CustomPaint(
              painter: DemoFingerPainter(
                tip: at,
                press: stage.press,
                cell: fit.zoom * TerrariumArt.coarse,
                devicePixelRatio: fit.devicePixelRatio,
              ),
            ),
          ),
      ],
    );
  }

  Widget _button(String text, Color color, VoidCallback onTap) => FilledButton(
    onPressed: onTap,
    style: FilledButton.styleFrom(
      backgroundColor: color,
      foregroundColor: Palette.wood2,
      minimumSize: const Size(120, 48),
      textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
    ),
    child: Text(text),
  );
}
