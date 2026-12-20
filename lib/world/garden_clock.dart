/// How far playing has run the garden's clock ahead of the calendar
/// (`TerrariumGame.ahead`) and when the jar was last open
/// (`TerrariumGame.lastOpen`), as saved in the save's `clock` section.
abstract final class GardenClock {
  static const section = 'clock';

  /// The saved lead; none if there's none or it can't be read (never
  /// negative, so the garden's clock never runs back).
  static Duration read(Map<String, Object?> json) => switch (json['ahead']) {
    final num s when s.isFinite && s > 0 => Duration(
      milliseconds: (s * 1000).round(),
    ),
    _ => Duration.zero,
  };

  /// When the jar was last open, as saved; null if it never has been or
  /// it can't be read.
  static DateTime? lastOpen(Map<String, Object?> json) =>
      switch (json['openAt']) {
        final String t => DateTime.tryParse(t)?.toUtc(),
        _ => null,
      };

  /// The window's day when the jar was last open (`TerrariumGame
  /// .lastWindowDay`), by name; null if none is saved.
  static String? windowDay(Map<String, Object?> json) =>
      switch (json['windowDay']) {
        final String d => d,
        _ => null,
      };

  /// [json] with the window showing [day].
  static Map<String, Object?> withWindowDay(
    Map<String, Object?> json,
    String day,
  ) => {...json, 'windowDay': day};

  /// [json] with [ahead] saved, in seconds.
  static Map<String, Object?> withAhead(
    Map<String, Object?> json,
    Duration ahead,
  ) => {...json, 'ahead': ahead.inMilliseconds / 1000};

  /// [json] with the jar open at [at].
  static Map<String, Object?> withOpenAt(
    Map<String, Object?> json,
    DateTime at,
  ) => {...json, 'openAt': at.toUtc().toIso8601String()};

  /// [ahead] to save, in seconds.
  static Map<String, Object?> toJson(Duration ahead) => withAhead({}, ahead);
}
