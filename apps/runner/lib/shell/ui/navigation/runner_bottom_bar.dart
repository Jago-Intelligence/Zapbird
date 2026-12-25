import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'runner_destinations.dart';

/// Floating dark pill with outlined icons; the selected one sits in a white
/// circle. Use with `extendBody` so page content scrolls behind it.
class RunnerBottomBar extends StatelessWidget {
  const RunnerBottomBar({
    super.key,
    required this.selected,
    required this.onSelect,
  });

  final int selected;
  final ValueChanged<int> onSelect;

  static const _ink = Color(0xFF000000);
  static const _pad = 5.0;
  static const _item = 56.0;
  static const _size = _item + _pad * 2;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    const pill = _ink;
    const accent = Colors.white;
    const active = _ink;
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: DecoratedBox(
              position: DecorationPosition.foreground,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(_size / 2),
                border: dark
                    ? Border.all(color: Colors.white.withValues(alpha: .18))
                    : null,
              ),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(_size / 2),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: .22),
                      blurRadius: 20,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(_size / 2),
                  child: BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                    child: ColoredBox(
                      color: pill.withValues(alpha: .9),
                      child: Padding(
                        padding: const EdgeInsets.all(_pad),
                        child: SizedBox(
                          height: _item,
                          child: LayoutBuilder(
                            builder: (context, box) {
                              final last = runnerDestinations.length - 1;
                              final left = last == 0
                                  ? 0.0
                                  : selected * (box.maxWidth - _item) / last;
                              return Stack(
                                children: [
                                  AnimatedPositioned(
                                    duration: const Duration(milliseconds: 320),
                                    curve: Curves.easeOutCubic,
                                    left: left,
                                    top: 0,
                                    width: _item,
                                    height: _item,
                                    child: const DecoratedBox(
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ),
                                  Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      for (
                                        var i = 0;
                                        i < runnerDestinations.length;
                                        i++
                                      )
                                        _BarItem(
                                          destination: runnerDestinations[i],
                                          selected: i == selected,
                                          pill: pill,
                                          active: active,
                                          accent: accent,
                                          onTap: () {
                                            onSelect(i);
                                            HapticFeedback.mediumImpact();
                                          },
                                        ),
                                    ],
                                  ),
                                ],
                              );
                            },
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _BarItem extends StatelessWidget {
  const _BarItem({
    required this.destination,
    required this.selected,
    required this.pill,
    required this.active,
    required this.accent,
    required this.onTap,
  });

  final RunnerDestination destination;
  final bool selected;
  final Color pill;
  final Color active;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: destination.label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(
          width: RunnerBottomBar._item,
          height: RunnerBottomBar._item,
          child: Center(
            child: TweenAnimationBuilder<Color?>(
              duration: const Duration(milliseconds: 320),
              curve: Curves.easeOutCubic,
              tween: ColorTween(end: selected ? active : accent),
              builder: (context, color, _) =>
                  Icon(destination.icon, size: 26, color: color),
            ),
          ),
        ),
      ),
    );
  }
}
