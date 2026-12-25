import 'dart:ui';
import 'package:flutter/material.dart';

/// Frosted "liquid glass" surface: blurred backdrop, translucent gradient
/// tint, a thin light edge and a soft shadow.
class GlassPanel extends StatelessWidget {
  const GlassPanel({
    super.key,
    required this.borderRadius,
    required this.child,
    this.padding = EdgeInsets.zero,
    this.denser = false,
    this.shadow = true,
  });

  final BorderRadius borderRadius;
  final Widget child;
  final EdgeInsetsGeometry padding;

  /// More opaque tint for large surfaces that hold text, such as sheets.
  final bool denser;
  final bool shadow;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    const glass = Colors.white;
    final top = dark ? (denser ? .2 : .16) : (denser ? .9 : .78);
    final bottom = dark ? (denser ? .1 : .06) : (denser ? .78 : .5);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        boxShadow: [
          if (shadow)
            BoxShadow(
              color: Colors.black.withValues(alpha: dark ? .5 : .14),
              blurRadius: 28,
              offset: const Offset(0, 10),
            ),
        ],
      ),
      child: ClipRRect(
        borderRadius: borderRadius,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 28, sigmaY: 28),
          child: Container(
            padding: padding,
            decoration: BoxDecoration(
              borderRadius: borderRadius,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  glass.withValues(alpha: top),
                  glass.withValues(alpha: bottom),
                ],
              ),
              border: Border.all(
                color: glass.withValues(alpha: dark ? .22 : .9),
              ),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}
