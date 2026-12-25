import 'package:flutter/material.dart';
import 'glass_sheet.dart';

/// Tells the person what went wrong, in a bottom sheet with one button to close it.
Future<void> showErrorSheet(BuildContext context, {required String message}) =>
    showGlassSheet(
      context,
      builder: (context) => _ErrorSheet(message: message),
    );

/// Decides when an error is new enough to tell the person about. The runner retries
/// by itself after a failure, and each retry that fails again is the same error, so
/// the sheet opens once for it. It opens again only after the error has cleared, such
/// as when the person starts something new, and fails again.
class ErrorWatcher {
  String? _told;

  /// True when [diagnostic] is an error the person has not been told about yet.
  bool isNew(String? diagnostic) {
    if (diagnostic == null) {
      _told = null;
      return false;
    }
    if (diagnostic == _told) return false;
    _told = diagnostic;
    return true;
  }
}

class _ErrorSheet extends StatelessWidget {
  const _ErrorSheet({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(Icons.error_outline_rounded, color: theme.colorScheme.error),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Something went wrong',
                  style: theme.textTheme.headlineSmall,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Text(message),
          const SizedBox(height: 24),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Understood'),
            ),
          ),
        ],
      ),
    );
  }
}
