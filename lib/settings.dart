import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'save/save_store.dart';

/// Player and developer settings, saved under `settings`.
class Settings {
  const Settings({this.showMap = false});

  factory Settings.fromJson(Map<String, Object?> json) =>
      Settings(showMap: json['showMap'] == true);

  /// Debug: draw the walk paths, planting spots and hill fronts.
  final bool showMap;

  Map<String, Object?> toJson() => {'showMap': showMap};

  Settings copyWith({bool? showMap}) =>
      Settings(showMap: showMap ?? this.showMap);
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

  void _set(Settings next) {
    state = next;
    ref.read(saveStoreProvider).write(section, next.toJson());
  }
}
