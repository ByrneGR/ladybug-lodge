import 'dart:async';
import 'dart:collection';
import 'dart:ui' show FramePhase, FrameTiming;

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import 'scene/offscreen.dart';

/// One frame's cost, in milliseconds: the UI thread (the game's update and
/// building the frame) and the raster thread (drawing it on the GPU).
typedef FrameSample = ({double ui, double raster, int vsyncMicros});

/// Frame times over a window of frames ([FrameStats.of]).
class FrameStats {
  const FrameStats({
    required this.frames,
    required this.fps,
    required this.uiAvg,
    required this.uiP95,
    required this.rasterAvg,
    required this.rasterP95,
    required this.worst,
    required this.over8,
    required this.over16,
    this.renders,
  });

  /// Summarizes [samples], oldest first (at least two).
  factory FrameStats.of(List<FrameSample> samples) {
    assert(samples.length >= 2);
    final ui = [for (final s in samples) s.ui]..sort();
    final raster = [for (final s in samples) s.raster]..sort();
    double avg(List<double> v) => v.reduce((a, b) => a + b) / v.length;
    double p95(List<double> v) => v[((v.length - 1) * 0.95).round()];
    final span = samples.last.vsyncMicros - samples.first.vsyncMicros;
    var over8 = 0, over16 = 0;
    var worst = 0.0;
    for (final s in samples) {
      final cost = s.ui > s.raster ? s.ui : s.raster;
      if (cost > 1000 / 120) over8++;
      if (cost > 1000 / 60) over16++;
      if (cost > worst) worst = cost;
    }
    return FrameStats(
      frames: samples.length,
      fps: span > 0 ? (samples.length - 1) * 1e6 / span : 0,
      uiAvg: avg(ui),
      uiP95: p95(ui),
      rasterAvg: avg(raster),
      rasterP95: p95(raster),
      worst: worst,
      over8: over8,
      over16: over16,
    );
  }

  final int frames;

  /// Frames drawn a second (from their vsync times).
  final double fps;
  final double uiAvg, uiP95, rasterAvg, rasterP95;

  /// The slowest frame's slower thread, in milliseconds.
  final double worst;

  /// Frames whose slower thread missed 120 Hz's budget (8.3 ms), and 60
  /// Hz's (16.7 ms).
  final int over8, over16;

  /// Images rendered off screen per frame ([Offscreen]), if counted.
  final double? renders;

  FrameStats withRenders(double perFrame) => FrameStats(
    frames: frames,
    fps: fps,
    uiAvg: uiAvg,
    uiP95: uiP95,
    rasterAvg: rasterAvg,
    rasterP95: rasterP95,
    worst: worst,
    over8: over8,
    over16: over16,
    renders: perFrame,
  );

  /// One line, for the overlay and the log.
  String line(String label) =>
      '$label  ${fps.toStringAsFixed(1)} fps  '
      'ui ${uiAvg.toStringAsFixed(1)}/${uiP95.toStringAsFixed(1)}  '
      'raster ${rasterAvg.toStringAsFixed(1)}/${rasterP95.toStringAsFixed(1)}  '
      'worst ${worst.toStringAsFixed(1)} ms  '
      'slow $over8@120 $over16@60 of $frames'
      '${renders == null ? '' : '  offscreen ${renders!.toStringAsFixed(1)}/frame'}';
}

/// Debug: the last couple of seconds' frame times over the scene, also
/// printed to the log (`flutter run --profile` shows it) every
/// [logEvery], labelled with [label].
class FrameStatsOverlay extends StatefulWidget {
  const FrameStatsOverlay({super.key, required this.label});

  final String label;

  /// How many frames the stats cover.
  static const window = 240;
  static const logEvery = Duration(seconds: 2);

  @override
  State<FrameStatsOverlay> createState() => _FrameStatsOverlayState();
}

class _FrameStatsOverlayState extends State<FrameStatsOverlay> {
  final _samples = Queue<FrameSample>();
  Timer? _timer;
  FrameStats? _stats;
  int _framesSinceReport = 0;
  int _countAtReport = Offscreen.count;

  @override
  void initState() {
    super.initState();
    SchedulerBinding.instance.addTimingsCallback(_onTimings);
    _timer = Timer.periodic(FrameStatsOverlay.logEvery, (_) => _report());
  }

  @override
  void didUpdateWidget(FrameStatsOverlay old) {
    super.didUpdateWidget(old);
    // A new scene: start counting again.
    if (old.label != widget.label) {
      _samples.clear();
      _framesSinceReport = 0;
      _countAtReport = Offscreen.count;
    }
  }

  void _onTimings(List<FrameTiming> timings) {
    _framesSinceReport += timings.length;
    for (final t in timings) {
      _samples.add((
        ui: t.buildDuration.inMicroseconds / 1000,
        raster: t.rasterDuration.inMicroseconds / 1000,
        vsyncMicros: t.timestampInMicroseconds(FramePhase.vsyncStart),
      ));
    }
    while (_samples.length > FrameStatsOverlay.window) {
      _samples.removeFirst();
    }
  }

  void _report() {
    if (_samples.length < 2) return;
    var stats = FrameStats.of(_samples.toList());
    if (_framesSinceReport > 0) {
      stats = stats.withRenders(
        (Offscreen.count - _countAtReport) / _framesSinceReport,
      );
    }
    _framesSinceReport = 0;
    _countAtReport = Offscreen.count;
    debugPrint('[frames] ${stats.line(widget.label)}');
    if (mounted) setState(() => _stats = stats);
  }

  @override
  void dispose() {
    _timer?.cancel();
    SchedulerBinding.instance.removeTimingsCallback(_onTimings);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final stats = _stats;
    return IgnorePointer(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
        color: Colors.black.withValues(alpha: 0.55),
        child: Text(
          stats == null
              ? '${widget.label}  measuring…'
              : stats.line(widget.label),
          style: const TextStyle(
            color: Colors.white,
            fontSize: 10,
            fontFeatures: [FontFeature.tabularFigures()],
          ),
        ),
      ),
    );
  }
}
