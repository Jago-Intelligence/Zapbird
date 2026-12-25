import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../shell/ui/common/glass_panel.dart';

/// The playground's actions as one small floating bar in the corner, drawn like
/// the rest of the runner: a frosted pill with quiet icon buttons and one
/// filled action.
class PlaygroundDock extends StatelessWidget {
  const PlaygroundDock({
    super.key,
    required this.onBack,
    required this.onTools,
    required this.onEdit,
  });

  final VoidCallback onBack;
  final VoidCallback onTools;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) => DockSurface(
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _DockIcon(
          icon: Icons.arrow_back_ios_new_rounded,
          label: 'Go back',
          size: 19,
          onTap: onBack,
        ),
        _DockIcon(icon: Icons.tune_rounded, label: 'Tools', onTap: onTools),
        const SizedBox(width: 4),
        DockAction(icon: Icons.code_rounded, label: 'Edit code', onTap: onEdit),
      ],
    ),
  );
}

/// The frosted pill that holds the actions.
class DockSurface extends StatelessWidget {
  const DockSurface({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => GlassPanel(
    borderRadius: BorderRadius.circular(26),
    padding: const EdgeInsets.all(5),
    denser: true,
    child: child,
  );
}

class _DockIcon extends StatelessWidget {
  const _DockIcon({
    required this.icon,
    required this.label,
    required this.onTap,
    this.size = 22,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final double size;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: label,
    child: Tooltip(
      message: label,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          customBorder: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          onTap: () {
            HapticFeedback.selectionClick();
            onTap();
          },
          child: SizedBox(
            width: 44,
            height: 44,
            child: Icon(
              icon,
              size: size,
              color: Theme.of(context).colorScheme.onSurface,
            ),
          ),
        ),
      ),
    ),
  );
}

/// The one filled action of the bar.
class DockAction extends StatelessWidget {
  const DockAction({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.primary,
      borderRadius: BorderRadius.circular(21),
      child: InkWell(
        borderRadius: BorderRadius.circular(21),
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 19, color: scheme.onPrimary),
              const SizedBox(width: 8),
              Text(
                label,
                style: TextStyle(
                  color: scheme.onPrimary,
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  letterSpacing: -.1,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
