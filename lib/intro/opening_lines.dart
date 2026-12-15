/// The opening cinematic's words, in the order they're told
/// (`docs/opening-cinematic/`, `docs/opening-cinematic-plan.md`), kept
/// together so lines can be cut or reworded in one place.
abstract final class OpeningLines {
  /// Who's speaking in the box: Skipper the courier.
  static const skipper = 'Skipper';

  static const prologue = 'There’s a little town by the sea.';

  static const town =
      'A lighthouse keeps watch over its bay, and its gardens hum all summer long.';

  /// Over the gardens' bug families.
  static const gardens =
      'In hedges and flowerpots and window boxes, tiny lives are just beginning.';

  static const storm = 'But one night, a storm rolled in off the sea.';
  static const wind = 'The wind shook every branch in town…';
  static const sweptAway = '…and one small egg was swept away from home.';

  static const lost = [
    'It came down in a rain gutter on the harbor side of town.',
    'Far from the others, it sat alone in the cold.',
  ];
  static const dawn = 'Then, as the sky turned pink…';

  static const found = [
    'Hm? What’s this?',
    'An egg! Out in a gutter, all on its own?',
    'Storm must’ve blown you clean out of your nest. Ice cold, too.',
    'Shh, shh. Don’t you worry.',
    'You’re coming with me to the Ladybug Lodge.',
  ];

  static const lodge = [
    'Up on the hill above the harbor stands the Ladybug Lodge.',
    'Long ago, a gardener found a lost egg on her doorstep and raised it in a jar on her windowsill.',
    'Word got around. Soon every lost egg in town found its way to her door.',
    'The jar grew into a planter, and the house into an insect rescue center.',
    'The gardener is gone now. But the Lodge has a new keeper.',
  ];

  static const skippersStory = [
    'Here we are. Home sweet Lodge!',
    'I was a lost egg once, too, you know. Found in a teacup after a summer storm.',
    'The Lodge took me in. Kept me warm. Raised me right.',
    'So now I fly rescue. Every morning, every gutter, every flowerpot in town.',
  ];

  static const knock = [
    'Knock knock! Oh good, you’re awake.',
    'Got a new one for you. Found it in a gutter down by the harbor.',
    'The storm blew it right out of its nest. It’s had a long, cold night.',
    'Will you look after it?',
  ];

  /// The player's answers, and Skipper's reply to each.
  static const choices = ['I’ll take care of it!', 'Me? Are you sure?'];
  static const replies = [
    'I knew you would!',
    'Sure as sunshine. This is the Lodge, and you’re its keeper now.',
  ];

  static const setDown = [
    'There we go. Safe and sound on the moss.',
    'It needs warmth, a little care, and a little time. You’ll know what to do.',
    'I’d better get flying. After a storm like that, there are always more.',
    'See you soon, keeper!',
  ];

  static const newDay = 'And so a new day begins at the Ladybug Lodge.';

  static const title = 'Ladybug Lodge';
  static const subtitle = 'Insect Rescue Center';

  /// Every line the box shows, for checking they fit.
  static List<String> get all => [
    prologue,
    town,
    gardens,
    storm,
    wind,
    sweptAway,
    ...lost,
    dawn,
    ...found,
    ...lodge,
    ...skippersStory,
    ...knock,
    ...replies,
    ...setDown,
    newDay,
  ];
}
