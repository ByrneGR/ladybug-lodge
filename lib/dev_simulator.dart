import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Asks iOS (`ios/Runner/AppDelegate.swift`) whether this is a debug build
/// running in the Simulator. Always false in a release build, off iOS, or if
/// the question can't be answered. (Dart's `Platform.environment` is empty
/// on iOS, so it can't tell.)
Future<bool> isDebugInIosSimulator() async {
  if (!kDebugMode || defaultTargetPlatform != TargetPlatform.iOS) return false;
  try {
    return await devChannel.invokeMethod<bool>('isSimulator') ?? false;
  } on Object {
    return false;
  }
}

@visibleForTesting
const devChannel = MethodChannel('little_critters/dev');
