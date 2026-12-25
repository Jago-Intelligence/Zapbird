import 'package:flutter/material.dart';

/// One line of a settings card: a title, optional detail underneath, and
/// something on the right. The height and gaps are the same on every row, so
/// the cards line up.
class SettingsRow extends StatelessWidget {
  const SettingsRow({
    super.key,
    required this.title,
    this.detail,
    this.trailing,
    this.leading,
    this.onTap,
  }) : value = null;

  /// A row with a short value on the right, such as a version. The title and
  /// the value share the width, so large text wraps instead of overflowing.
  const SettingsRow.value({
    super.key,
    required this.title,
    required String this.value,
    this.leading,
  }) : detail = null,
       trailing = null,
       onTap = null;

  final String title;
  final String? detail;
  final String? value;
  final Widget? trailing;
  final Widget? leading;
  final VoidCallback? onTap;

  /// The title takes the free space, unless a value shares it.
  Widget _flex(Widget child) =>
      value == null ? Expanded(child: child) : Flexible(child: child);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final row = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 56),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          mainAxisAlignment: value == null
              ? MainAxisAlignment.start
              : MainAxisAlignment.spaceBetween,
          children: [
            if (leading != null) ...[leading!, const SizedBox(width: 12)],
            _flex(
              Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: theme.textTheme.bodyLarge),
                  if (detail != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        detail!,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontSize: 12.5,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            if (value != null) ...[
              const SizedBox(width: 16),
              Flexible(
                child: Text(
                  value!,
                  textAlign: TextAlign.end,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
            if (trailing != null) ...[const SizedBox(width: 12), trailing!],
          ],
        ),
      ),
    );
    return onTap == null ? row : InkWell(onTap: onTap, child: row);
  }
}

/// A hairline between rows, inset to match the text.
class SettingsDivider extends StatelessWidget {
  const SettingsDivider({super.key});

  @override
  Widget build(BuildContext context) =>
      const Divider(indent: 16, endIndent: 16);
}
