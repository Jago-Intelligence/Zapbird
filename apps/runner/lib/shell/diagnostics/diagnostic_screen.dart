import 'package:flutter/material.dart';
import '../ui/common/group_card.dart';
import '../ui/common/responsive.dart';

/// A page for one diagnostic: its title, and what it found.
class DiagnosticScreen extends StatelessWidget {
  const DiagnosticScreen({
    super.key,
    required this.title,
    required this.children,
  });

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(title)),
    body: PageScroll(children: children),
  );
}

/// One line of a diagnostic: what it is, and what was found.
class DiagnosticRow extends StatelessWidget {
  const DiagnosticRow({
    super.key,
    required this.label,
    required this.value,
    this.good,
  });

  final String label;
  final String value;

  /// Colours the value: green when true, red when false, plain when unknown.
  final bool? good;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = switch (good) {
      true => Colors.green,
      false => scheme.error,
      null => scheme.onSurfaceVariant,
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(flex: 4, child: Text(label)),
          const SizedBox(width: 12),
          Expanded(
            flex: 6,
            child: SelectableText(
              value,
              textAlign: TextAlign.end,
              style: TextStyle(color: color),
            ),
          ),
        ],
      ),
    );
  }
}

/// A group of rows in one card, under a small heading.
class DiagnosticGroup extends StatelessWidget {
  const DiagnosticGroup({super.key, this.heading, required this.children});

  final String? heading;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (heading != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
              child: Text(
                heading!.toUpperCase(),
                style: theme.textTheme.labelMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  letterSpacing: .6,
                ),
              ),
            ),
          GroupCard(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Column(children: children),
          ),
        ],
      ),
    );
  }
}
