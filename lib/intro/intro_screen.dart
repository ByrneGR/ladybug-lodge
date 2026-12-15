import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'intro_art.dart';
import 'intro_scenes.dart';
import 'gardens_scene.dart';
import 'opening_lines.dart';

typedef _Ease = double Function(double t);

double _lin(double t) => t;
double _out(double t) => 1 - (1 - t) * (1 - t);
double _in(double t) => t * t;
double _inOut(double t) => t < .5 ? 2 * t * t : 1 - math.pow(-2 * t + 2, 2) / 2;

double _lerp(double a, double b, double t) => a + (b - a) * t;

class _Timer {
  _Timer(this.at);
  final double at;
  final done = Completer<void>();
}

class _Anim {
  _Anim(this.time, this.ease, this.step);
  final double time;
  final _Ease ease;
  final void Function(double k) step;
  double t = 0;
  final done = Completer<void>();
}

/// A line typing out, a letter at a time.
class _Typing {
  _Typing(this.text, {required this.talk});
  final String text;

  /// Whether someone's speaking it (their portrait's mouth moves).
  final bool talk;
  double acc = 0;
  int shown = 0;
  final done = Completer<void>();
  bool get finished => shown >= text.length;

  void finish() {
    shown = text.length;
    if (!done.isCompleted) done.complete();
  }
}

/// The opening cinematic (`docs/opening-cinematic-plan.md`), played once on
/// a first launch before the jar: a storm blows a ladybug egg from its
/// clutch into a gutter, Skipper the courier finds it and brings it to the
/// Ladybug Lodge, and sets it on the moss for the player. Told in a
/// dialogue box under a pixel stage, as a handheld RPG would; a tap moves
/// it on, and Skip leaves at any moment.
///
/// A first pass, after the web mockup (`docs/opening-cinematic/`): its
/// scenes and Skipper are the mockup's placeholders, the last scene is a
/// picture of the planter rather than the jar itself, and there's no
/// sound or pixel font yet.
class IntroScreen extends StatefulWidget {
  const IntroScreen({super.key, required this.onDone});

  /// Called once, when the story ends or is skipped.
  final VoidCallback onDone;

  /// Off in tests (`test/flutter_test_config.dart`), so the app opens on
  /// the jar as before.
  static bool enabled = true;

  /// Whether a launch plays the opening: on a first launch only, never for
  /// a player who has a jar already or has seen it.
  static bool shouldPlay({required bool seen, required bool hasJar}) =>
      enabled && !seen && !hasJar;

  /// The skip button's label for screen readers.
  static const skipLabel = 'Skip the opening';

  @override
  State<IntroScreen> createState() => _IntroScreenState();
}

