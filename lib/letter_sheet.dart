import 'package:material_ui/material_ui.dart';

import 'art/palette.dart';
import 'world/letters.dart';

/// A letter ([Letters]) unfolded over the jar as a paper card: the
/// greeting, its paragraphs (their rules in bold), and who it's from. Read
/// off its egg it has Got it; read again from the Keepsakes it may have Get
/// seeds ([onGetSeeds]), for the egg's food. A tap outside closes it.
class LetterSheet extends StatelessWidget {
  const LetterSheet({
    required this.letter,
    required this.food,
    this.onGetSeeds,
    super.key,
  });

  /// Which letter ([Letters]).
  final String letter;

  /// The egg's food, which it names.
  final String food;

  /// Opens the seed tray on [food], or null for no Get seeds button.
  final VoidCallback? onGetSeeds;

  /// What closes it.
  static const gotIt = 'Got it';

  /// The button that opens the seed tray.
  static const getSeeds = 'Get seeds';

  /// Opens it over the screen; done once it's closed.
  static Future<void> show(
    BuildContext context, {
    required String letter,
    required String food,
    VoidCallback? onGetSeeds,
  }) {
    final still =
        MediaQuery.reduceMotionOf(context) ||
        MediaQuery.disableAnimationsOf(context);
    return showGeneralDialog(
      context: context,
      barrierDismissible: true,
      barrierLabel: gotIt,
      barrierColor: Palette.wood0.withValues(alpha: 0.45),
      transitionDuration: still
          ? Duration.zero
          : const Duration(milliseconds: 320),
      pageBuilder: (context, _, _) =>
          LetterSheet(letter: letter, food: food, onGetSeeds: onGetSeeds),
      // It unfolds: opening out from a strip, as a folded note does.
      transitionBuilder: (context, animation, _, child) => FadeTransition(
        opacity: animation,
        child: ScaleTransition(
          scale: Tween(begin: 0.85, end: 1.0).animate(
            CurvedAnimation(parent: animation, curve: Curves.easeOutBack),
          ),
          child: AnimatedBuilder(
            animation: animation,
            builder: (context, child) => Transform(
              alignment: Alignment.center,
              transform: Matrix4.diagonal3Values(
                1,
                Curves.easeOut.transform(animation.value).clamp(0.05, 1.0),
                1,
              ),
              child: child,
            ),
            child: child,
          ),
        ),
      ),
    );
  }

  static const _ink = Palette.wood2;

  /// [text] with its `**` parts bold.
  static List<TextSpan> spansOf(String text) {
    final parts = text.split('**');
    return [
      for (final (i, part) in parts.indexed)
        TextSpan(
          text: part,
          style: i.isOdd ? const TextStyle(fontWeight: FontWeight.w800) : null,
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    const body = TextStyle(color: _ink, fontSize: 15, height: 1.4);
    return SafeArea(
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 340),
            child: Material(
              color: Palette.cream3,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(6),
                side: const BorderSide(color: Palette.wood8, width: 2),
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(22, 20, 22, 10),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      Letters.greeting,
                      style: TextStyle(
                        color: _ink,
                        fontSize: 16,
                        fontStyle: FontStyle.italic,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 10),
                    for (final p in Letters.body(letter, food: food))
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Text.rich(
                          TextSpan(children: spansOf(p)),
                          style: body,
                        ),
                      ),
                    Align(
                      alignment: Alignment.centerRight,
                      child: Text(
                        '— ${Letters.from(letter)}',
                        style: const TextStyle(
                          color: _ink,
                          fontSize: 16,
                          fontStyle: FontStyle.italic,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        if (onGetSeeds case final get?)
                          TextButton(
                            onPressed: () {
                              Navigator.of(context).pop();
                              get();
                            },
                            style: TextButton.styleFrom(
                              foregroundColor: _ink,
                              textStyle: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            child: const Text(getSeeds),
                          ),
                        TextButton(
                          onPressed: () => Navigator.of(context).pop(),
                          style: TextButton.styleFrom(
                            foregroundColor: _ink,
                            textStyle: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          child: const Text(gotIt),
                        ),
                      ],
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
}
