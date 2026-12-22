import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'art/palette.dart';
import 'bank.dart';
import 'bug_portrait.dart';
import 'pixel_glyph.dart';
import 'pixel_sprite.dart';
import 'scene/bug_note.dart';
import 'world/critters.dart';
import 'world/nursery.dart';
import 'world/plants.dart';
import 'world/shelf.dart';
import 'world/stats.dart';
import 'world/things.dart';
import 'world/tuck_in.dart';

/// The card's colors: cream paper in a walnut frame, brown ink on it.
abstract final class _Sheet {
  static const paper = Palette.cream3;
  static const inset = Palette.cream2;
  static const line = Palette.cream1;
  static const frame = Palette.wood2;
  static const frameLit = Palette.wood8;
  static const ink = Palette.wood1;
  static const soft = Palette.wood9;
  static const gold = Palette.glow3;
}

bool _still(BuildContext context) =>
    MediaQuery.maybeReduceMotionOf(context) == true ||
    MediaQuery.maybeDisableAnimationsOf(context) == true;

/// A bug's card, opened by tapping it: a character sheet, over the middle
/// of the jar. At the top the bug up close ([BugPortrait]); then its name on
/// a plaque, its stage as stars and its age ([ageLabel]); how it's doing
/// ([bugNote]) or, ready to grow up, a [_GrowUpCall]; its belly, the meals
/// its stage takes and its [Stat]s; the plants it likes to eat; and what it
/// can do now (Play, Feed). It pops in and its bars fill as it opens; with
/// Reduce Motion they're just there.
class BugCard extends StatelessWidget {
  const BugCard({
    required this.type,
    required this.stage,
    required this.name,
    this.onRename,
    required this.nursling,
    required this.food,
    required this.now,
    this.thing,
    this.things = const [],
    this.have = const [],
    this.building,
    this.bed,
    this.napping,
    this.canFeed = false,
    this.canGrow = false,
    this.onGrow,
    this.foodReady = true,
    this.onFeed,
    this.onPlay,
    this.onGetThing,
    required this.onClose,
    super.key,
  });

  final CritterType type;
  final CritterStage stage;

  /// What it's called (`TerrariumGame.nameOf`): its name, or its kind's.
  final String name;

  /// Renames it; null if it can't be named (an egg, a bug not raised).
  final VoidCallback? onRename;

  /// Null for a bug that isn't being raised: no age, belly or stats.
  final Nursling? nursling;

  /// The plants it likes to eat (its kind's `CritterType.eats`).
  final List<PlantType> food;

  /// Whether a plant it eats has a bite to give (`TerrariumGame.
  /// nothingToEat`), for its note.
  final bool foodReady;
  final DateTime now;

  /// The thing in the jar that fills a stat (the trampoline), if any, and
  /// every kind there is, for its stats' notes ([statNote]).
  final ThingKind? thing;
  final Iterable<ThingKind> things;

  /// The kinds of thing built in the jar.
  final Iterable<ThingKind> have;

  /// The thing the carpenter ants are building, if any.
  final ThingKind? building;

  /// The bed built in the jar, if any, and where this bug's nap in it is
  /// ([TuckIn.phase]; null if it isn't napping).
  final ThingKind? bed;
  final TuckPhase? napping;

  /// Whether it can be fed nectar now, and feeds it.
  final bool canFeed;
  final VoidCallback? onFeed;

  /// Whether it's ready to grow up, glowing: a [_GrowUpCall] in place of
  /// its note.
  final bool canGrow;
  final VoidCallback? onGrow;

  /// Starts a game of hide and seek with it, or null if it can't play now.
  final VoidCallback? onPlay;

  /// Opens the shop for a thing it wants (a stat a thing fills, with none
  /// in the jar), from a Get one button beside that stat; null if it
  /// wants none it can have now (`TerrariumGame.bugWantingAThing`).
  final VoidCallback? onGetThing;
  final VoidCallback onClose;