class _IntroScreenState extends State<IntroScreen>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  Duration _last = Duration.zero;

  /// Seconds since the last frame was painted, for the scene's motion.
  double _dt = 0;

  IntroStage? _stage;
  IntroScene? _scene;
  bool _reduceMotion = false;

  // Screen effects.
  double _fade = 1, _iris = 400, _irisX = 240, _irisY = 160;
  double _flash = 0, _shake = 0;
  final _shakeRandom = math.Random();

  // Running the story: what's waiting on time, and on the player.
  int _gen = 0;
  final _timers = <_Timer>[];
  final _anims = <_Anim>[];
  _Typing? _typing;
  Completer<void>? _next;
  Completer<int>? _choice;
  List<String>? _options;
  int _selected = 0;

  // What's on screen.
  bool _boxShown = false, _narrating = false, _title = false;
  String? _speaker;
  bool _done = false;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_tick)..start();
    IntroArt.load().then((art) {
      if (!mounted) return;
      setState(() {
        _stage = IntroStage(art)..reduceMotion = _reduceMotion;
        _scene = BlackScene(_stage!);
      });
      _play();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduceMotion =
        MediaQuery.reduceMotionOf(context) ||
        MediaQuery.disableAnimationsOf(context);
    _stage?.reduceMotion = _reduceMotion;
  }

  @override
  void dispose() {
    _cancel();
    _ticker.dispose();
    super.dispose();
  }

  void _tick(Duration elapsed) {
    final dt = math.min(.1, (elapsed - _last).inMicroseconds / 1e6);
    _last = elapsed;
    final stage = _stage;
    if (stage == null) return;
    stage.clock += dt;
    _dt += dt;
    for (final t in [..._timers]) {
      if (stage.clock >= t.at) {
        _timers.remove(t);
        t.done.complete();
      }
    }
    for (final a in [..._anims]) {
      a.t += dt;
      a.step(a.ease(math.min(1, a.t / a.time)));
      if (a.t >= a.time) {
        _anims.remove(a);
        a.done.complete();
      }
    }
    final ty = _typing;
    if (ty != null && !ty.finished) {
      ty.acc += dt * 42;
      while (ty.acc >= 1 && !ty.finished) {
        final ch = ty.text[ty.shown];
        final cost = '.!?…'.contains(ch) ? 7 : (ch == ',' ? 4 : 1);
        if (ty.acc < cost) break;
        ty.acc -= cost;
        ty.shown++;
      }
      if (ty.finished) ty.finish();
    }
    _shake = math.max(0, _shake - dt * 8);
    _flash = math.max(0, _flash - dt * 1.6);
    setState(() {});
  }

  // The story's verbs. Cancelling ([_cancel]) drops whatever is waiting, so
  // the story it belongs to never goes on.

  Future<void> _wait(double seconds) {
    final t = _Timer(_stage!.clock + seconds);
    _timers.add(t);
    return t.done.future;
  }

  Future<void> _anim(
    double time,
    void Function(double k) step, [
    _Ease ease = _inOut,
  ]) {
    final a = _Anim(math.max(time, 1e-4), ease, step);
    _anims.add(a);
    return a.done.future;
  }

  Future<void> _fadeTo(double to, double time) {
    final from = _fade;
    return _anim(time, (k) => _fade = _lerp(from, to, k));
  }

  Future<void> _fly(
    Courier c,
    double x,
    double y,
    double time, [
    _Ease ease = _inOut,
  ]) {
    final x0 = c.x, y0 = c.y;
    return _anim(time, (k) {
      c
        ..x = _lerp(x0, x, k)
        ..y = _lerp(y0, y, k);
    }, ease);
  }

  Future<void> _type(String line, {required bool talk}) {
    final ty = _typing = _Typing(line, talk: talk);
    return ty.done.future;
  }

  Future<void> _ask() => (_next = Completer<void>()).future;

  Future<void> _say(String? who, String line) async {
    _narrating = false;
    _boxShown = true;
    _speaker = who;
    await _type(line, talk: who != null);
    await _ask();
  }

  Future<void> _lines(String? who, List<String> lines) async {
    for (final l in lines) {
      await _say(who, l);
    }
  }

  Future<void> _narrate(String line) async {
    _boxShown = false;
    _narrating = true;
    await _type(line, talk: false);
    await _ask();
    _narrating = false;
    _typing = null;
  }

  void _hideBox() {
    _boxShown = false;
    _typing = null;
  }

  /// Skipper asks [question], and the player answers from [options].
  Future<int> _question(String question, List<String> options) async {
    _boxShown = true;
    _speaker = OpeningLines.skipper;
    await _type(question, talk: true);
    _options = options;
    _selected = 0;
    return (_choice = Completer<int>()).future;
  }

  void _pick(int i) {
    final c = _choice;
    if (c == null) return;
    _choice = null;
    _options = null;
    HapticFeedback.selectionClick();
    c.complete(i);
  }

  /// A tap: finish the line typing out, or move on from a finished one.
  void _advance() {
    final ty = _typing;
    if (ty != null && !ty.finished) {
      ty.finish();
      return;
    }
    if (_next case final n?) {
      _next = null;
      n.complete();
    }
  }

  void _lightning() {
    if (!_reduceMotion) {
      _flash = .45;
      _shake = 3;
    }
    HapticFeedback.heavyImpact();
  }

  void _cancel() {
    _gen++;
    _timers.clear();
    _anims.clear();
    _typing = null;
    _next = null;
    _choice = null;
    _options = null;
  }

  /// Ends the opening: skipped, or tapped past its title.
  void _finish() {
    if (_done) return;
    _done = true;
    _cancel();
    widget.onDone();
  }

  // The story.

  Future<void> _play() async {
    final gen = _gen;
    for (final chapter in [
      _prologue,
      _town,
      _storm,
      _lost,
      _rescue,
      _lodge,
      _window,
      _titleCard,
    ]) {
      if (gen != _gen || !mounted) return;
      await chapter();
    }
  }

  Future<void> _prologue() async {
    _scene = BlackScene(_stage!);
    _fade = 0;
    await _wait(.6);
    await _narrate(OpeningLines.prologue);
  }

  Future<void> _town() async {
    final town = TownScene(_stage!);
    _scene = town;
    _fade = 1;
    _fadeTo(0, 1.2);
    _anim(9, (k) => town.pan = 40 * k);
    await _wait(1.2);
    await _say(null, OpeningLines.town);
    _hideBox();
    await _fadeTo(1, .6);
    final gardens = GardensScene(_stage!);
    _scene = gardens;
    _anim(GardensScene.panTime, (k) => gardens.pan = GardensScene.panMost * k);
    await _fadeTo(0, .6);
    await _say(null, OpeningLines.gardens);
    _hideBox();
    await _fadeTo(1, .8);
  }

  Future<void> _storm() async {
    final stage = _stage!;
    _scene = TownScene(stage, pan: 30, storm: true);
    _fade = 1;
    await _fadeTo(0, 1);
    _lightning();
    await _say(null, OpeningLines.storm);
    _hideBox();
    await _fadeTo(1, .5);
    final branch = BranchScene(stage);
    _scene = branch;
    await _fadeTo(0, .6);
    await _say(null, OpeningLines.wind);
    _hideBox();
    branch.wobbling = false;
    _lightning();
    if (_reduceMotion) {
      branch.showsEgg = false;
      await _wait(.6);
    } else {
      final x0 = branch.heroX, y0 = branch.heroY, from = stage.clock;
      _anim(1.4, (k) {
        branch
          ..eggX = _lerp(x0, 560, k)
          ..eggRot = ((stage.clock - from) / .11).floor() % 4;
      }, _in);
      await _anim(1.4, (k) => branch.eggY = _lerp(y0, 60, k), _out);
    }
    await _say(null, OpeningLines.sweptAway);
    _hideBox();
    await _fadeTo(1, .8);
  }

  Future<void> _lost() async {
    final gutter = GutterScene(_stage!);
    _scene = gutter;
    _fade = 1;
    await _fadeTo(0, 1);
    await _lines(null, OpeningLines.lost);
    _hideBox();
    _anim(3, (k) => gutter.rain = 1 - k);
    await _anim(3.5, (k) => gutter.dawn = k);
    await _say(null, OpeningLines.dawn);
    _hideBox();
  }

  Future<void> _rescue() async {
    final skipper = Courier(x: -200, y: -60, s: 4, eggS: 2);
    final gutter = GutterScene(_stage!, dawn: 1, rain: 0)..courier = skipper;
    _scene = gutter;
    _fade = 0;
    await _fly(skipper, 74, 82, 1.6, _out);
    skipper.landed = true;
    HapticFeedback.lightImpact();
    await _lines(OpeningLines.skipper, OpeningLines.found);
    _hideBox();
    skipper.landed = false;
    await _fly(skipper, 126, 64, .6);
    gutter.eggX = null;
    skipper.carry = true;
    HapticFeedback.lightImpact();
    await _wait(.3);
    await _fly(skipper, 620, -160, 1.3, _in);
  }

  Future<void> _lodge() async {
    final stage = _stage!;
    final flying = Courier(x: -120, y: 110, carry: true);
    _scene = TownScene(stage, pan: 40)..courier = flying;
    _fade = 0;
    final rise = _anim(3.2, (k) => flying.y = _lerp(110, 70, k));
    await _anim(3.2, (k) => flying.x = _lerp(-120, 560, k), _lin);
    await rise;
    await _fadeTo(1, .6);
    final lodge = LodgeScene(stage);
    _scene = lodge;
    await _fadeTo(0, 1);
    await _lines(null, OpeningLines.lodge);
    _hideBox();
    final skipper = Courier(x: -110, y: 70, carry: true);
    lodge.courier = skipper;
    await _fly(skipper, 60, 46, 1.6, _out);
    await _lines(OpeningLines.skipper, OpeningLines.skippersStory);
    _hideBox();
    _irisX = 240;
    _irisY = 140;
    _fly(skipper, 196, 104, 1.1, _in);
    await _wait(.5);
    if (_reduceMotion) {
      await _fadeTo(1, .8);
    } else {
      await _anim(.8, (k) => _iris = _lerp(400, 0, k), _in);
    }
  }

  Future<void> _window() async {
    final skipper = Courier(x: -110, y: 40, carry: true);
    final room = RoomScene(_stage!)..courier = skipper;
    _scene = room;
    _irisX = 240;
    _irisY = 160;
    if (_reduceMotion) {
      _iris = 400;
      _fade = 1;
      await _fadeTo(0, .8);
    } else {
      _fade = 0;
      _iris = 0;
      await _anim(.8, (k) => _iris = _lerp(0, 400, k), _out);
    }
    await _fly(skipper, 120, 30, 1.4, _out);
    final knock = OpeningLines.knock;
    await _lines(OpeningLines.skipper, knock.sublist(0, knock.length - 1));
    final pick = await _question(knock.last, OpeningLines.choices);
    await _say(OpeningLines.skipper, OpeningLines.replies[pick]);
    _hideBox();
    await _fly(skipper, 192, 116, 1.4);
    skipper.carry = false;
    room.egg = true;
    HapticFeedback.lightImpact();
    await _wait(.25);
    await _fly(skipper, 96, 26, 1.1);
    await _lines(OpeningLines.skipper, OpeningLines.setDown);
    _hideBox();
    await _fly(skipper, 560, -120, 1.4, _in);
    await _wait(.6);
    await _say(null, OpeningLines.newDay);
    _hideBox();
    await _fadeTo(1, 1.2);
  }

  Future<void> _titleCard() async {
    _scene = TitleScene(_stage!);
    _fade = 1;
    _iris = 400;
    _title = true;
    await _fadeTo(0, 1);
  }

  // Drawing.

  void _paintStage(Canvas c) {
    final dt = _dt;
    _dt = 0;
    fill(c, 0, 0, stageW, stageH, Colors.black);
    c.save();
    if (_shake > 0) {
      c.translate(
        ((_shakeRandom.nextDouble() - .5) * _shake * 2).roundToDouble(),
        ((_shakeRandom.nextDouble() - .5) * _shake * 2).roundToDouble(),
      );
    }
    _scene?.paint(c, dt);
    c.restore();
    if (_flash > 0) {
      fill(c, 0, 0, stageW, stageH, Color.fromRGBO(235, 240, 255, _flash));
    }
    if (_iris < 400) {
      c.drawPath(
        Path()
          ..fillType = PathFillType.evenOdd
          ..addRect(const Rect.fromLTWH(-8, -8, stageW + 16, stageH + 16))
          ..addOval(
            Rect.fromCircle(
              center: Offset(_irisX, _irisY),
              radius: math.max(0, _iris),
            ),
          ),
        Paint()..color = Colors.black,
      );
    }
    if (_fade > 0) {
      fill(c, 0, 0, stageW, stageH, Color.fromRGBO(0, 0, 0, _fade.clamp(0, 1)));
    }
  }

  static const _ink = Color(0xFF3A2433), _cream = Color(0xFFFBF1DC);
  static const _plum = Color(0xFF2C2238), _gold = Color(0xFFF3C64A);
  static const _rose = Color(0xFFE8637A);

  /// Room kept under the stage for the dialogue box.
  static const _boxRoom = 170.0;

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context);
    return Material(
      color: Colors.black,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _title ? _finish : _advance,
        child: LayoutBuilder(
          builder: (context, box) {
            final tall = box.maxHeight - pad.vertical;
            final w = math.min(
              math.min(box.maxWidth, 900.0),
              (tall - _boxRoom) * stageW / stageH,
            );
            final h = w * stageH / stageW;
            final left = (box.maxWidth - w) / 2;
            final top = pad.top + math.max(0, (tall - h - _boxRoom) / 2);
            return Stack(
              children: [
                Positioned(
                  left: left,
                  top: top,
                  width: w,
                  height: h,
                  child: _stageView(w, h),
                ),
                if (_boxShown && _typing != null)
                  Positioned(
                    left: left + 8,
                    top: top + h + 22,
                    width: w - 16,
                    child: _dialogBox(),
                  ),
                if (!_title)
                  Positioned(top: pad.top + 8, right: 12, child: _skipButton()),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _stageView(double w, double h) {
    final clock = _stage?.clock ?? 0;
    return ClipRect(
      child: Stack(
        children: [
          Positioned.fill(child: CustomPaint(painter: _StagePainter(this))),
          if (_narrating && _typing != null)
            Center(
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: w * .1),
                child: _typed(
                  _typing!,
                  const TextStyle(
                    color: _cream,
                    fontSize: 20,
                    height: 1.4,
                    fontWeight: FontWeight.w600,
                  ),
                  center: true,
                ),
              ),
            ),
          if (_title) ...[
            Align(
              alignment: const Alignment(0, -.35),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    OpeningLines.title,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: _cream,
                      fontSize: w * .095,
                      fontWeight: FontWeight.w800,
                      height: 1,
                      shadows: [
                        Shadow(
                          color: const Color(0xFFB8344C),
                          offset: Offset(0, w * .008),
                        ),
                        Shadow(
                          color: const Color(0xFF4A1F2C),
                          offset: Offset(0, w * .016),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(height: w * .025),
                  Text(
                    OpeningLines.subtitle,
                    style: TextStyle(
                      color: _gold,
                      fontSize: math.max(13, w * .035),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: h * .04,
              child: Opacity(
                opacity: _reduceMotion || (clock / .55).floor().isEven ? 1 : 0,
                child: const Text(
                  'Tap to start',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: _cream,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ],
          if (_options case final options?)
            Positioned(right: 8, bottom: 8, child: _choiceMenu(options)),
        ],
      ),
    );
  }

  /// [ty]'s typed part, the rest laid out unseen so the text never reflows.
  Widget _typed(_Typing ty, TextStyle style, {bool center = false}) =>
      Semantics(
        liveRegion: true,
        label: ty.text,
        excludeSemantics: true,
        child: Text.rich(
          TextSpan(
            children: [
              TextSpan(text: ty.text.substring(0, ty.shown)),
              TextSpan(
                text: ty.text.substring(ty.shown),
                style: const TextStyle(color: Colors.transparent),
              ),
            ],
          ),
          style: style,
          textAlign: center ? TextAlign.center : TextAlign.start,
        ),
      );

  Widget _dialogBox() {
    final ty = _typing!;
    final who = _speaker;
    final narration = who == null;
    final clock = _stage?.clock ?? 0;
    final waiting = ty.finished && _next != null;
    final talking = ty.talk && !ty.finished && (clock * 9).floor().isOdd;
    final bob = _reduceMotion || (clock / .35).floor().isEven ? 0.0 : 3.0;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          decoration: BoxDecoration(
            color: narration ? _plum : _cream,
            border: Border.all(color: _ink, width: 3),
            borderRadius: BorderRadius.circular(12),
            boxShadow: const [
              BoxShadow(color: Color(0x88000000), offset: Offset(0, 4)),
            ],
          ),
          child: Container(
            constraints: const BoxConstraints(minHeight: 104),
            margin: const EdgeInsets.all(1),
            padding: const EdgeInsets.fromLTRB(12, 14, 16, 18),
            decoration: BoxDecoration(
              border: Border.all(
                color: narration
                    ? const Color(0xFF4D3D63)
                    : const Color(0xFFECCB92),
                width: 2,
              ),
              borderRadius: BorderRadius.circular(9),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (!narration && _stage != null) ...[
                  Container(
                    width: 68,
                    height: 68,
                    decoration: BoxDecoration(
                      color: const Color(0xFFBFE3EE),
                      border: Border.all(color: _ink, width: 2),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: RawImage(
                      image: _stage!.art.portraits[talking ? 1 : 0],
                      fit: BoxFit.fill,
                      filterQuality: FilterQuality.none,
                    ),
                  ),
                  const SizedBox(width: 12),
                ],
                Expanded(
                  child: _typed(
                    ty,
                    TextStyle(
                      color: narration ? _cream : _ink,
                      fontSize: 17,
                      height: 1.35,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (who != null)
          Positioned(
            left: 14,
            top: -14,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: _ink,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                who,
                style: const TextStyle(
                  color: _cream,
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
        if (waiting)
          Positioned(
            right: 8,
            bottom: 2 - bob,
            child: Icon(
              Icons.arrow_drop_down,
              size: 28,
              color: narration ? _gold : _rose,
            ),
          ),
      ],
    );
  }

  Widget _choiceMenu(List<String> options) => Container(
    padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 6),
    decoration: BoxDecoration(
      color: _cream,
      border: Border.all(color: _ink, width: 3),
      borderRadius: BorderRadius.circular(10),
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (i, o) in options.indexed)
          Semantics(
            button: true,
            child: MouseRegion(
              onEnter: (_) => setState(() => _selected = i),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => _pick(i),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 44),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        width: 22,
                        child: i == _selected
                            ? const Icon(
                                Icons.play_arrow,
                                size: 18,
                                color: _rose,
                              )
                            : null,
                      ),
                      Padding(
                        padding: const EdgeInsets.only(right: 10),
                        child: Text(
                          o,
                          style: const TextStyle(
                            color: _ink,
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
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

  Widget _skipButton() => Semantics(
    container: true,
    button: true,
    excludeSemantics: true,
    label: IntroScreen.skipLabel,
    child: Material(
      color: _plum.withValues(alpha: .8),
      shape: const StadiumBorder(side: BorderSide(color: Color(0x55FBF1DC))),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: _finish,
        child: const Padding(
          padding: EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Text(
            'Skip ▸▸',
            style: TextStyle(
              color: _cream,
              fontSize: 14,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    ),
  );
}

class _StagePainter extends CustomPainter {
  _StagePainter(this.state);

  final _IntroScreenState state;

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..save()
      ..clipRect(Offset.zero & size)
      ..scale(size.width / stageW);
    state._paintStage(canvas);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}
