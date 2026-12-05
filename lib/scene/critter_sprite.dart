import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame/components.dart';

import '../world/critters.dart';
import '../world/plants.dart';
import '../world/terrarium_map.dart';
import '../world/wander.dart';
import 'depth.dart';
import 'light_pass.dart';
import 'lit_art.dart';
import 'scene_light.dart';
import 'terrarium_game.dart';

/// A critter's sheets facing one way: its sprite and its maps.
typedef CritterSheets = ({
  ui.Image albedo,
  ui.Image normal,
  ui.Image occlusion,
  ui.Image haze,
});

/// A critter living on the paths ([Wander]): resting on a node with its idle
/// loop, then walking or flying to another, in the depth-sorted band by the
/// row its feet are on (flying, the row of the ground under it: it's drawn
/// [lift] higher, but sorted, hazed and shadowed by that point).
///
/// It's lit like a plant ([LightPass] with the sprite ramps): it has a
/// sheet facing each way ([CritterLook.facing]), one frame per
/// [CritterPose]. Each frame has its own pass; only the one showing is lit,
/// where the critter is, and relit when the light changes, it moves, or it
/// walks forward or back a row into a new haze depth ([hazeDepth]).
///
/// It's drawn where [Wander] has it to the nearest *physical* pixel
/// ([physicalAt]), as the view slides when dragged: still crisp, but it
/// glides rather than hopping an art pixel at a time. Its shadow on the
/// ground is a [CritterShadow], which stays on the art's grid.
class CritterSprite extends PositionComponent
    with DepthSorted, HasGameReference<TerrariumGame> {
  CritterSprite({
    required this.critter,
    required this.map,
    required Map<Facing, CritterSheets> sheets,
    required ui.Image ramps,
    ui.FragmentProgram? program,
    math.Random? random,
  }) : wander = Wander(map: map, node: critter.node, random: random) {
    final type = critter.type;
    size = Vector2(type.size.width, type.size.height);
    for (final facing in Facing.values) {
      final (:albedo, :normal, :occlusion, :haze) = sheets[facing]!;
      for (final pose in CritterPose.values) {
        ui.Image frame(ui.Image sheet) =>
            _keep(_cut(sheet, type.frameLeft(pose), type.size));
        final hazeFrame = frame(haze);
        _haze.add(hazeFrame);
        _scaledFor.add(double.nan);
        passes.add(
          LightPass(
            albedo: frame(albedo),
            normal: frame(normal),
            ramps: ramps,
            occlusion: frame(occlusion),
            depth: hazeFrame,
            sprite: true,
            program: program,
          ),
        );
      }
    }
    _place();
  }

  final Critter critter;
  final TerrariumMap map;

  /// Where it is and what it's doing.
  final Wander wander;

  /// One light pass per frame: every [CritterPose] facing right, then every
  /// one facing left.
  final passes = <LightPass>[];
  final _haze = <ui.Image>[];
  final _scaledFor = <double>[];
  final _images = <ui.Image>[];

  ui.Image _keep(ui.Image image) {
    _images.add(image);
    return image;
  }

  /// What it's showing now.
  CritterPose get pose => wander.pose;

  Facing get facing => wander.facing;

  /// Where its feet are, in art pixels.
  ui.Offset get at => wander.at;

  int get _index => facing.index * CritterPose.values.length + pose.index;

  /// The light pass for what it's showing now.
  LightPass get pass => passes[_index];

  /// Physical pixels per art pixel (`PixelFit.scale`), once it's in the
  /// game.
  int _scale = 1;

  /// How high it is off the ground, in art pixels: 0 unless it's flying.
  double get lift => wander.lift;

  /// Where its feet are drawn: [at], raised by its [lift], to the nearest
  /// physical pixel (`PixelFit.scale` of them per art pixel).
  ui.Offset get physicalAt {
    final scale = _scale;
    return ui.Offset(
      (at.dx * scale).roundToDouble() / scale,
      ((at.dy - lift) * scale).roundToDouble() / scale,
    );
  }

  /// How many physical pixels its body lifts on the walk's passing frames
  /// (one set of legs lifted), so it bobs a little as it steps.
  static const bobPixels = 1;

  /// The walk's passing frames, drawn [bobPixels] higher.
  static const bobPoses = {CritterPose.walk1, CritterPose.walk3};

  /// Where its frame's top-left is drawn in the jar.
  ui.Offset get topLeft {
    final bob = bobPoses.contains(pose) ? bobPixels / _scale : 0.0;
    return physicalAt - critter.type.footFacing(facing) - ui.Offset(0, bob);
  }

  @override
  double get footY => at.dy;

  /// How far back it is for the haze (0..1): the depth map's value for the
  /// row it stands on (whole rows, so it's relit once a row).
  double get hazeDepth => SceneLight.depthOfRow(at.dy.roundToDouble());

  /// One frame of a sheet: [size] art pixels from [left].
  static ui.Image _cut(ui.Image sheet, double left, ui.Size size) {
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    canvas.drawImageRect(
      sheet,
      ui.Rect.fromLTWH(left, 0, size.width, size.height),
      ui.Offset.zero & size,
      TerrariumGame.crisp,
    );
    final picture = recorder.endRecording();
    final out = picture.toImageSync(size.width.toInt(), size.height.toInt());
    picture.dispose();
    return out;
  }

  void _place() {
    final tl = topLeft;
    position = Vector2(tl.dx, tl.dy);
    updateDepth();
  }

  /// Brings the showing frame's pass to where it is and lights it.
  void _light(double dt) {
    final i = _index;
    final p = passes[i];
    p.offset = topLeft;
    final depth = hazeDepth;
    ui.Image? old;
    if (_scaledFor[i] != depth) {
      if (!_scaledFor[i].isNaN) old = p.depth;
      p.depth = LightPass.scaled(_haze[i], depth);
      _scaledFor[i] = depth;
    }
    p.update(game, dt);
    old?.dispose();
  }

  @override
  void onLoad() {
    _scale = game.fit?.scale ?? 1;
    _place();
    _light(0);
  }

  @override
  void update(double dt) {
    _scale = game.fit?.scale ?? 1;
    wander
      ..reduceMotion = game.reduceMotion
      ..update(dt);
    _place();
    _light(dt);
  }

  @override
  void render(ui.Canvas canvas) =>
      canvas.drawImage(pass.image, ui.Offset.zero, TerrariumGame.crisp);

  @override
  void onRemove() {
    for (var i = 0; i < passes.length; i++) {
      if (!_scaledFor[i].isNaN) passes[i].depth.dispose();
      passes[i].dispose();
    }
    for (final image in _images) {
      image.dispose();
    }
    super.onRemove();
  }
}