  /// The widest it gets, in logical pixels.
  static const width = 372.0;

  /// The button for a thing a bug wants.
  static const getOneLabel = 'Get one';

  /// How long it takes to pop in.
  static const popTime = Duration(milliseconds: 280);

  bool get _asleep => switch (napping) {
    TuckPhase.tucked || TuckPhase.asleep || TuckPhase.dozing => true,
    _ => false,
  };

  /// Whether [stat] wants a thing there's none of in the jar.
  bool _wantsThingFor(Stat stat, Nursling n) =>
      !have.any((k) => k.fills == stat) &&
      building?.fills != stat &&
      !n.stats.full(stat) &&
      (stage.needs[stat] ?? 0) > n.stats.blocks(stat) &&
      things.any((k) => k.fills == stat);

  @override
  Widget build(BuildContext context) {
    final still = _still(context);
    return SafeArea(
      minimum: const EdgeInsets.all(12),
      child: Center(
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: still ? 1 : 0, end: 1),
          duration: popTime,
          builder: (context, t, child) => Opacity(
            opacity: t,
            child: Transform.scale(
              scale: 0.86 + 0.14 * Curves.easeOutBack.transform(t),
              child: child,
            ),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: width),
            child: _framed(context),
          ),
        ),
      ),
    );
  }

  Widget _framed(BuildContext context) => Container(
    padding: const EdgeInsets.all(5),
    decoration: BoxDecoration(
      color: _Sheet.frame,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: _Sheet.frameLit, width: 2),
      boxShadow: const [
        BoxShadow(
          color: Color(0x73000000),
          blurRadius: 24,
          offset: Offset(0, 10),
        ),
      ],
    ),
    child: ClipRRect(
      borderRadius: BorderRadius.circular(13),
      child: Material(
        color: _Sheet.paper,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Stack(
              children: [
                Padding(
                  // The plaque hangs half over the picture's edge.
                  padding: const EdgeInsets.only(bottom: _Plaque.height / 2),
                  child: BugPortrait(
                    stage: stage,
                    asleep: _asleep,
                    covered: _Plaque.height / 2,
                    zoom: MediaQuery.sizeOf(context).height < 740 ? 2 : 3,
                  ),
                ),
                Positioned(
                  left: 24,
                  right: 24,
                  bottom: 0,
                  child: Center(
                    child: _Plaque(name: name, onRename: onRename),
                  ),
                ),
                Positioned(
                  top: 6,
                  right: 6,
                  child: IconButton(
                    tooltip: 'Close',
                    onPressed: onClose,
                    style: IconButton.styleFrom(
                      backgroundColor: _Sheet.frame.withValues(alpha: 0.85),
                    ),
                    icon: const Icon(Icons.close, color: _Sheet.paper),
                  ),
                ),
              ],
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                child: _body(),
              ),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _body() {
    final n = nursling;
    final (at, of) = stageCount(type, stage);
    final age = switch (n?.arrivedAt) {
      final from? => ageLabel(from, now),
      null => null,
    };
    final next = type.stages.indexOf(stage) + 1;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          runSpacing: 6,
          children: [
            _Chip(
              label: '${stageLabel(stage)} ${type.name}, stage $at of $of',
              children: [
                Flexible(
                  child: Text(
                    '${stageLabel(stage)} ${type.name.toLowerCase()}',
                  ),
                ),
                const SizedBox(width: 6),
                for (var i = 0; i < of; i++)
                  Padding(
                    padding: const EdgeInsets.only(left: 2),
                    child: PixelGlyph(
                      PixelGlyph.star,
                      height: 15,
                      faded: i >= at,
                    ),
                  ),
              ],
            ),
            if (age != null)
              _Chip(
                label: 'Age: $age',
                children: [Flexible(child: Text(age))],
              ),
          ],
        ),
        const SizedBox(height: 10),
        if (canGrow && onGrow != null)
          _GrowUpCall(
            name: name,
            from: stageLabel(stage),
            to: next < type.stages.length
                ? stageLabel(type.stages[next])
                : null,
            onTap: onGrow!,
          )
        else
          Text(
            bugNote(
              type,
              n,
              now,
              food: food.firstOrNull?.name,
              foodReady: foodReady,
            ),
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: _Sheet.ink,
              fontSize: 15,
              fontWeight: FontWeight.w600,
            ),
          ),
        if (n != null) ...[const SizedBox(height: 10), _stats(n)],
        if (food.isNotEmpty) ...[
          const SizedBox(height: 12),
          const _Heading('Likes to eat'),
          const SizedBox(height: 8),
          Row(
            children: [
              for (final (i, kind) in food.indexed) ...[
                if (i > 0) const SizedBox(width: 8),
                Expanded(child: _FoodSlot(kind: kind)),
              ],
            ],
          ),
        ],
        if (canFeed || onPlay != null) ...[
          const SizedBox(height: 14),
          Row(
            children: [
              if (canFeed)
                Expanded(
                  child: _BigButton(label: 'Feed', onTap: onFeed),
                ),
              if (canFeed && onPlay != null) const SizedBox(width: 8),
              if (onPlay != null)
                Expanded(
                  child: _BigButton(label: 'Play hide and seek', onTap: onPlay),
                ),
            ],
          ),
        ],
      ],
    );
  }

  /// Its belly, its meals and its stats, in a box of their own.
  Widget _stats(Nursling n) {
    final missing = n.stats.missing(stage.needs).isNotEmpty;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      decoration: BoxDecoration(
        color: _Sheet.inset.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _Sheet.line, width: 2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Row(
            glyph: PixelGlyph.leaf,
            label: 'Belly',
            semantics: 'Belly: ${(n.belly(now) * 100).round()}% full',
            trailing: _Bar(share: n.belly(now)),
          ),
          if (n.sipsIn(type, now) case (final done, final current)?)
            _Row(
              glyph: PixelGlyph.sprout,
              label: Shelf.nectar ? 'Meals' : 'Sips',
              semantics:
                  '${Shelf.nectar ? 'Meal' : 'Sip'} '
                  '${math.min(done + 1, stage.sips)} of ${stage.sips}',
              trailing: _MealSlots(
                done: done,
                needed: stage.sips,
                current: current,
              ),
            ),
          for (final stat in Stat.values)
            _statRow(
              stat,
              n,
              statNote(
                stat,
                n,
                thing,
                things,
                now,
                building: building,
                have: have,
                bed: bed,
                napping: napping,
              ),
            ),
          if (missing)
            Padding(
              padding: const EdgeInsets.only(top: 4, bottom: 2),
              child: Text(
                'Fill the gold ones to help $name grow',
                textAlign: TextAlign.center,
                style: const TextStyle(color: _Sheet.soft, fontSize: 12),
              ),
            ),
        ],
      ),
    );
  }

  Widget _statRow(Stat stat, Nursling n, String note) {
    final blocks = n.stats.blocks(stat);
    final need = stage.needs[stat] ?? 0;
    return _Row(
      glyph: switch (stat) {
        Stat.happy => PixelGlyph.smile,
        Stat.friends => PixelGlyph.heart,
        Stat.cozy => PixelGlyph.moon,
      },
      label: stat.label,
      note: note,
      semantics:
          '${stat.label}: $blocks of ${Stats.most}'
          '${need > blocks ? ', needs $need to grow' : ''}'
          '${note.isEmpty ? '' : ', $note'}',
      action: _wantsThingFor(stat, n) && onGetThing != null
          ? _SmallButton(label: getOneLabel, onTap: onGetThing!)
          : null,
      trailing: _Blocks(
        color: switch (stat) {
          Stat.happy => Palette.glow3,
          Stat.friends => Palette.rose8,
          Stat.cozy => Palette.dusk2,
        },
        blocks: blocks,
        need: need,
        delay: stat.index,
      ),
    );
  }
}

