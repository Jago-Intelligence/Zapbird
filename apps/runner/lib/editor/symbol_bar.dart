import 'package:flutter/material.dart';

/// The characters that are slow to find on a phone keyboard, one tap each.
class SymbolBar extends StatelessWidget {
  const SymbolBar({super.key, required this.controller});

  final TextEditingController controller;

  static const _symbols = [
    ('Tab', '  '),
    ('{ }', '{}'),
    ('( )', '()'),
    ('[ ]', '[]'),
    ('< >', '<>'),
    (';', ';'),
    ("'", "''"),
    ('"', '""'),
    ('=>', ' => '),
    ('\$', r'$'),
    (':', ': '),
    (',', ', '),
    ('.', '.'),
    ('!', '!'),
    ('?', '?'),
    ('_', '_'),
    ('=', ' = '),
  ];

  void _insert(String text) {
    final value = controller.value;
    final selection = value.selection;
    final start = selection.isValid ? selection.start : value.text.length;
    final end = selection.isValid ? selection.end : value.text.length;
    final next = value.text.replaceRange(start, end, text);
    final inside = text.length == 2 && '{}()[]<>\'"'.contains(text[0]);
    controller.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(
        offset: start + (inside ? 1 : text.length),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surfaceContainerHighest,
      child: SizedBox(
        height: 44,
        child: ListView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 6),
          children: [
            for (final (label, text) in _symbols)
              InkWell(
                onTap: () => _insert(text),
                child: Container(
                  alignment: Alignment.center,
                  constraints: const BoxConstraints(minWidth: 44),
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: Text(
                    label,
                    style: const TextStyle(
                      fontFamily: 'Menlo',
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
