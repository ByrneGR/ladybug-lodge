import 'dart:ui';

/// A mood the room's two smart bulbs are set to for a night: a main color
/// from the upper left and a second one from the lower right, meeting over
/// the planter. Each night takes one (`TerrariumGame.bulbs`), never the
/// last night's again.
///
/// The bulbs color the room three ways (`SunGlow`): a pale tint multiplies
/// what they fall on, [hue] of its color turns to the bulb's (its light and
/// dark kept, so the moss and the bugs stay bright and easy to see) and a
/// glow is added round each.
enum RoomBulbs {
  /// Honey gold into rose: the coziest, the moss still a little green.
  honey(
    tint: Color(0xFFFFE6B0),
    glow: Color(0xFFFFA030),
    tint2: Color(0xFFFFD0B8),
    glow2: Color(0xFFFF6A5E),
    hue: 0.28,
  ),

  /// Pink into violet.
  rose(
    tint: Color(0xFFFFCCE2),
    glow: Color(0xFFFF4F9A),
    tint2: Color(0xFFDCCAFF),
    glow2: Color(0xFFA050FF),
    hue: 0.55,
  ),

  /// Violet into orchid.
  lavender(
    tint: Color(0xFFD6CCFF),
    glow: Color(0xFF7C58FF),
    tint2: Color(0xFFF4CCFF),
    glow2: Color(0xFFD25CFF),
    hue: 0.55,
  ),

  /// Teal into blue: light on the hue, or a ladybug's red goes gray.
  lagoon(
    tint: Color(0xFFDCFFF4),
    glow: Color(0xFF18D8C0),
    tint2: Color(0xFFD4E2FF),
    glow2: Color(0xFF3C7CFF),
    hue: 0.2,
  );

  const RoomBulbs({
    required this.tint,
    required this.glow,
    required this.tint2,
    required this.glow2,
    required this.hue,
  });

  /// The main bulb: what its light multiplies the room by, and its glow.
  final Color tint;
  final Color glow;

  /// The second bulb.
  final Color tint2;
  final Color glow2;

  /// How far what they light turns to their color, 0 to 1.
  final double hue;
}
