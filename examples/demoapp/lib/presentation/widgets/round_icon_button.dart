import 'package:flutter/cupertino.dart';

import '../../core/theme/palette.dart';
import '../haptics.dart';

class RoundIconButton extends StatelessWidget {
  const RoundIconButton({
    super.key,
    required this.icon,
    required this.onTap,
    this.filled = false,
    this.size = 46,
  });

  final IconData icon;
  final VoidCallback onTap;
  final bool filled;
  final double size;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return GestureDetector(
      onTap: () {
        Haptics.tap();
        onTap();
      },
      behavior: HitTestBehavior.opaque,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: filled ? palette.ink : null,
          border: filled ? null : Border.all(color: palette.line, width: 1.2),
        ),
        child: Icon(
          icon,
          size: size * 0.45,
          color: filled ? palette.inverse : palette.ink,
        ),
      ),
    );
  }
}
