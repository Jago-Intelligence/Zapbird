import 'package:flutter/material.dart';
import '../brand/runner_logo.dart';

/// Sticky top bar. The home tab shows the brand; other tabs show their title.
class RunnerAppBar extends StatelessWidget implements PreferredSizeWidget {
  const RunnerAppBar({
    super.key,
    required this.title,
    required this.showBrand,
    required this.onAccount,
  });

  final String title;
  final bool showBrand;
  final VoidCallback onAccount;

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AppBar(
      title: Row(
        children: [
          if (showBrand) ...[
            const RunnerMark(size: 32),
            const SizedBox(width: 10),
          ],
          Expanded(
            child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
        ],
      ),
      actions: [
        IconButton.filledTonal(
          style: IconButton.styleFrom(
            foregroundColor: scheme.primary,
            backgroundColor: scheme.primary.withValues(alpha: .16),
          ),
          onPressed: onAccount,
          tooltip: 'Local account',
          icon: const Icon(Icons.person_outline_rounded),
        ),
        const SizedBox(width: 12),
      ],
    );
  }
}
