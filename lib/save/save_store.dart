import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Overridden in `main()` with `SharedPreferences.getInstance()`.
final sharedPreferencesProvider = Provider<SharedPreferences>(
  (ref) => throw UnimplementedError('Override sharedPreferencesProvider'),
);

final saveStoreProvider = Provider<SaveStore>(
  (ref) => SaveStore(ref.watch(sharedPreferencesProvider)),
);

/// The save: one JSON object under [key], split into sections (settings,
/// nursery, ...), each owned by its own notifier.
///
/// Loading never throws: a missing, unreadable or wrong-shaped save reads as
/// empty, and a section that isn't a JSON object reads as empty, so a bad
/// save starts fresh instead of crashing. Unknown sections are kept as-is.
class SaveStore {
  SaveStore(this._prefs, {this.key = defaultKey});

  static const defaultKey = 'critters_v2';

  final SharedPreferences _prefs;
  final String key;

  Map<String, Object?> _readAll() {
    final raw = _prefs.getString(key);
    if (raw == null) return {};
    try {
      final decoded = jsonDecode(raw);
      return decoded is Map<String, Object?> ? decoded : {};
    } on FormatException {
      return {};
    }
  }

  /// The saved [section], or an empty map.
  Map<String, Object?> read(String section) {
    final value = _readAll()[section];
    return value is Map<String, Object?> ? value : {};
  }

  /// Replaces [section] and writes the save.
  Future<void> write(String section, Map<String, Object?> data) {
    final all = _readAll()..[section] = data;
    return _prefs.setString(key, jsonEncode(all));
  }
}
