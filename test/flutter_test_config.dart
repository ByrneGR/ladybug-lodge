import 'dart:async';

import 'package:little_critters/intro/intro_screen.dart';
import 'package:little_critters/level_badge.dart';
import 'package:little_critters/scene/terrarium_game.dart';
import 'package:little_critters/scene/window_days.dart';
import 'package:little_critters/sounds.dart';
import 'package:little_critters/welcome_back_card.dart';
import 'package:little_critters/world/greeting.dart';

/// Runs before every test file. Most tests step the scene for what it does,
/// not how it's lit, so they skip the per-frame relight; a file that checks
/// the light turns it back on with [lightEveryFrame].
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  TerrariumGame.relightEachFrame = false;
  Sounds.enabled = false;
  IntroScreen.enabled = false;
  WindowDays.enabled = false;
  LevelBadge.shimmers = false;
  WelcomeBackCard.enabled = false;
  Greeting.enabled = false;
  await testMain();
}

/// For a file whose tests check the light: relight every frame, as the app
/// does.
void lightEveryFrame() => TerrariumGame.relightEachFrame = true;