/// Its name on a walnut plaque, with a pencil to rename it.
class _Plaque extends StatelessWidget {
  const _Plaque({required this.name, required this.onRename});
  final String name;
  final VoidCallback? onRename;

  static const height = 48.0;

  @override
  Widget build(BuildContext context) => Material(
    color: _Sheet.frame,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
      side: const BorderSide(color: _Sheet.gold, width: 2),
    ),
    child: SizedBox(
      height: height,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // As wide as the pencil, so the name stays in the middle.
          SizedBox(width: onRename == null ? 24 : 44),
          Flexible(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                name,
                maxLines: 1,
                style: const TextStyle(
                  color: _Sheet.paper,
                  fontSize: 21,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.4,
                ),
              ),
            ),
          ),
          if (onRename case final rename?)
            SizedBox(
              width: 44,
              child: IconButton(
                tooltip: 'Rename',
                padding: EdgeInsets.zero,
                onPressed: rename,
                icon: const Icon(
                  Icons.edit_outlined,
                  color: Palette.cream1,
                  size: 18,
                ),
              ),
            )
          else
            const SizedBox(width: 24),
        ],
      ),
    ),
  );
}

/// A small pill under its name: its stage, its age.
class _Chip extends StatelessWidget {
  const _Chip({required this.label, required this.children});

