import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'art/palette.dart';
import 'scene/terrarium_game.dart';
import 'world/terrain.dart';

/// The Terrain tool's picker, over the tool bar while it's out: a chip for
/// each terrain ([kinds], moss first), with a swatch of its colors and its
/// name, the [picked] one lit as a tool that's out is. Tapping a chip picks
/// it ([onPick]); every tap or swipe on the ground then lays it, so the
/// whole garden can be covered in a few sweeps.
class TerrainPicker extends StatelessWidget {
  const TerrainPicker({
    super.key,
    required this.kinds,
    required this.picked,
    required this.onPick,
  });

  final List<TerrainKind> kinds;
  final TerrainKind picked;
  final ValueChanged<TerrainKind> onPick;

  @override
  Widget build(BuildContext context) => FittedBox(
    // Scaled down whole on a narrow phone, as the tool bar is.
    fit: BoxFit.scaleDown,
    child: _panel(),
  );

  Widget _panel() => Material(
    color: Palette.wood2.withValues(alpha: 0.92),
    shape: const StadiumBorder(
      side: BorderSide(color: Palette.wood8, width: 2),
    ),
    child: Padding(
      padding: const EdgeInsets.all(5),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (i, kind) in kinds.indexed) ...[
            if (i > 0) const SizedBox(width: 4),
            _Chip(
              kind: kind,
              lit: kind.id == picked.id,
              onTap: () {
                if (kind.id == picked.id) return;
                HapticFeedback.selectionClick();
                onPick(kind);
              },
            ),
          ],
        ],
      ),
    ),
  );
}

class _Chip extends StatelessWidget {
  const _Chip({required this.kind, required this.lit, required this.onTap});
  final TerrainKind kind;
  final bool lit;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final still =
        MediaQuery.reduceMotionOf(context) ||
        MediaQuery.disableAnimationsOf(context);
    final time = still ? Duration.zero : const Duration(milliseconds: 160);
    return Semantics(
      button: true,
      selected: lit,
      label: kind.name,
      excludeSemantics: true,
      child: AnimatedContainer(
        duration: time,
        height: 44,
        decoration: ShapeDecoration(
          color: lit ? Palette.cream2 : Colors.transparent,
          shape: StadiumBorder(
            side: BorderSide(
              color: lit ? Palette.glow3 : Colors.transparent,
              width: 2,
            ),
          ),
          shadows: [
            if (lit)
              BoxShadow(
                color: Palette.glow3.withValues(alpha: 0.5),
                blurRadius: 10,
              ),
          ],
        ),
        child: Material(
          type: MaterialType.transparency,
          shape: const StadiumBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 12, 0),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TerrainSwatch(kind.id),
                  const SizedBox(width: 6),
                  Text(
                    kind.name,
                    style: TextStyle(
                      color: lit ? Palette.wood8 : Palette.cream3,
                      fontSize: 15,
                      fontWeight: lit ? FontWeight.w600 : FontWeight.normal,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A little square of a terrain's colors (`TerrariumGame.terrainSpecks`),
/// scattered a cell at a time, crisp, so it reads as pixel ground.
class TerrainSwatch extends StatelessWidget {
  const TerrainSwatch(this.id, {super.key});
  final String id;

  /// Its width and height, logical pixels.
  static const size = 22.0;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      border: Border.all(color: Palette.wood8, width: 2),
      borderRadius: BorderRadius.circular(4),
    ),
    clipBehavior: Clip.antiAlias,
    child: CustomPaint(
      painter: _SwatchPainter(TerrariumGame.terrainSpecks[id] ?? const []),
    ),
  );
}

class _SwatchPainter extends CustomPainter {
  _SwatchPainter(this.colors);
  final List<Color> colors;

  /// Cells across and down.
  static const cells = 5;

  @override
  void paint(Canvas canvas, Size size) {
    if (colors.isEmpty) return;
    final cell = size.width / cells;
    final paint = Paint()..isAntiAlias = false;
    for (var y = 0; y < cells; y++) {
      for (var x = 0; x < cells; x++) {
        // A fixed scatter, the middle color most.
        final pick = (x * 7 + y * 3 + x * y) % 5;
        paint.color = colors[const [1, 0, 1, 2, 1][pick] % colors.length];
        canvas.drawRect(
          Rect.fromLTWH(x * cell, y * cell, cell + 0.5, cell + 0.5),
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_SwatchPainter old) => old.colors != colors;
}
