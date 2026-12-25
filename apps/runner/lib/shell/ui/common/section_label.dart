import 'package:flutter/material.dart';

class SectionLabel extends StatelessWidget {
  const SectionLabel(
    this.title, {
    super.key,
    this.action,
    this.isFirst = false,
    this.large = false,
  });

  final String title;
  final Widget? action;

  /// The first label on a page sits flush under the app bar spacing.
  final bool isFirst;

  /// A bigger, bolder heading, for pages built from a few big groups.
  final bool large;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: EdgeInsets.only(
        top: large ? (isFirst ? 8 : 22) : (isFirst ? 4 : 12),
        bottom: large ? 12 : 8,
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 36),
        child: Row(
          children: [
            Expanded(
              child: Text(
                title,
                style: TextStyle(
                  fontSize: large ? 22 : 16,
                  color: scheme.onSurface,
                  fontWeight: large ? FontWeight.w700 : FontWeight.w500,
                  letterSpacing: large ? -.3 : null,
                ),
              ),
            ),
            if (action != null) action!,
          ],
        ),
      ),
    );
  }
}
