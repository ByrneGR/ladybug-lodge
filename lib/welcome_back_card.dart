import 'package:material_ui/material_ui.dart';

import 'art/palette.dart';
import 'bank.dart';
import 'content/content.dart';
import 'pixel_sprite.dart';
import 'world/away_report.dart';

/// The welcome-back summary ([AwayReport]): a paper card over the jar as it
/// opens after a while away, saying what grew and happened, what's waiting,
/// and a little saying to send the player off. A tap anywhere or its button
/// closes it.
class WelcomeBackCard extends StatelessWidget {
  const WelcomeBackCard({
    required this.report,
    required this.content,
    super.key,
  });

  final AwayReport report;

  /// For the plants' pictures.
  final ContentRegistry content;

  /// Whether the jar shows it (off in tests, `test/flutter_test_config.dart`,
  /// so a test's jar opens without it in the way).
  static bool enabled = true;

  static const title = 'Welcome back!';
  static const happenedTitle = 'While you were away';
  static const waitingTitle = 'Waiting for you';
  static const letsGo = "Let's go";

  /// Opens it over the screen; done once it's closed.
  static Future<void> show(
    BuildContext context, {
    required AwayReport report,
    required ContentRegistry content,
  }) {
    final still =
        MediaQuery.reduceMotionOf(context) ||
        MediaQuery.disableAnimationsOf(context);
    return showGeneralDialog(
      context: context,
      barrierDismissible: true,
      barrierLabel: letsGo,
      barrierColor: Palette.wood0.withValues(alpha: 0.45),
      transitionDuration: still
          ? Duration.zero
          : const Duration(milliseconds: 260),
      pageBuilder: (context, _, _) =>
          WelcomeBackCard(report: report, content: content),
      transitionBuilder: (context, animation, _, child) => FadeTransition(
        opacity: animation,
        child: ScaleTransition(
          scale: Tween(begin: 0.9, end: 1.0).animate(
            CurvedAnimation(parent: animation, curve: Curves.easeOutBack),
          ),
          child: child,
        ),
      ),
    );
  }

  static const _ink = Palette.wood2;
  static const _soft = Palette.wood10;

  @override
  Widget build(BuildContext context) {
    final heading = const TextStyle(
      color: _soft,
      fontSize: 12,
      fontWeight: FontWeight.w700,
      letterSpacing: 0.6,
    );
    return SafeArea(
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 340),
            child: Material(
              color: Palette.cream3,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
                side: const BorderSide(color: Palette.wood8, width: 2),
              ),
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 10),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      title,
                      style: TextStyle(
                        color: _ink,
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      report.awayLine,
                      style: const TextStyle(color: _soft, fontSize: 13),
                    ),
                    if (report.happened.isNotEmpty) ...[
                      const SizedBox(height: 14),
                      Text(happenedTitle.toUpperCase(), style: heading),
                      const SizedBox(height: 6),
                      for (final line in report.happened) _line(line),
                    ],
                    if (report.waiting.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Text(waitingTitle.toUpperCase(), style: heading),
                      const SizedBox(height: 6),
                      for (final line in report.waiting) _line(line),
                    ],
                    const SizedBox(height: 10),
                    _QuoteBox(report.quote),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        onPressed: () => Navigator.of(context).pop(),
                        style: TextButton.styleFrom(
                          foregroundColor: _ink,
                          textStyle: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        child: const Text(letsGo),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _line(AwayLine line) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Row(
      children: [
        SizedBox(width: 30, height: 30, child: Center(child: _picture(line))),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            line.text,
            style: TextStyle(
              color: _ink,
              fontSize: 14,
              height: 1.25,
              fontWeight: switch (line.kind) {
                AwayKind.grownUp ||
                AwayKind.readyToGrow ||
                AwayKind.readyToHatch ||
                AwayKind.scout => FontWeight.w700,
                _ => FontWeight.w500,
              },
            ),
          ),
        ),
      ],
    ),
  );

  Widget _picture(AwayLine line) {
    if (line.plant case final id?) {
      final kind = content.plants.where((p) => p.id == id).firstOrNull;
      if (kind != null) {
        return FittedBox(
          child: PixelSprite(
            asset: 'assets/images/${kind.stages.last.sprite}',
            size: kind.size,
            zoom: 1,
          ),
        );
      }
    }
    return switch (line.kind) {
      AwayKind.ate => const LeafIcon(size: 18),
      AwayKind.played => const _Glyph('♥', Palette.rose5),
      AwayKind.napped => const _Glyph('z', Palette.dusk3),
      AwayKind.built => const _Glyph('✓', Palette.fern3),
      AwayKind.litter => const _Glyph('~', Palette.wood8),
      AwayKind.readyToGrow ||
      AwayKind.readyToHatch ||
      AwayKind.scout => const _Glyph('★', Palette.glow2),
      _ => const _Glyph('•', Palette.wood8),
    };
  }
}

/// A little mark in a round badge, for a line with no picture.
class _Glyph extends StatelessWidget {
  const _Glyph(this.mark, this.color);

  final String mark;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    width: 24,
    height: 24,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.18),
      shape: BoxShape.circle,
    ),
    child: Text(
      mark,
      style: TextStyle(
        color: color,
        fontSize: 14,
        fontWeight: FontWeight.w800,
        height: 1,
      ),
    ),
  );
}

/// The saying at the foot of the card, on a soft band.
class _QuoteBox extends StatelessWidget {
  const _QuoteBox(this.quote);

  final Quote quote;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
    decoration: BoxDecoration(
      color: Palette.cream2.withValues(alpha: 0.7),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '“${quote.text}”',
          style: const TextStyle(
            color: Palette.wood2,
            fontSize: 14,
            fontStyle: FontStyle.italic,
            height: 1.3,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          '— ${quote.by}',
          style: const TextStyle(
            color: Palette.wood10,
            fontSize: 12,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    ),
  );
}
