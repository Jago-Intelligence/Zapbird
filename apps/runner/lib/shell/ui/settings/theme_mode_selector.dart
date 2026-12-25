import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../common/group_card.dart';

/// Automatic, light or dark: one row each in a card, with a round mark on the
/// right that fills in for the one in use.
class ThemeModeSelector extends StatelessWidget {
  const ThemeModeSelector({
    super.key,
    required this.themeMode,
    required this.onChanged,
  });

  final ThemeMode themeMode;
  final ValueChanged<ThemeMode> onChanged;

  static const _options = [
    (ThemeMode.system, 'Automatic', Icons.contrast_rounded),
    (ThemeMode.light, 'Light', Icons.wb_sunny_outlined),
    (ThemeMode.dark, 'Dark', Icons.dark_mode_outlined),
  ];

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return GroupCard(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          for (var i = 0; i < _options.length; i++) ...[
            if (i > 0) Divider(height: 1, color: scheme.outlineVariant),
            _Row(
              label: _options[i].$2,
              icon: _options[i].$3,
              selected: themeMode == _options[i].$1,
              onTap: () {
                HapticFeedback.selectionClick();
                onChanged(_options[i].$1);
              },
            ),
          ],
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 62),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            child: Row(
              children: [
                Icon(icon, size: 24, color: scheme.onSurface),
                const SizedBox(width: 18),
                Expanded(
                  child: Text(label, style: const TextStyle(fontSize: 18)),
                ),
                AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  width: 26,
                  height: 26,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: selected ? scheme.primary : Colors.transparent,
                    border: Border.all(
                      color: selected ? scheme.primary : scheme.outline,
                      width: 1.6,
                    ),
                  ),
                  child: selected
                      ? Icon(
                          Icons.check_rounded,
                          size: 17,
                          color: scheme.onPrimary,
                        )
                      : null,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