  /// What a screen reader says for it.
  final String label;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Semantics(
    label: label,
    excludeSemantics: true,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: _Sheet.inset,
        borderRadius: BorderRadius.circular(20),
      ),
      child: DefaultTextStyle.merge(
        style: const TextStyle(
          color: _Sheet.ink,
          fontSize: 13,
          fontWeight: FontWeight.w600,
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: children),
      ),
    ),
  );
}

/// A small heading with a line running off either side of it.
class _Heading extends StatelessWidget {
  const _Heading(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    const line = Expanded(
      child: Divider(color: _Sheet.line, thickness: 2, height: 2),
    );
    return Row(
      children: [
        line,
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: Text(
            text,
            style: const TextStyle(
              color: _Sheet.soft,
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        line,
      ],
    );
  }
}

/// A line of its sheet: a pixel icon, its label with a few words under it
/// ([note]), and what it's at ([trailing]) over an [action].
class _Row extends StatelessWidget {
  const _Row({
    required this.glyph,
    required this.label,
    required this.semantics,
    required this.trailing,
    this.note = '',
    this.action,
  });
  final PixelGlyphArt glyph;
  final String label;
  final String semantics;
  final String note;
  final Widget? action;
  final Widget trailing;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Row(
      children: [
        Expanded(
          child: Semantics(
            label: semantics,
            excludeSemantics: true,
            child: Row(
              children: [
                SizedBox(
                  width: 22,
                  child: Center(child: PixelGlyph(glyph, height: 20)),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label,
                        style: const TextStyle(
                          color: _Sheet.ink,
                          fontSize: 14,
                          height: 1.2,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (note.isNotEmpty)
                        Text(
                          note,
                          style: const TextStyle(
                            color: _Sheet.soft,
                            fontSize: 12,
                            height: 1.2,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 6),
        Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            ExcludeSemantics(child: trailing),
            if (action case final action?)
              Padding(padding: const EdgeInsets.only(top: 6), child: action),
          ],
        ),
      ],
    ),
  );
}

/// How wide a row's blocks and bar are, so they line up.
const _meter = 5 * _Blocks.side + 4 * _Blocks.gap;

/// How full its belly is: a leaf-green bar that fills as the card opens.
class _Bar extends StatelessWidget {
  const _Bar({required this.share});
  final double share;

  @override
  Widget build(BuildContext context) => Container(
    width: _meter,
    height: 16,
    padding: const EdgeInsets.all(2),
    decoration: BoxDecoration(
      color: _Sheet.ink,
      borderRadius: BorderRadius.circular(5),
    ),
    child: TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: share),
      duration: _still(context)
          ? Duration.zero
          : const Duration(milliseconds: 800),
      curve: Curves.easeOutCubic,
      builder: (context, t, _) => Align(
        alignment: Alignment.centerLeft,
        child: FractionallySizedBox(
          widthFactor: t.clamp(0.0, 1.0),
          heightFactor: 1,
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(3),
              // A lit strip along its top, hard-edged like the art.
              gradient: const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Palette.fern4,
                  Palette.fern4,
                  Palette.fern3,
                  Palette.fern3,
                ],
                stops: [0, 0.4, 0.4, 1],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// A stat's [Stats.most] blocks, [blocks] of them filled, popping in one
/// after the other as the card opens (and a new one as it's earned). Those
/// its stage still needs to grow up ([need]) are ringed in gold.
class _Blocks extends StatelessWidget {
  const _Blocks({
    required this.color,
    required this.blocks,
    required this.need,
    required this.delay,
  });
  final Color color;
  final int blocks;
  final int need;

  /// Which row it is: later rows fill a little later.
  final int delay;

  static const side = 18.0, gap = 3.0;

  @override
  Widget build(BuildContext context) {
    final still = _still(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < Stats.most; i++) ...[
          if (i > 0) const SizedBox(width: gap),
          Container(
            key: ValueKey('block-$i'),
            width: side,
            height: side,
            decoration: BoxDecoration(
              color: i >= blocks && i < need ? _Sheet.paper : _Sheet.line,
              borderRadius: BorderRadius.circular(5),
              border: Border.all(
                color: i < blocks
                    ? _Sheet.ink
                    : i < need
                    ? _Sheet.gold
                    : Palette.cream0,
                width: 2,
              ),
            ),
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: i < blocks ? 1 : 0),
              duration: still
                  ? Duration.zero
                  : Duration(milliseconds: 360 + 110 * i + 90 * delay),
              curve: const Interval(0.35, 1, curve: Curves.easeOutBack),
              builder: (context, t, child) =>
                  Transform.scale(scale: math.max(0, t), child: child),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// One slot per meal a growing stage takes: a leaf a bite (a nectar drop a
/// sip, with nectar not shelved, [Shelf.nectar]); those done are whole, the
/// one it's on fills from the bottom as it grows on it ([current]), and the
/// rest are faint.
class _MealSlots extends StatelessWidget {
  const _MealSlots({
    required this.done,
    required this.needed,
    required this.current,
  });
  final int done, needed;
  final double current;

  /// About how tall a leaf is, in logical pixels.
  static const height = 22.0;

  static Widget _icon({bool faded = false}) => Shelf.nectar
      ? LeafIcon(size: height, faded: faded)
      : NectarIcon(size: height, faded: faded);

  @override
  Widget build(BuildContext context) => SizedBox(
    width: _meter,
    child: Wrap(
      spacing: 8,
      children: [
        for (var i = 0; i < needed; i++)
          KeyedSubtree(
            key: ValueKey('sip-slot-$i'),
            child: i < done
                ? _icon()
                : Stack(
                    alignment: Alignment.bottomCenter,
                    children: [
                      _icon(faded: true),
                      if (i == done && current > 0)
                        ClipRect(
                          child: Align(
                            alignment: Alignment.bottomCenter,
                            // As wide as the leaf, or it takes the whole row.
                            widthFactor: 1,
                            heightFactor: current,
                            child: _icon(),
                          ),
                        ),
                    ],
                  ),
          ),
      ],
    ),
  );
}

/// A plant a bug likes to eat, in a slot like a pack's: the plant grown,
/// and its name, so it's plain which to buy for it.
class _FoodSlot extends StatelessWidget {
  const _FoodSlot({required this.kind});
  final PlantType kind;

  /// About how tall the plant is shown, in logical pixels.
  static const _picture = 52.0;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
    decoration: BoxDecoration(
      color: _Sheet.inset,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: _Sheet.line, width: 2),
    ),
    child: Column(
      children: [
        SizedBox(
          height: _picture,
          child: Align(
            alignment: Alignment.bottomCenter,
            child: PixelSprite(
              asset: 'assets/images/${kind.stages.last.sprite}',
              size: kind.size,
              zoom: math.min(1, (_picture - 2) / kind.size.height),
            ),
          ),
        ),
        const SizedBox(height: 2),
        Text(
          kind.name,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: _Sheet.ink,
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    ),
  );
}

/// What it can do now, along the card's foot: Play, Feed.
class _BigButton extends StatelessWidget {
  const _BigButton({required this.label, required this.onTap});
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: _Sheet.frame,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
      side: const BorderSide(color: _Sheet.frameLit, width: 2),
    ),
    child: InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: _Sheet.paper,
            fontSize: 15,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    ),
  );
}

/// A little gold button in a row: Get one.
class _SmallButton extends StatelessWidget {
  const _SmallButton({required this.label, required this.onTap});
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: _Sheet.gold,
    shape: const StadiumBorder(),
    child: InkWell(
      customBorder: const StadiumBorder(),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        child: Text(
          label,
          style: const TextStyle(
            color: _Sheet.ink,
            fontSize: 13,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    ),
  );
}

/// A bug's card, once it glows ready to grow up: a lit gold panel saying
/// so ("Dotty is ready to grow!", "Baby → Adolescent") over a big
/// breathing gold button, "Grow Dotty" (still with Reduce Motion).
class _GrowUpCall extends StatefulWidget {
  const _GrowUpCall({
    required this.name,
    required this.from,
    required this.to,
    required this.onTap,
  });

  /// What it's called, and the stage it's in and the one it grows into.
  final String name;
  final String from;
  final String? to;
  final VoidCallback onTap;

  /// How long the button takes to breathe in and out.
  static const breath = Duration(milliseconds: 1400);

  @override
  State<_GrowUpCall> createState() => _GrowUpCallState();
}

class _GrowUpCallState extends State<_GrowUpCall>
    with SingleTickerProviderStateMixin {
  late final _breath = AnimationController(
    vsync: this,
    duration: _GrowUpCall.breath,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final still =
        MediaQuery.maybeReduceMotionOf(context) == true ||
        MediaQuery.maybeDisableAnimationsOf(context) == true;
    if (still) {
      _breath.value = 0.5;
    } else if (!_breath.isAnimating) {
      _breath.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _breath.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
    decoration: BoxDecoration(
      color: _Sheet.frame,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: _Sheet.gold, width: 2),
    ),
    child: Column(
      children: [
        Text(
          '${widget.name} is ready to grow!',
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: _Sheet.paper,
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
        ),
        if (widget.to case final to?)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              '${widget.from} → $to',
              style: const TextStyle(color: Palette.cream1, fontSize: 13),
            ),
          ),
        const SizedBox(height: 10),
        AnimatedBuilder(
          animation: _breath,
          builder: (context, child) {
            final t = Curves.easeInOut.transform(_breath.value);
            return Transform.scale(
              scale: 1 + 0.04 * t,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(30),
                  boxShadow: [
                    BoxShadow(
                      color: _Sheet.gold.withValues(alpha: 0.25 + 0.35 * t),
                      blurRadius: 8 + 10 * t,
                      spreadRadius: 1 + 2 * t,
                    ),
                  ],
                ),
                child: child,
              ),
            );
          },
          child: Material(
            color: _Sheet.gold,
            shape: const StadiumBorder(
              side: BorderSide(color: Palette.glow0, width: 2),
            ),
            child: InkWell(
              customBorder: const StadiumBorder(),
              onTap: widget.onTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 22,
                  vertical: 11,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.auto_awesome,
                      size: 18,
                      color: Palette.wood2,
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        'Grow ${widget.name}',
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Palette.wood2,
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    ),
  );
}
