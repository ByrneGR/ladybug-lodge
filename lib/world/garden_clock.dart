/// How far playing has run the garden's clock ahead of the calendar
/// (`TerrariumGame.ahead`), as saved in the save's `clock` section.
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

  /// [ahead] to save, in seconds.
  static Map<String, Object?> toJson(Duration ahead) => {
    'ahead': ahead.inMilliseconds / 1000,
  };
}
