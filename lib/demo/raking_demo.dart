import 'dart:math' as math;

import 'package:flutter/animation.dart';

import '../art/terrarium_art.dart';
import '../bullseye_banner.dart';
import '../content/content.dart';
import '../scene/debris_sprite.dart';
import '../scene/layers/rope_basket.dart';
import '../scene/terrarium_game.dart';
import '../scene/window_days.dart';
import '../terrarium_screen.dart' show JarTool;
import '../world/litter.dart';
import '../world/plants.dart';
import '../world/rake.dart';
import 'demo.dart';

/// How to rake: every leaf into one pile behind the line, the pile pulled
/// past it, then flung out the window into the basket for a bullseye.
const rakingDemo = Demo(
  title: 'Raking leaves',
  tool: JarTool.rake,
  jar: rakingJar,
  play: playRaking,
);

/// Where the leaves are brought together: the middle terrace, behind the
/// line, so pulling the pile past it shows.
const rakingPileAt = Offset(175, 376);

/// How far past the line the pile is pulled.
const _past = 46.0;

/// The practice jar: a few leaves about the middle terrace on a clear day.
TerrariumGame rakingJar(ContentRegistry content) {
  final now = DateTime.now();
  return TerrariumGame(
    content: content,
    plants: const [
      Plant('fern', plot: 'r2c1', stage: 4),
      Plant('fern', plot: 'r8c4', stage: 4),
    ],
    litter: LitterState(
      pieces: const [
        (kind: 'leaf', at: Offset(268, 340), look: 0, flip: false),
        (kind: 'twig', at: Offset(84, 344), look: 1, flip: false),
        (kind: 'leaf', at: Offset(74, 384), look: 1, flip: true),
        (kind: 'frond', at: Offset(282, 380), look: 0, flip: false),
      ],
      next: now.add(const Duration(days: 1)),
    ),
    dayRun: DayRun(first: 0, from: now),
  );
}

/// The finger's raking. Each stroke is worked out from where the leaves
/// lie by then, so it holds whatever the frame rate.
Future<void> playRaking(DemoStage stage) async {
  final game = stage.game;
  final litter = game.litter;
  stage.touch = (
    down: game.rakeStart,
    move: (at) => game.rakeMove(at),
    up: game.rakeEnd,
  );
  var swept = false;
  game
    ..onPileSwept = (() => swept = true)
    ..onBasketHit = () {
      final window = RopeBasket.opening;
      final at = Offset(window.center.dx, window.bottom + 34);
      stage.show(
        (done) => BullseyeBanner(
          at: game.fit!.toScreen(at),
          dew: null,
          level: null,
          onDone: done,
        ),
      );
    };

  stage.say('Tap Rake to take it out');
  await stage.wait(0.6);
  await stage.tapTool(JarTool.rake, game.startRaking);

  stage.say('Drag each leaf into one pile');
  for (var tries = 0; litter.pile == null && tries < 12; tries++) {
    final loose = [
      for (final d in litter.pieces)
        if ((d.at - rakingPileAt).distance > Litter.pileReach / 2) d.at,
    ];
    if (loose.isEmpty) break;
    final (from, to) = pullStroke(loose.first, rakingPileAt);
    await stage.drag(from, to);
  }

  // With Reduce Motion there's no line and no basket: a pile's ready
  // wherever it lies.
  if (!game.reduceMotion) {
    await stage.wait(0.5);
    stage.say('Pull the pile down past the line');
    await stage.wait(0.7);
    for (var tries = 0; litter.ready == null && tries < 4; tries++) {
      final mid = Litter.pileMiddle(litter.pieces);
      final (from, to) = pullStroke(
        mid,
        Offset(mid.dx, Litter.frontLine + _past),
        behind: 14,
      );
      await stage.drag(from, to);
      await stage.wait(0.2);
    }
    stage.say('It glows gold, and here comes the basket!');
    await stage.wait(1.2);
    await stage.until(() => game.basket.catching);
    await stage.wait(0.8);
  }

  stage.say('Now fling it up, out the window!');
  final mid = Litter.pileMiddle(litter.pieces);
  await stage.glideTo(mid + const Offset(0, _runUp));
  await stage.wait(0.5);
  // Lined up through the pile, so the rake's head meets it however far
  // aside the basket is, then aimed afresh as it sets off.
  Offset aim() =>
      game.reduceMotion ? const Offset(0, -1) : aimAt(mid, game.basket);
  final start = mid - aim() * _runUp;
  await stage.glideTo(start);
  await stage.down();
  await stage.pullTo(
    start + aim() * _flingReach,
    seconds: _flingFor,
    curve: Curves.linear,
  );
  await stage.lift();
  game.stopRaking();
  stage
    ..putAway()
    ..leave();
  await stage.until(() => swept, atMost: 1);
  // The catch, the fireworks and a breath.
  if (!game.reduceMotion) await stage.wait(3.6);
  stage.say('Your turn!');
}

/// A stroke that pulls what lies at [at] to [to]: the finger touches down
/// so the rake's head is [behind] it, and ends where what it holds, in
/// front of its head, is at [to].
(Offset, Offset) pullStroke(Offset at, Offset to, {double behind = 7}) {
  final way = Rake.wayOf(Rake.directionOf(to - at));
  return (at + way * (Rake.lift - behind), to + way * (Rake.lift - Rake.front));
}

/// The fling: how far below the pile the finger touches down, how far it
/// goes and in how long, straight at the basket.
const _runUp = 40.0, _flingReach = 95.0, _flingFor = 0.42;

/// The way to fling a pile at [mid] so it meets the basket, which swings
/// on meanwhile: led by how long the fling and the flight take.
Offset aimAt(Offset mid, RopeBasket basket) {
  // The rake's head reaches the pile this far into the finger's stroke.
  const toPile = (_runUp + Rake.lift - Litter.pileReach) / _flingReach;
  final target = basket.mouthIn(_flingFor * toPile + _flightTo(mid, basket));
  // It hops as it's flung, so it crosses the sill sooner, and less far
  // aside, than its way alone would take it.
  final up = mid.dy - target.dy;
  final hop = DebrisSprite.sweepPop * _flightTo(mid, basket);
  final d = Offset((target.dx - mid.dx) / math.max(1, up - hop), -1);
  return d / d.distance;
}

/// How long a pile flung from [mid] flies till it's by the basket's mouth.
double _flightTo(Offset mid, RopeBasket basket) {
  final sill = TerrariumArt.windowPanes.first.bottom;
  var t = 0.0;
  while (t < 2 && DebrisSprite.sweptAt(mid, const Offset(0, -1), t).dy > sill) {
    t += 1 / 120;
  }
  return t + 0.08;
}
