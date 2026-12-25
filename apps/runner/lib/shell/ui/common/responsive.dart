import 'dart:math' as math;
import 'package:flutter/widgets.dart';

abstract final class RunnerBreakpoints {
  /// From this width the bottom bar becomes a side rail.
  static const double rail = 720;

  /// From this width the side rail shows its labels beside the icons.
  static const double extendedRail = 1100;

  /// Widest a page's content grows before the margins take over.
  static const double contentWidth = 680;

  static double gutterFor(double width) => width < 360
      ? 16
      : width < 600
      ? 20
      : 24;
}

/// Scrolling page body with adaptive gutters and a centred, bounded column.
class PageScroll extends StatelessWidget {
  const PageScroll({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final side = math.max(
          RunnerBreakpoints.gutterFor(width),
          (width - RunnerBreakpoints.contentWidth) / 2,
        );
        return ListView(
          primary: false,
          padding: EdgeInsets.fromLTRB(side, 16, side, 24 + bottomInset),
          children: children,
        );
      },
    );
  }
}
