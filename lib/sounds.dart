import 'dart:async';
import 'dart:math' as math;

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';

/// The jar's little sound effects (`assets/sounds/`, synthesized by
/// `art/pipeline/build_sounds.py`): quiet, mixed with whatever else the
/// phone is playing, and silent with the ringer switch off (iOS). Each is
/// a pool of players loaded once, so a sound starts at once. Off in tests
/// ([enabled]); a sound that can't play is just skipped.
class Sounds {
  Sounds._();

  /// The one set of sounds.
  static final instance = Sounds._();

  /// Whether sounds play at all (tests turn them off).
  static bool enabled = true;

  /// The mister's squeezes, a few takes of it so a run never repeats.
  static const mistTakes = 4;

  final _mist = <AudioPool>[];
  AudioPool? _shimmer;
  final _drops = <AudioPool>[];

  /// The plinks of a plant's mist zones filling, each a step higher.
  static const dropTakes = 4;
  Future<void>? _loading;
  final _random = math.Random();
  int _lastTake = -1;

  /// Loads the pools, once. Safe to call again.
  Future<void> load() => _loading ??= _load();

  Future<void> _load() async {
    if (!enabled) return;
    try {
      // iOS: ambient, so the ringer switch silences it and the player's
      // music keeps playing; Android: game sounds, taking no focus.
      await AudioPlayer.global.setAudioContext(
        AudioContext(
          iOS: AudioContextIOS(
            category: AVAudioSessionCategory.ambient,
            options: const {AVAudioSessionOptions.mixWithOthers},
          ),
          android: const AudioContextAndroid(
            contentType: AndroidContentType.sonification,
            usageType: AndroidUsageType.game,
            audioFocus: AndroidAudioFocus.none,
          ),
        ),
      );
      for (var i = 0; i < mistTakes; i++) {
        _mist.add(
          await AudioPool.createFromAsset(
            path: 'sounds/mist_$i.wav',
            maxPlayers: 3,
          ),
        );
      }
      _shimmer = await AudioPool.createFromAsset(
        path: 'sounds/mist_shimmer.wav',
        maxPlayers: 3,
      );
      for (var i = 0; i < dropTakes; i++) {
        _drops.add(
          await AudioPool.createFromAsset(
            path: 'sounds/mist_drop_$i.wav',
            maxPlayers: 2,
          ),
        );
      }
    } catch (e) {
      debugPrint('[sounds] not loaded: $e');
    }
  }

  /// A squeeze of the mister: a soft "psst", a different take from the
  /// last, a little quieter or louder.
  void mist() {
    if (!enabled || _mist.isEmpty) return;
    var take = _random.nextInt(_mist.length);
    if (take == _lastTake) take = (take + 1) % _mist.length;
    _lastTake = take;
    _play(_mist[take], 0.75 + _random.nextDouble() * 0.25);
  }

  /// A plant misted: a soft glassy sparkle, at [volume] (louder down a
  /// dew chain).
  void shimmer({double volume = 0.8}) {
    final s = _shimmer;
    if (!enabled || s == null) return;
    _play(s, volume.clamp(0.0, 1.0));
  }

  /// A drop of mist filling: a watery plink, [step] steps up the scale
  /// (the last step for any past it).
  void drop(int step) {
    if (!enabled || _drops.isEmpty) return;
    _play(_drops[step.clamp(0, _drops.length - 1)], 0.8);
  }

  AudioPlayer? _song;

  /// The boombox's music: [asset] (under `assets/`), looped, at [volume],
  /// from the start; whatever was playing stops. Mixed in as the sounds
  /// are, so the player's own music keeps playing over it.
  Future<void> playSong(String asset, {double volume = 0.7}) async {
    if (!enabled) return;
    await load();
    try {
      final player = _song ??= AudioPlayer(playerId: 'boombox');
      await player.stop();
      await player.setReleaseMode(ReleaseMode.loop);
      await player.setVolume(volume);
      await player.play(AssetSource(asset));
    } catch (e) {
      debugPrint('[sounds] song not played: $e');
    }
  }

  /// The boombox's music stops.
  Future<void> stopSong() async {
    final player = _song;
    if (!enabled || player == null) return;
    try {
      await player.stop();
    } catch (e) {
      debugPrint('[sounds] song not stopped: $e');
    }
  }

  void _play(AudioPool pool, double volume) {
    unawaited(
      pool
          .start(volume: volume)
          .then<void>(
            (_) {},
            onError: (Object e) {
              debugPrint('[sounds] not played: $e');
            },
          ),
    );
  }
}
