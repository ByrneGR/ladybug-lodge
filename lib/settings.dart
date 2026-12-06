import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'save/save_store.dart';

/// Player and developer settings, saved under `settings`.
class Settings {
  const Settings({this.showMap = false, this.freshLadybug = false});

  factory Settings.fromJson(Map<String, Object?> json) => Settings(
    showMap: json['showMap'] == true,
    freshLadybug: json['freshLadybug'] == true,
  );

  /// Debug: draw the walk paths, planting spots and hill fronts.
  final bool showMap;

  /// Debug: draw the jar's ladybugs as the fresh one, traced from its
  /// mockup (`TerrariumGame.freshLadybug`), to compare.
  final bool freshLadybug;

  Map<String, Object?> toJson() => {
    'showMap': showMap,
    'freshLadybug': freshLadybug,
  };

  Settings copyWith({bool? showMap, bool? freshLadybug}) => Settings(
    showMap: showMap ?? this.showMap,
    freshLadybug: freshLadybug ?? this.freshLadybug,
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

  void toggleFreshLadybug() =>
      _set(state.copyWith(freshLadybug: !state.freshLadybug));

  void _set(Settings next) {
    state = next;
    ref.read(saveStoreProvider).write(section, next.toJson());
  }
}
