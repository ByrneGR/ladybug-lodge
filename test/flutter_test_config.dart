import 'dart:async';

import 'package:flame/cache.dart';
import 'package:flame/flame.dart';

import 'package:little_critters/intro/intro_screen.dart';
import 'package:little_critters/level_badge.dart';
import 'package:little_critters/scene/terrarium_game.dart';
import 'package:little_critters/scene/window_days.dart';
import 'package:little_critters/sounds.dart';
import 'package:little_critters/welcome_back_card.dart';
import 'package:little_critters/world/greeting.dart';
import 'package:little_critters/world/shelf.dart';

/// Runs before every test file. Most tests step the scene for what it does,
/// not how it's lit, so they skip the per-frame relight; a file that checks
/// the light turns it back on with [lightEveryFrame].
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  resetTestSwitches();
  await testMain();
}

/// Sets every switch tests set as a file starts: the relight, sounds, the
/// intro, the window's days, the badge's shimmer, the welcome-back card and
/// greetings off, and nectar shelved. A file may flip one as its `main`
/// starts ([lightEveryFrame], `unshelveNectar`); `tool/test.dart`, which runs
/// many files in one test run, resets them before each file's `main` and
/// puts back what that file set before its tests ([startTestFile]).
void resetTestSwitches() => TestSwitches.defaults.apply();

/// For a file whose tests check the light: relight every frame, as the app
/// does.
void lightEveryFrame() => TerrariumGame.relightEachFrame = true;

/// What `tool/test.dart` runs before each file's tests, in a test run of
/// many: puts back the switches the file's `main` set ([set]) and gives the
/// file fresh Flame image and asset caches. A game keeps the cache it was
/// made with, and a widget test's games can go on loading after it ends
/// (begun on its fake clock), leaving loads in their cache that never
/// finish; sharing it, the next file's games would wait on them forever.
void startTestFile(TestSwitches set) {
  set.apply();
  Flame.images = Images();
  Flame.assets = AssetsCache();
}

/// The switches tests set, as they are.
class TestSwitches {
  const TestSwitches({
    required this.relight,
    required this.sounds,
    required this.intro,
    required this.windowDays,
    required this.shimmers,
    required this.welcomeBack,
    required this.greeting,
    required this.nectarShelved,
  });

  TestSwitches.now()
    : relight = TerrariumGame.relightEachFrame,
      sounds = Sounds.enabled,
      intro = IntroScreen.enabled,
      windowDays = WindowDays.enabled,
      shimmers = LevelBadge.shimmers,
      welcomeBack = WelcomeBackCard.enabled,
      greeting = Greeting.enabled,
      nectarShelved = Shelf.nectar;

  static const defaults = TestSwitches(
    relight: false,
    sounds: false,
    intro: false,
    windowDays: false,
    shimmers: false,
    welcomeBack: false,
    greeting: false,
    nectarShelved: true,
  );

  final bool relight;
  final bool sounds;
  final bool intro;
  final bool windowDays;
  final bool shimmers;
  final bool welcomeBack;
  final bool greeting;
  final bool nectarShelved;

  void apply() {
    TerrariumGame.relightEachFrame = relight;
    Sounds.enabled = sounds;
    IntroScreen.enabled = intro;
    WindowDays.enabled = windowDays;
    LevelBadge.shimmers = shimmers;
    WelcomeBackCard.enabled = welcomeBack;
    Greeting.enabled = greeting;
    Shelf.nectar = nectarShelved;
  }
}
