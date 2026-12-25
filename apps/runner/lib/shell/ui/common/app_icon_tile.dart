import 'package:flutter/material.dart';
import 'package:zapbird_protocol/zapbird_protocol.dart';

/// A project's own icon, drawn the way a phone draws an app icon. A project with
/// no icon gets a tile with the first letter of its name.
class AppIconTile extends StatelessWidget {
  const AppIconTile({super.key, required this.info, this.size = 44});

  final AppInfo info;
  final double size;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final radius = BorderRadius.circular(size * .225);
    final icon = info.icon;
    return SizedBox(
      width: size,
      height: size,
      child: ClipRRect(
        borderRadius: radius,
        child: icon == null
            ? ColoredBox(
                color: scheme.primary.withValues(alpha: .14),
                child: Center(
                  child: Text(
                    info.name.characters.first.toUpperCase(),
                    style: TextStyle(
                      color: scheme.primary,
                      fontSize: size * .45,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              )
            : Image.memory(
                icon,
                width: size,
                height: size,
                fit: BoxFit.cover,
                gaplessPlayback: true,
                filterQuality: FilterQuality.medium,
                errorBuilder: (context, error, stack) =>
                    ColoredBox(color: scheme.primary.withValues(alpha: .14)),
              ),
      ),
    );
  }
}
