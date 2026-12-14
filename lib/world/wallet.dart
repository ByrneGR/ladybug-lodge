/// The bank: the player's dewdrops, the game's one currency, as saved in
/// the save's `wallet` section. Dew piles up as the jar is cared for
/// ([Earnings]) and is spent in the shop (each kind's manifest `price`).
/// Nothing ever takes dew away but a purchase the player picks.
class Wallet {
  const Wallet(this.dew) : assert(dew >= 0);

  static const section = 'wallet';

  /// What a first jar starts with.
  static const startingDew = 5;

  /// A first jar's bank.
  static const starting = Wallet(startingDew);

  /// How many dewdrops are in the bank.
  final int dew;

  /// The saved bank, or null if there's none or it can't be read (a first
  /// jar then starts with [starting]). Never throws.
  static Wallet? fromJson(Map<String, Object?> json) => switch (json['dew']) {
    final num d when d.isFinite && d >= 0 => Wallet(d.floor()),
    _ => null,
  };

  Map<String, Object?> toJson() => {'dew': dew};

  /// Whether it holds at least [price].
  bool canAfford(int price) => dew >= price;

  /// How many more it needs for [price] (0 if it can afford it).
  int shortOf(int price) => price > dew ? price - dew : 0;

  /// With [amount] more.
  Wallet earned(int amount) => Wallet(dew + (amount < 0 ? 0 : amount));

  /// With [price] spent, or null if it can't afford it.
  Wallet? spent(int price) => canAfford(price) ? Wallet(dew - price) : null;

  /// What the player is told when it's [shortOf] a price.
  static String needMore(int more) =>
      'Need $more more ${more == 1 ? 'dewdrop' : 'dewdrops'}';

  @override
  bool operator ==(Object other) => other is Wallet && other.dew == dew;

  @override
  int get hashCode => dew.hashCode;

  @override
  String toString() => 'Wallet($dew)';
}

/// What pays, and how much: small amounts for the everyday care, bigger
/// ones for the moments (`docs/money-plan.md`). Caring is never charged
/// for; these are what it earns.
enum Earning {
  /// A plant watered.
  water(1),

  /// A seed sprouted (on top of its watering).
  sprout(2),

  /// A plant drawn reaching a new stage, not its last.
  stage(3),

  /// A plant drawn reaching its last stage: grown.
  grown(8),

  /// An egg hatched.
  hatch(5),

  /// A bug fed.
  feed(1),

  /// A bug grown into its next stage.
  critterGrew(12),

  /// A plot raked clear for the day.
  raked(2);

  const Earning(this.dew);

  /// How many dewdrops it pays.
  final int dew;
}
