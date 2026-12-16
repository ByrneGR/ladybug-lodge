import 'package:material_ui/material_ui.dart';

import 'art/palette.dart';
import 'world/nursery.dart';

/// Asks what a bug is called, after v1's hatchling naming: as it hatches
/// ([hatched]: "It's a ladybug!", the egg's reveal) or from its card to rename it. The
/// field starts with a name already ([initial]: `suggestName`), so it can
/// just be kept; the dice asks for [another], and the player can clear it
/// and type their own. [onName] gets the name (never blank); closing it
/// keeps the name it had ([onClose]).
class NameSheet extends StatefulWidget {
  const NameSheet({
    super.key,
    required this.kindName,
    required this.initial,
    required this.another,
    required this.onName,
    required this.onClose,
    this.hatched = true,
  });

  /// What the player calls its kind ("Ladybug").
  final String kindName;
  final String initial;

  /// A new name, other than the one given.
  final String Function(String current) another;
  final ValueChanged<String> onName;
  final VoidCallback onClose;

  /// Whether it just hatched (else it's being renamed).
  final bool hatched;

  /// What the button says.
  static const keep = "That's the one";

  @override
  State<NameSheet> createState() => _NameSheetState();
}

class _NameSheetState extends State<NameSheet> {
  late final _name = TextEditingController(text: widget.initial);

  static const _panel = Palette.wood2;
  static const _edge = Palette.wood8;
  static const _text = Palette.cream3;
  static const _soft = Palette.cream1;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _finish() {
    final name = Nursling.cleanName(_name.text);
    if (name != null) widget.onName(name);
  }

  @override
  Widget build(BuildContext context) {
    final kind = widget.kindName.toLowerCase();
    return Container(
      padding: EdgeInsets.fromLTRB(
        20,
        12,
        12,
        MediaQuery.paddingOf(context).bottom + 16,
      ),
      decoration: const BoxDecoration(
        color: _panel,
        border: Border(top: BorderSide(color: _edge, width: 2)),
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Semantics(
                  liveRegion: true,
                  child: Text(
                    widget.hatched
                        ? "It's ${_article(kind)} $kind!"
                        : 'Rename ${widget.initial}',
                    style: const TextStyle(
                      color: _text,
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Close',
                onPressed: widget.onClose,
                icon: const Icon(Icons.close, color: _soft),
              ),
            ],
          ),
          const Text(
            'What will you call them?',
            style: TextStyle(color: _soft, fontSize: 14),
          ),
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: TextField(
              controller: _name,
              maxLength: Nursling.nameMost,
              textCapitalization: TextCapitalization.words,
              textInputAction: TextInputAction.done,
              style: const TextStyle(color: Palette.wood1, fontSize: 17),
              cursorColor: Palette.wood1,
              decoration: InputDecoration(
                hintText: 'Type a name',
                filled: true,
                fillColor: Palette.cream3,
                counterStyle: const TextStyle(color: _soft),
                border: const OutlineInputBorder(
                  borderRadius: BorderRadius.all(Radius.circular(12)),
                  borderSide: BorderSide(color: _edge, width: 2),
                ),
                enabledBorder: const OutlineInputBorder(
                  borderRadius: BorderRadius.all(Radius.circular(12)),
                  borderSide: BorderSide(color: _edge, width: 2),
                ),
                focusedBorder: const OutlineInputBorder(
                  borderRadius: BorderRadius.all(Radius.circular(12)),
                  borderSide: BorderSide(color: Palette.glow3, width: 2),
                ),
                suffixIcon: ValueListenableBuilder(
                  valueListenable: _name,
                  builder: (context, value, _) => Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: 'Another name',
                        icon: const Icon(
                          Icons.casino_outlined,
                          color: Palette.wood1,
                        ),
                        onPressed: () =>
                            _name.text = widget.another(value.text),
                      ),
                      if (value.text.isNotEmpty)
                        IconButton(
                          tooltip: 'Clear name',
                          icon: const Icon(Icons.close, color: Palette.wood1),
                          onPressed: _name.clear,
                        ),
                    ],
                  ),
                ),
              ),
              onSubmitted: (_) => _finish(),
            ),
          ),
          const SizedBox(height: 6),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ValueListenableBuilder(
              valueListenable: _name,
              builder: (context, value, _) {
                final ready = Nursling.cleanName(value.text) != null;
                return Opacity(
                  opacity: ready ? 1 : 0.5,
                  child: Material(
                    color: Palette.cream2,
                    shape: const StadiumBorder(
                      side: BorderSide(color: Palette.glow3, width: 2),
                    ),
                    child: InkWell(
                      customBorder: const StadiumBorder(),
                      onTap: ready ? _finish : null,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: Text(
                          widget.hatched ? NameSheet.keep : 'Save',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Palette.wood1,
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// "a" or "an" for [word].
String _article(String word) =>
    'aeiou'.contains(word.isEmpty ? 'x' : word[0].toLowerCase()) ? 'an' : 'a';
