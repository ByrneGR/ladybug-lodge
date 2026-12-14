/// The bank: the player's dewdrops, the game's one currency, as saved in
/// the save's `wallet` section. Dew is always trickling in: one every
/// [openEvery] while the jar is open, one every [awayEvery] while it's
/// closed (up to [awayMost] of being away), and on top of that as the jar
/// is cared for ([Earning]). It's spent in the shop (each kind's manifest
/// `price`). Nothing ever takes dew away but a purchase the player picks.
class Wallet {
  const Wallet(this.dew, {this.paidUntil}) : assert(dew >= 0);

  static const section = 'wallet';

  /// What a first jar starts with.
  static const startingDew = 5;

  /// A first jar's bank.
  static const starting = Wallet(startingDew);

  /// How many dewdrops are in the bank.
  final int dew;

  /// When the trickle has been paid up to (wall-clock time, not the
  /// garden's, so the play speed doesn't change it); null before the
  /// first opening.
  final DateTime? paidUntil;

  /// How often a dewdrop trickles in while the jar is open (real time).
  static const openEvery = Duration(seconds: 20);

  /// How often one trickles in while it's closed.
  static const awayEvery = Duration(minutes: 10);

  /// The most time away that trickles in: a long absence pays as much as
  /// [awayMost] (48 dewdrops), never a fortune.
  static const awayMost = Duration(hours: 8);

  /// Paid the trickle for the time since [paidUntil] at [now], at
  /// [awayEvery] (the jar was closed), up to [awayMost]: the bank and how
  /// many dewdrops that was. Before the first opening (none paid yet) or
  /// with a clock set backwards it just starts counting from [now].
  ({Wallet wallet, int dew}) awayUntil(DateTime now) {
    final since = paidUntil;
    if (since == null || !now.isAfter(since)) {
      return (wallet: paidAt(now), dew: 0);
    }
    final gap = now.difference(since);
    final paid = gap > awayMost ? awayMost : gap;
    final drops = paid.inMicroseconds ~/ awayEvery.inMicroseconds;
    final until = gap > awayMost ? now : since.add(awayEvery * drops);
    return (wallet: Wallet(dew + drops, paidUntil: until), dew: drops);
  }

  /// With the trickle paid up to [now].
  Wallet paidAt(DateTime now) => Wallet(dew, paidUntil: now);

  /// The saved bank, or null if there's none or it can't be read (a first
  /// jar then starts with [starting]). Never throws.
  static Wallet? fromJson(Map<String, Object?> json) => switch (json['dew']) {
    final num d when d.isFinite && d >= 0 => Wallet(
      d.floor(),
      paidUntil: switch (json['paidUntil']) {
        final String t => DateTime.tryParse(t)?.toUtc(),
        _ => null,
      },
    ),
    _ => null,
  };

  Map<String, Object?> toJson() => {
    'dew': dew,
    if (paidUntil case final t?) 'paidUntil': t.toUtc().toIso8601String(),
  };

  /// Whether it holds at least [price].
  bool canAfford(int price) => dew >= price;

  /// How many more it needs for [price] (0 if it can afford it).
  int shortOf(int price) => price > dew ? price - dew : 0;

  /// With [amount] more.
  Wallet earned(int amount) =>
      Wallet(dew + (amount < 0 ? 0 : amount), paidUntil: paidUntil);

  /// With [price] spent, or null if it can't afford it.
  Wallet? spent(int price) =>
      canAfford(price) ? Wallet(dew - price, paidUntil: paidUntil) : null;

  /// What the player is told when it's [shortOf] a price.
  static String needMore(int more) =>
      'Need $more more ${more == 1 ? 'dewdrop' : 'dewdrops'}';

  @override
  bool operator ==(Object other) =>
      other is Wallet && other.dew == dew && other.paidUntil == paidUntil;

  @override
  int get hashCode => Object.hash(dew, paidUntil);

  @override
  String toString() => 'Wallet($dew, paid until $paidUntil)';
}

/// What pays, and how much: the trickle, small amounts for the everyday
/// care and bigger ones for the moments (`docs/money-plan.md`). Caring is
/// never charged for; these are what it earns.
enum Earning {
  /// A dewdrop trickling in while the jar is open ([Wallet.openEvery]).
  trickle(1),

  /// What trickled in while the jar was closed ([Wallet.awayUntil]): its
  /// amount varies, so it's given with it.
  away(0),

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
