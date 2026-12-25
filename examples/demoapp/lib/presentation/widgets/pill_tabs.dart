import 'package:flutter/cupertino.dart';

import '../../core/theme/palette.dart';
import '../haptics.dart';

class PillTabs<T> extends StatelessWidget {
  const PillTabs({
    super.key,
    required this.labels,
    required this.values,
    required this.selected,
    required this.onChanged,
  });

  final List<String> labels;
  final List<T> values;
  final T selected;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (var i = 0; i < values.length; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(
            child: _Tab(
              label: labels[i],
              selected: values[i] == selected,
              onTap: () => onChanged(values[i]),
            ),
          ),
        ],
      ],
    );
  }
}

class _Tab extends StatelessWidget {
  const _Tab({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return GestureDetector(
      onTap: () {
        Haptics.select();
        onTap();
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(vertical: 16),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? palette.ink : palette.surface,
          borderRadius: BorderRadius.circular(30),
        ),
        child: Text(
          label,
          style: TextStyle(color: selected ? palette.inverse : palette.ink),
        ),
      ),
    );
  }
}
