import 'package:flutter/material.dart';

/// Selectable monospace snippet, e.g. a terminal command.
class CommandBlock extends StatelessWidget {
  const CommandBlock(this.command, {super.key, this.fontSize = 14});

  final String command;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(7),
      ),
      child: SelectableText(
        command,
        style: TextStyle(
          fontFamily: 'monospace',
          fontFamilyFallback: const ['Menlo', 'Roboto Mono'],
          fontSize: fontSize,
          height: 1.4,
          color: scheme.onSurface,
        ),
      ),
    );
  }
}
