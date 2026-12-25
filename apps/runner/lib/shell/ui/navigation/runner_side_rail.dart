import 'package:flutter/material.dart';
import '../common/responsive.dart';
import 'runner_destinations.dart';

/// Navigation for tablets and landscape: replaces the bottom bar.
class RunnerSideRail extends StatelessWidget {
  const RunnerSideRail({
    super.key,
    required this.selected,
    required this.onSelect,
  });

  final int selected;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final extended =
        MediaQuery.sizeOf(context).width >= RunnerBreakpoints.extendedRail;
    return NavigationRail(
      selectedIndex: selected,
      onDestinationSelected: onSelect,
      extended: extended,
      labelType: extended
          ? NavigationRailLabelType.none
          : NavigationRailLabelType.all,
      destinations: [
        for (final item in runnerDestinations)
          NavigationRailDestination(
            icon: Icon(item.icon),
            label: Text(item.label),
          ),
      ],
    );
  }
}
