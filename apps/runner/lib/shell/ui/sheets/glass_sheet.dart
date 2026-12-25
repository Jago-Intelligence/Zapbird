import 'package:flutter/material.dart';
import '../common/glass_panel.dart';

const sheetRadius = 38.0;

/// Shows [builder] in a floating liquid-glass bottom sheet.
Future<void> showGlassSheet(
  BuildContext context, {
  required WidgetBuilder builder,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  backgroundColor: Colors.transparent,
  elevation: 0,
  builder: (context) => _GlassSheet(child: builder(context)),
);

class _GlassSheet extends StatelessWidget {
  const _GlassSheet({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(
      8,
      0,
      8,
      8 + MediaQuery.viewPaddingOf(context).bottom,
    ),
    child: GlassPanel(
      borderRadius: BorderRadius.circular(sheetRadius),
      denser: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 10),
          Container(
            width: 40,
            height: 5,
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.outline,
              borderRadius: BorderRadius.circular(3),
            ),
          ),
          const SizedBox(height: 8),
          Flexible(child: child),
        ],
      ),
    ),
  );
}
