import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// A button over the camera. The camera is always dark, so the button is a
/// small smoked-glass square with a hairline edge and a white icon, like the
/// controls of a camera app. When it is switched on it turns solid white.
class ScanRoundButton extends StatelessWidget {
  const ScanRoundButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
    this.selected = false,
  });

  final IconData icon;

  /// Read out by screen readers and shown as a tooltip.
  final String label;
  final VoidCallback onPressed;
  final bool selected;

  static const _radius = BorderRadius.all(Radius.circular(15));

  @override
  Widget build(BuildContext context) => Tooltip(
    message: label,
    child: Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        decoration: BoxDecoration(
          color: selected ? Colors.white : const Color(0x73000000),
          borderRadius: _radius,
          border: Border.all(
            color: selected ? Colors.white : const Color(0x24FFFFFF),
          ),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: _radius,
            onTap: () {
              HapticFeedback.selectionClick();
              onPressed();
            },
            child: SizedBox(
              width: 46,
              height: 46,
              child: Icon(
                icon,
                size: 22,
                color: selected ? const Color(0xE6000000) : Colors.white,
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
