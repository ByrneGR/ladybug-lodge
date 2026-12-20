# The boombox and its CDs

A third toy after the ball and the trampoline: music, and the bugs dancing to it.

## What's built

- **The boombox** (`assets/content/things/boombox.json`, drawn by `art/source/draw_boombox.py`): a thing, 30 dew under the shop's Items, one to a jar, standing on a plot and built by the carpenter ants like the trampoline. It fills **Friends**: a bug that dances a song through, rested since its last go (`restMinutes`), gets a block.
- **CDs** (`assets/content/cds/<id>.json`, `CdKind` in `lib/world/cds.dart`): the shop's secondary items, listed after the things on Items ("Needs the boombox" till there's one). Each is a song and a dance. One has no price and comes with the boombox (Ladybug Shuffle); the rest are bought: Moss Disco 12, Raindrop Waltz 15, Firefly Funk 18. Bought ones are saved in the garden's `cds`, the one in the boombox as `cd`.
- **Songs** (`art/pipeline/build_sounds.py`, `Band`, `STYLES`): each CD's song is synthesized from its manifest's `song` (style, bpm, beats a bar, beats a loop) into `assets/sounds/cd_<id>.wav`, a seamless loop played `loops` times (`Sounds.playSong`, mixed with the player's own audio, silent with the ringer off).
- **Dances** (`lib/world/dance.dart`): a CD's `dance` is moves (`DanceMove`: bob, sway, hop, spin, kick, wiggle, shuffle, pose), each some beats, played round and round on the song's beat; `canon` makes each next bug dance that many beats behind the last, so a waltz rolls through them like a wave. Everything a dancer does is worked out from how far into the song it is, so they stay on the beat together.
- **In the jar**: tapping the built boombox opens a CD picker (the shop's tray, "Pick a CD", with More CDs to the shop); picking one plays it (`TerrariumGame.playCd`): the song plays, the boombox pumps its speakers on the beat (`beat` frame), notes float up (`MusicNotes`), and every bug that's free walks over to a node by it and dances (`Wander.danceBy`). A tap on it while playing stops it (`stopMusic`). Buying a CD plays it at once. With Reduce Motion they make the dance's faces without hopping, stepping or turning, and no notes float.

## Next

- Listen to the songs on a device and tune them (they were written blind, by numbers).
- Dances drawn for each stage (the baby has no kick of its own; it falls back).
- Bugs gathering in a ring round the boombox rather than on the nearest free nodes.
- Bugs dancing by themselves now and then while it's idle; a CD shelf on the bug card.
