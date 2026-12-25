import 'dart:math' as math;
import 'package:flutter/painting.dart';

/// Where the square scan window sits on a screen of a given size.
abstract final class ScanFrame {
  static const double maxSide = 380;
  static const double minSide = 180;

  /// A square a little above the middle, so the hint below it stays clear of
  /// the thumb. It is never wider than 82% of the short side.
  static Rect windowFor(Size size) {
    final double side = math.max(
      minSide,
      math.min(maxSide, math.min(size.width, size.height) * 0.82),
    );
    final double fits = math.min(side, math.min(size.width, size.height));
    // Built from the corner so both sides are exactly [fits].
    final double top = (size.height * 0.42 - fits / 2)
        .clamp(0.0, math.max(0.0, size.height - fits))
        .toDouble();
    return Rect.fromLTWH(size.width / 2 - fits / 2, top, fits, fits);
  }
}
