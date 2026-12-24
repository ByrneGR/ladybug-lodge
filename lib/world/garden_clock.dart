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

  /// When the jar was first opened, as saved: its day 1 ([dayAt]); null
  /// if none is saved or it can't be read.
  static DateTime? startedAt(Map<String, Object?> json) =>
      switch (json['startedAt']) {
        final String t => DateTime.tryParse(t)?.toUtc(),
        _ => null,
      };

  /// [json] with the jar first opened at [at].
  static Map<String, Object?> withStartedAt(
    Map<String, Object?> json,
    DateTime at,
  ) => {...json, 'startedAt': at.toUtc().toIso8601String()};

  /// Debug: how far the day button has moved the calendar on
  /// ([skipToDay]), kept so the jar stays on its day at the next launch;
  /// none if there's none or it can't be read (never negative).
  static Duration devSkip(Map<String, Object?> json) =>
      switch (json['devSkip']) {
        final num s when s.isFinite && s > 0 => Duration(
          milliseconds: (s * 1000).round(),
        ),
        _ => Duration.zero,
      };

  /// [json] with the calendar moved on by [skip], in seconds.
  static Map<String, Object?> withDevSkip(
    Map<String, Object?> json,
    Duration skip,
  ) => {...json, 'devSkip': skip.inMilliseconds / 1000};

  /// The last day the day button jumps to.
  static const lastDay = 30;

  /// Which day of the jar [at] falls on, counting the day it [started]
  /// as 1 and turning over at each local midnight (never less than 1).
  static int dayAt(DateTime started, DateTime at) {
    final from = started.toLocal();
    final to = at.toLocal();
    final days = DateTime.utc(
      to.year,
      to.month,
      to.day,
    ).difference(DateTime.utc(from.year, from.month, from.day)).inDays;
    return days < 0 ? 1 : days + 1;
  }

  /// How far to move the calendar on from [at] to reach [day] of a jar
  /// that [started] then, at the same time of day: whole days, or null
  /// if [day] isn't ahead of [at]'s or is past [lastDay].
  static Duration? skipToDay(int day, DateTime started, DateTime at) {
    final today = dayAt(started, at);
    if (day <= today || day > lastDay) return null;
    return Duration(days: day - today);
  }
}
