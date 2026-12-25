import 'package:flutter/material.dart';
import '../common/command_block.dart';
import 'glass_sheet.dart';

Future<void> showRunnerHelp(BuildContext context, {bool counter = false}) =>
    showGlassSheet(context, builder: (context) => _HelpSheet(counter: counter));

class _HelpSheet extends StatelessWidget {
  const _HelpSheet({required this.counter});

  final bool counter;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          counter ? 'Try the Flutter counter' : 'Connect your project',
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const SizedBox(height: 16),
        Text(
          counter
              ? 'Enable Trusted Flutter apps in Settings, then start the counter example on your computer.'
              : 'Start the local server on your computer. Zapbird chooses a local address automatically. Keep both devices on the same network; use --host if you need a different address.',
        ),
        const SizedBox(height: 16),
        CommandBlock(
          counter
              // ? './bin/zapbird start --project examples/native_preview'
              ? 'cd examples/counter_app\nzapbird start'
              : 'cd YOUR_APP_FOLDER\nzapbird start',
          fontSize: 13,
        ),
        const SizedBox(height: 16),
        const Text(
          'Scan the pairing QR and approve your project. Saved edits update the preview while Zapbird is open. A fresh scan is required after session expiry or server restart.',
        ),
        const SizedBox(height: 24),
        SizedBox(
          width: double.infinity,
          child: FilledButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Got it'),
          ),
        ),
      ],
    ),
  );
}
