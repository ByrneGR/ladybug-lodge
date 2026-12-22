import 'dart:async';
import 'dart:math' as math;

import 'package:flame/components.dart' show Component;
import 'package:flutter/animation.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show Widget;

import '../content/content.dart';
import '../scene/terrarium_game.dart';
import '../terrarium_screen.dart' show JarTool;

/// A demo: a guiding finger showing how to do something tricky, in a
/// practice jar of its own ([jar]), never the player's. The jar is the real
/// scene and the finger uses it as a player's would, so a demo always shows
/// what the game really does. [play] is its script, told to a [DemoStage].
///
/// To add one: write its jar and script (`raking_demo.dart` is the
/// pattern) and list it in `demos.dart` by the milestones it helps with.
class Demo {
  const Demo({
    required this.title,
    required this.tool,
    required this.jar,
    required this.play,
  });

  /// What it shows, in a few words.
  final String title;

  /// The tool it takes out, which is on its tool bar whether or not the
  /// player's has it yet; null for none.
  final JarTool? tool;

  /// A new practice jar. It's given no bank and nothing to save with, so
  /// nothing in it pays, costs or is kept.
  final TerrariumGame Function(ContentRegistry content) jar;

  /// What the finger does, start to end.
  final Future<void> Function(DemoStage stage) play;
}

/// What the finger's touches do in the jar, as the screen's gestures would
/// (logical screen points): a tool's start, move and end.
typedef DemoTouch = ({
  void Function(Offset at) down,
  void Function(Offset at) move,
  void Function() up,
});

/// Where a [Demo] plays: its practice jar, the finger and what's said. A
/// script awaits one thing after another ([say], [glideTo], [drag],
/// [until]); each takes its time on the jar's own clock ([tick], stepped by
/// the jar), so finger and jar never drift apart. Points are art pixels.
/// Once it's closed ([dispose]) nothing more happens: whatever the script
/// was awaiting never comes.
class DemoStage extends ChangeNotifier {
  DemoStage(this.game, {this.toolSpot}) {
    game.add(_Ticker(tick));
  }

  final TerrariumGame game;

  /// The middle of a tool's button on the screen, or null if it can't say.
  final Offset? Function(JarTool tool)? toolSpot;

  /// What the finger's touches do in the jar; set by the script.
  DemoTouch? touch;

  /// How fast the finger moves between touches and while pulling, art
  /// pixels a second: slow enough to follow.
  static const glideSpeed = 210.0, pullSpeed = 120.0;

  /// How long the finger takes to come down or lift.
  static const pressFor = 0.18;

  /// Where the finger is on the screen, or null while it's away.
  Offset? get finger => _finger;
  Offset? _finger;

  /// How far down it is, 0 (hovering) to 1 (touching).
  double get press => _press;
  double _press = 0;

  /// What's said now, or null.
  String? get says => _says;
  String? _says;

  /// The tool that's out, lit on the bar.
  JarTool? get lit => _lit;
  JarTool? _lit;

  /// Widgets shown over the jar ([show]).
  List<Widget> get shown => List.unmodifiable(_shown);
  final _shown = <Widget>[];

  /// The step under way: true once it's done.
  bool Function(double dt)? _step;
  Completer<void>? _stepDone;
  bool _closed = false;

  /// Moves the step under way on [dt] seconds.
  void tick(double dt) {
    final step = _step;
    if (_closed || step == null) return;
    if (step(dt)) {
      final done = _stepDone!;
      _step = _stepDone = null;
      done.complete();
    }
    notifyListeners();
  }

  Future<void> _run(bool Function(double dt) step) {
    assert(_step == null, 'await each step of a demo before the next');
    _step = step;
    return (_stepDone = Completer<void>()).future;
  }

  /// Runs [each] with 0 to 1 over [seconds].
  Future<void> _over(double seconds, void Function(double share) each) {
    var t = 0.0;
    return _run((dt) {
      t += dt;
      final share = seconds <= 0 ? 1.0 : math.min(1.0, t / seconds);
      each(share);
      return share >= 1;
    });
  }

  /// Says [text] over the tool bar, till the next.
  void say(String? text) {
    if (_closed) return;
    _says = text;
    notifyListeners();
  }

  /// Shows a widget over the jar till it calls `done`.
  void show(Widget Function(VoidCallback done) build) {
    if (_closed) return;
    late final Widget widget;
    widget = build(() {
      if (_closed) return;
      _shown.remove(widget);
      notifyListeners();
    });
    _shown.add(widget);
    notifyListeners();
  }

  Future<void> wait(double seconds) => _over(seconds, (_) {});

  /// Waits till [met], at most [atMost] seconds; whether it was.
  Future<bool> until(bool Function() met, {double atMost = 10}) async {
    var t = 0.0, was = false;
    await _run((dt) {
      t += dt;
      was = met();
      return was || t >= atMost;
    });
    return was;
  }

  /// Glides the finger, off the glass, to [art].
  Future<void> glideTo(Offset art) => _glide(game.fit!.toScreen(art));

  Future<void> _glide(Offset to) {
    final zoom = game.fit!.zoom;
    // It comes in from below.
    final from = _finger ??= Offset(to.dx, to.dy + 70 * zoom);
    final far = (to - from).distance / zoom;
    return _over(
      (far / glideSpeed).clamp(0.3, 1.1),
      (k) => _finger = Offset.lerp(from, to, Curves.easeInOut.transform(k)),
    );
  }

  /// Puts the finger down where it is.
  Future<void> down() async {
    await _over(pressFor, (k) => _press = k);
    touch?.down(_finger!);
  }

  /// Lifts it.
  Future<void> lift() {
    touch?.up();
    return _over(pressFor, (k) => _press = 1 - k);
  }

  /// Pulls the finger, down on the glass, to [art]: over [seconds], or at
  /// [pullSpeed].
  Future<void> pullTo(
    Offset art, {
    double? seconds,
    Curve curve = Curves.easeInOut,
  }) {
    final from = _finger!, to = game.fit!.toScreen(art);
    final far = (to - from).distance / game.fit!.zoom;
    return _over(seconds ?? math.max(0.3, far / pullSpeed), (k) {
      _finger = Offset.lerp(from, to, curve.transform(k));
      touch?.move(_finger!);
    });
  }

  /// A whole drag: glides to [from], touches down, pulls to [to], lifts.
  Future<void> drag(Offset from, Offset to) async {
    await glideTo(from);
    await down();
    await pullTo(to);
    await wait(0.12);
    await lift();
  }

  /// Taps [tool] on the bar, which lights up; [take] takes it out.
  Future<void> tapTool(JarTool tool, void Function() take) async {
    if (toolSpot?.call(tool) case final at?) {
      await _glide(at);
      await wait(0.25);
      await _over(pressFor, (k) => _press = k);
      _lit = tool;
      take();
      await _over(pressFor, (k) => _press = 1 - k);
    } else {
      _lit = tool;
      take();
    }
  }

  /// The tool's put away.
  void putAway() {
    _lit = null;
    notifyListeners();
  }

  /// The finger goes.
  void leave() {
    _finger = null;
    _press = 0;
    notifyListeners();
  }

  @override
  void dispose() {
    _closed = true;
    _step = _stepDone = null;
    super.dispose();
  }
}

/// Steps the stage with its jar.
class _Ticker extends Component {
  _Ticker(this.onTick);
  final void Function(double dt) onTick;

  @override
  void update(double dt) => onTick(dt);
}
