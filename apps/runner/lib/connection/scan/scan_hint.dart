import 'package:flutter/material.dart';
import '../../shell/ui/common/glass_panel.dart';

/// What to do, or what went wrong, shown under the scan window.
class ScanHint extends StatelessWidget {
  const ScanHint({super.key, this.error});

  /// Shown instead of the instructions when a code was read but is not a
  /// Zapbird pairing code.
  final String? error;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final failed = error != null;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 420),
      child: GlassPanel(
        denser: true,
        borderRadius: BorderRadius.circular(7),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        child: Row(
          children: [
            Icon(
              failed ? Icons.error_outline_rounded : Icons.qr_code_2_rounded,
              size: 22,
              color: failed
                  ? theme.colorScheme.error
                  : theme.colorScheme.onSurface,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 180),
                child: Column(
                  key: ValueKey(error),
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      failed ? 'Not a Zapbird code' : 'Scan the QR code',
                      style: theme.textTheme.titleMedium,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      failed
                          ? error!
                          : 'Run zapbird start on your computer, then point the camera at the code it shows.',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontSize: 12.5,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
