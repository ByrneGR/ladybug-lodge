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

  /// The trampoline's: a landing's boing, a good press's bell (a step
  /// higher each in a row, [hitTakes] of them), a trick's run and a miss.
  static const hitTakes = 12;
  AudioPool? _boing, _trick, _miss;
  final _hits = <AudioPool>[];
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
      _boing = await AudioPool.createFromAsset(
        path: 'sounds/bounce_boing.wav',
        maxPlayers: 2,
      );
      for (var i = 0; i < hitTakes; i++) {
        _hits.add(
          await AudioPool.createFromAsset(
            path: 'sounds/bounce_hit_$i.wav',
            maxPlayers: 2,
          ),
        );
      }
      _trick = await AudioPool.createFromAsset(
        path: 'sounds/bounce_trick.wav',
        maxPlayers: 2,
      );
      _miss = await AudioPool.createFromAsset(
        path: 'sounds/bounce_miss.wav',
        maxPlayers: 2,
      );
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

  /// A bug landing on the trampoline's leaf, its beat: a soft boing.
  void boing() {
    final s = _boing;
    if (!enabled || s == null) return;
    _play(s, 0.6);
  }

  /// A good press of one of the trampoline's buttons, the [streak]th in a
  /// row (from 1): a bell a step up the scale each, so a streak climbs,
  /// with a sparkle over it if it was [perfect].
  void bounceHit(int streak, {bool perfect = false}) {
    if (!enabled || _hits.isEmpty) return;
    _play(_hits[(streak - 1) % _hits.length], 0.8);
    if (perfect) shimmer(volume: 0.45);
  }

  /// A trick earned on the trampoline, or its finale landed: a run up.
  void bounceTrick() {
    final s = _trick;
    if (!enabled || s == null) return;
    _play(s, 0.85);
  }

  /// A miss on the trampoline: a soft bonk.
  void bounceMiss() {
    final s = _miss;
    if (!enabled || s == null) return;
    _play(s, 0.7);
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

  AudioPlayer? _bounceSong;

  /// The trampoline's song (`sounds/bounce_song.wav`), looped from its
  /// start, on a player of its own. Its tempo is the bounce's: two beats
  /// to a landing, so started on a landing its kick stays on them.
  Future<void> playBounceSong({double volume = 0.55}) async {
    if (!enabled) return;
    await load();
    try {
      final player = _bounceSong ??= AudioPlayer(playerId: 'bounce');
      await player.stop();
      await player.setReleaseMode(ReleaseMode.loop);
      await player.setVolume(volume);
      await player.play(AssetSource('sounds/bounce_song.wav'));
      _bounceSongRate = 1;
      await player.setPlaybackRate(1);
    } catch (e) {
      debugPrint('[sounds] bounce song not played: $e');
    }
  }

  /// The trampoline's song plays [rate] times as fast, to keep up with
  /// the bounce as it quickens (`Bounce.tempo`).
  Future<void> bounceSongRate(double rate) async {
    final player = _bounceSong;
    if (!enabled || player == null || rate == _bounceSongRate) return;
    _bounceSongRate = rate;
    try {
      await player.setPlaybackRate(rate);
    } catch (e) {
      debugPrint('[sounds] bounce song not sped up: $e');
    }
  }

  double _bounceSongRate = 1;

  /// The trampoline's song stops.
  Future<void> stopBounceSong() async {
    final player = _bounceSong;
    if (!enabled || player == null) return;
    try {
      await player.stop();
    } catch (e) {
      debugPrint('[sounds] bounce song not stopped: $e');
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
