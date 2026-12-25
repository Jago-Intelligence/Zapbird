import 'package:flutter/cupertino.dart';

import '../../core/theme/palette.dart';
import '../haptics.dart';

class PillButton extends StatelessWidget {
  const PillButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.busy = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return SizedBox(
      width: double.infinity,
      child: CupertinoButton(
        color: palette.ink,
        borderRadius: BorderRadius.circular(30),
        padding: const EdgeInsets.symmetric(vertical: 16),
        onPressed: busy
            ? null
            : () {
                Haptics.tap();
                onPressed?.call();
              },
        child: busy
            ? CupertinoActivityIndicator(color: palette.inverse)
            : Text(label, style: TextStyle(color: palette.inverse)),
      ),
    );
  }
}
