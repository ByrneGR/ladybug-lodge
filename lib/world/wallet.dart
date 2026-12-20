import 'dart:math' as math;

/// The bank: the game's two currencies, dewdrops and nectar, as saved in
/// the save's `wallet` section. Dew is earned only by caring for the jar
/// ([Earning]) and its milestones; nothing trickles in by itself. It's
/// spent in the shop (each kind's manifest `price`). Nothing ever takes dew away but a purchase the player picks.
///
/// Nectar is the second currency, shown beside the dew: it's spent on
/// hand-feeding babies, a drop a sip ([sipped]); nothing in the shop is
/// priced in it yet. The jar holds at most [nectarMost]
/// (`docs/nectar-plan.md`).
class Wallet {
  const Wallet(this.dew, {this.nectar = 0})
    : assert(dew >= 0),
      assert(nectar >= 0 && nectar <= nectarMost);

  static const section = 'wallet';

  /// What a first jar starts with: enough for either seed in the shop
  /// (the fern's 20) from the first minute, so the player picks their
  /// first plant rather than waits for one, but a third of the egg's 60,
  /// so a second bug is still saved up for.
  static const startingDew = 20;

  /// The nectar a first jar starts with: two babies' sips (3 each), the
  /// first one's and a second egg's, since a bug's food plant makes its
  /// first drop only half an hour or so of wet soil after it's grown.
  static const startingNectar = 6;

  /// The most nectar the jar holds.
  static const nectarMost = 10;

  /// A first jar's bank.
  static const starting = Wallet(startingDew, nectar: startingNectar);

  /// How many dewdrops are in the bank.
  final int dew;

  /// How many drops of nectar are in the jar.
  final int nectar;

  /// The saved bank, or null if there's none or it can't be read (a first
  /// jar then starts with [starting]). Never throws. One saved before the
  /// nectar jar (or whose nectar can't be read) has [startingNectar], so
  /// a baby already in the jar can be fed.
  static Wallet? fromJson(Map<String, Object?> json) => switch (json['dew']) {
    final num d when d.isFinite && d >= 0 => Wallet(
      d.floor(),
      nectar: switch (json['nectar']) {
        final num n when n.isFinite && n >= 0 => n.floor().clamp(0, nectarMost),
        _ => startingNectar,
      },
    ),
    _ => null,
  };

  Map<String, Object?> toJson() => {'dew': dew, 'nectar': nectar};

  /// Whether it holds at least [price].
  bool canAfford(int price) => dew >= price;

  /// How many more it needs for [price] (0 if it can afford it).
  int shortOf(int price) => price > dew ? price - dew : 0;

  /// With [amount] more.
  Wallet earned(int amount) => _with(dew: dew + (amount < 0 ? 0 : amount));

  /// With [price] spent, or null if it can't afford it.
  Wallet? spent(int price) => canAfford(price) ? _with(dew: dew - price) : null;

  /// Whether the jar has a drop of nectar.
  bool get hasNectar => nectar > 0;

  /// With one drop of nectar fed to a baby, or null if the jar is empty.
  Wallet? sipped() => hasNectar ? _with(nectar: nectar - 1) : null;

  /// With [drops] more nectar, up to [nectarMost].
  Wallet withNectar(int drops) =>
      _with(nectar: math.min(nectar + math.max(0, drops), nectarMost));

  Wallet _with({int? dew, int? nectar}) =>
      Wallet(dew ?? this.dew, nectar: nectar ?? this.nectar);

  /// What the player is told when it's [shortOf] a price.
  static String needMore(int more) =>
      'Need $more more ${more == 1 ? 'dewdrop' : 'dewdrops'}';

  @override
  bool operator ==(Object other) =>
      other is Wallet && other.dew == dew && other.nectar == nectar;

  @override
  int get hashCode => Object.hash(dew, nectar);

  @override
  String toString() => 'Wallet($dew, nectar: $nectar)';
}

/// What pays, and how much: small amounts for the everyday
/// care and bigger ones for the moments (`docs/money-plan.md`). Caring is
/// never charged for; these are what it earns.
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

  /// The moss raked bare.
  raked(2),

  /// The raked pile flung into the balloon's basket, on top of [raked]: a
  /// bonus worth aiming for (`docs/balloon-basket-plan.md`).
  basket(10),

  /// A dried piece of a plant's overgrowth sawn off.
  trimmed(2),

  /// A grown plant misted that wasn't misted (misting one again pays
  /// nothing: it only refreshes it).
  misted(1),

  /// A milestone collected (`milestones.dart`): its amount varies, so
  /// it's given with it.
  milestone(0);

  const Earning(this.dew);

  /// How many dewdrops it pays.
  final int dew;
}