/// A critter's shadow on the ground ([CritterType.shadow]), which moves
/// with it: a small patch of the jar's art around its feet, lit by the
/// same light shader and maps as the art ([LitArt]), with the shadow
/// added to its contact shadows, so the ground under it steps darker
/// along its own ramps, on the palette. Only the pixels the shadow
/// touches are drawn, just behind the critter in the depth-sorted band
/// (so a hill in front still covers it). Flying, it stays on the ground
/// under the critter, smaller and fainter the higher it is
/// ([FootShadow.raised], by whole art pixels of [CritterSprite.lift]).
class CritterShadow extends PositionComponent
    with DepthSorted, HasGameReference<TerrariumGame> {
  CritterShadow({required this.critter, required this.art, this._program});

  final CritterSprite critter;

  /// The art and its maps, lit as the jar is.
  final LitArt art;
  final ui.FragmentProgram? _program;

  LightPass? _pass;
  ui.Offset? _builtAt;
  double? _builtLift;

  /// How high the critter is, to the art pixel: the shadow's built for it.
  double get lift => critter.lift.roundToDouble();

  /// Its shadow now: the critter's, raised by its [lift].
  FootShadow get shadow => critter.critter.type.shadow.raised(lift);

  /// The hill its shadow falls on while the critter flies over it: the
  /// front-most one whose outline holds the ground under the critter
  /// ([TerrariumMap.standingOn]), in front of it, when the critter's drawn
  /// clear above that hill's top. Its shadow then lands on the hill's face
  /// rather than hiding behind it. Null otherwise: walking, or low behind a
  /// hill, the hill covers the shadow along with the critter.
  Occluder? get onHill {
    final lift = critter.lift;
    if (lift <= 0) return null;
    final at = critter.at;
    final hill = critter.map.standingOn(at);
    if (hill == null || hill.baseY <= at.dy) return null;
    final top = hill.topAt(at.dx);
    if (top == null || at.dy - lift > top) return null;
    return hill;
  }

  /// Just behind the critter; on a hill it flies clear over ([onHill]),
  /// just in front of that hill (and behind anything growing on it).
  @override
  double get footY {
    final hill = onHill;
    return hill != null ? hill.baseY + 1 / 16 : critter.footY - 1 / 16;
  }

  /// The art pixels the shadow covers with the critter's feet at [at].
  static ui.Rect areaAt(FootShadow shadow, ui.Offset at) {
    final b = shadow.boundsAt(at);
    return ui.Rect.fromLTRB(
      b.left.floorToDouble(),
      b.top.floorToDouble(),
      b.right.ceilToDouble(),
      b.bottom.ceilToDouble(),
    );
  }

  /// The lit patch (for tests).
  LightPass? get pass => _pass;

  /// Where the critter's feet are, to the art pixel: the shadow stays on
  /// the art's grid, since it's the art's own pixels darkened.
  ui.Offset get feet =>
      ui.Offset(critter.at.dx.roundToDouble(), critter.at.dy.roundToDouble());

  void _build() {
    final at = feet;
    _builtAt = at;
    _builtLift = lift;
    final area = areaAt(shadow, at);
    final size = area.size;
    // The shadow, as an oval: steps * (1 - r²), over the shader's shade
    // steps (`FootShadow.stepsAt`), sampled at pixel middles.
    ui.Shader oval() {
      final s = shadow.steps / SceneLight.sunset.shadeSteps;
      ui.Color gray(double t) {
        final g = (255 * s * (1 - t * t)).round().clamp(0, 255);
        return ui.Color.fromARGB(255, g, g, g);
      }

      const stops = [0.0, 0.25, 0.5, 0.7, 0.85, 1.0];
      return ui.Gradient.radial(ui.Offset.zero, shadow.halfWidth, [
        for (final t in stops) gray(t),
      ], stops);
    }

    final middle = at + shadow.offset - area.topLeft;
    final squash = shadow.halfHeight / shadow.halfWidth;
    ui.Image draw(void Function(ui.Canvas) paint) {
      final recorder = ui.PictureRecorder();
      paint(ui.Canvas(recorder));
      final picture = recorder.endRecording();
      final out = picture.toImageSync(size.width.toInt(), size.height.toInt());
      picture.dispose();
      return out;
    }

    final crisp = ui.Paint()
      ..filterQuality = ui.FilterQuality.none
      ..isAntiAlias = false;
    void crop(ui.Canvas c, ui.Image image) =>
        c.drawImageRect(image, area, ui.Offset.zero & size, crisp);
    final ovalRect = ui.Rect.fromCenter(
      center: middle,
      width: shadow.halfWidth * 2,
      height: shadow.halfHeight * 2,
    );

    // The art, only where the shadow falls.
    final albedo = draw((c) {
      c.clipPath(ui.Path()..addOval(ovalRect), doAntiAlias: false);
      crop(c, art.albedo);
    });
    // Its contact shadows, with the shadow added (the darker of the two).
    final occlusion = draw((c) {
      crop(c, art.occlusion);
      c
        ..save()
        ..translate(middle.dx, middle.dy)
        ..scale(1, squash)
        ..drawCircle(
          ui.Offset.zero,
          shadow.halfWidth,
          ui.Paint()
            ..isAntiAlias = false
            ..shader = oval()
            ..blendMode = ui.BlendMode.lighten,
        )
        ..restore();
    });
    final normal = draw((c) => crop(c, art.normal));
    final depth = draw((c) => crop(c, art.depth));

    _dispose();
    _pass = LightPass(
      albedo: albedo,
      normal: normal,
      ramps: art.ramps,
      occlusion: occlusion,
      depth: depth,
      offset: area.topLeft,
      program: _program,
    );
    position = Vector2(area.left, area.top);
    this.size = Vector2(size.width, size.height);
  }

  void _dispose() {
    final p = _pass;
    if (p == null) return;
    for (final image in [p.albedo, p.normal, p.occlusion, p.depth]) {
      image.dispose();
    }
    p.dispose();
    _pass = null;
  }

  @override
  void onLoad() => update(0);

  @override
  void update(double dt) {
    if (feet != _builtAt || lift != _builtLift) _build();
    updateDepth();
    _pass!.update(game, dt);
  }

  @override
  void render(ui.Canvas canvas) {
    final p = _pass;
    if (p == null || !p.hasShader) return;
    canvas.drawImage(p.image, ui.Offset.zero, TerrariumGame.crisp);
  }

  @override
  void onRemove() {
    _dispose();
    super.onRemove();
  }
}
