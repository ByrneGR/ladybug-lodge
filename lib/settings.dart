import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'save/save_store.dart';

/// Player and developer settings, saved under `settings`.
class Settings {
  const Settings({
    this.showMap = false,
    this.playRate = 1,
    this.awayHinted = false,
    this.toolsShown,
    this.introSeen = false,
    this.firstSproutSeen = false,
  });

  factory Settings.fromJson(Map<String, Object?> json) => Settings(
    showMap: json['showMap'] == true,
    playRate: switch (json['playRate']) {
      final num r when playRates.contains(r) => r.toDouble(),
      _ => 1,
    },
    awayHinted: json['awayHinted'] == true,
    toolsShown: switch (json['toolsShown']) {
      final List list => {
        for (final t in list)
          if (t is String) t,
      },
      _ => null,
    },
    introSeen: json['introSeen'] == true,
    firstSproutSeen: json['firstSproutSeen'] == true,
  );

  /// Debug: draw the walk paths, planting spots and hill fronts.
  final bool showMap;

  /// Debug, for tuning: how fast the garden's clock runs while the jar is
  /// open (`TerrariumGame.playRate`), one of [playRates].
  final double playRate;

  /// Whether the player has been told the jar grows while they're away
  /// (once, as the first session settles).
  final bool awayHinted;

  /// The tool bar's tools that have come up so far, by name: a first jar
  /// shows only Plant, and each tool joins it the first time it has
  /// something to do (`docs/onboarding-plan.md`), staying from then on.
  /// Null for a save from before: every tool shows.
  final Set<String>? toolsShown;

  /// Whether the opening cinematic has played through or been skipped
  /// (`IntroScreen`), so it plays only once.
  final bool introSeen;

  /// Whether the player's first sprout ever has been watched up close
  /// (`TerrariumGame.zoomOnFirstSprout`), so the zoom plays only once.
  final bool firstSproutSeen;

  /// The play rates the debug button steps through.
  static const playRates = [1.0, 2.0, 4.0, 6.0, 10.0];

  Map<String, Object?> toJson() => {
    'showMap': showMap,
    'playRate': playRate,
    if (awayHinted) 'awayHinted': true,
    if (toolsShown case final t?) 'toolsShown': [...t],
    if (introSeen) 'introSeen': true,
    if (firstSproutSeen) 'firstSproutSeen': true,
  };

  Settings copyWith({
    bool? showMap,
    double? playRate,
    bool? awayHinted,
    Set<String>? toolsShown,
    bool? introSeen,
    bool? firstSproutSeen,
  }) => Settings(
    showMap: showMap ?? this.showMap,
    playRate: playRate ?? this.playRate,
    awayHinted: awayHinted ?? this.awayHinted,
    toolsShown: toolsShown ?? this.toolsShown,
    introSeen: introSeen ?? this.introSeen,
    firstSproutSeen: firstSproutSeen ?? this.firstSproutSeen,
  );
}

final settingsProvider = NotifierProvider<SettingsNotifier, Settings>(
  SettingsNotifier.new,
);

class SettingsNotifier extends Notifier<Settings> {
  static const section = 'settings';

  @override
  Settings build() =>
      Settings.fromJson(ref.read(saveStoreProvider).read(section));

  void toggleMap() => _set(state.copyWith(showMap: !state.showMap));

  /// The away hint has been shown ([Settings.awayHinted]).
  void awayHinted() => _set(state.copyWith(awayHinted: true));

  /// The opening has played or been skipped ([Settings.introSeen]).
  void introSeen() => _set(state.copyWith(introSeen: true));

  /// The first sprout's zoom has played ([Settings.firstSproutSeen]).
  void firstSproutSeen() => _set(state.copyWith(firstSproutSeen: true));

  /// [tools] have come up on the tool bar ([Settings.toolsShown]).
  void showTools(Iterable<String> tools) =>
      _set(state.copyWith(toolsShown: {...?state.toolsShown, ...tools}));

  /// Steps to the next of [Settings.playRates], round to the first.
  void nextPlayRate() {
    const rates = Settings.playRates;
    final i = rates.indexOf(state.playRate);
    _set(state.copyWith(playRate: rates[(i + 1) % rates.length]));
  }

  void _set(Settings next) {
    state = next;
    ref.read(saveStoreProvider).write(section, next.toJson());
  }
}
