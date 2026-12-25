import 'package:flutter/material.dart';
import 'package:zapbird_protocol/zapbird_protocol.dart';
import 'package:zapbird_runtime/zapbird_runtime.dart';
import '../shell/ui/sheets/glass_sheet.dart';
import 'preview_controller.dart';
import 'scan_screen.dart';

/// Says in a bottom sheet that Trusted Flutter apps must be turned on before a
/// project can be opened, and offers to go to the setting. [onOpenSettings]
/// runs when the person chooses it.
Future<void> showEnableTrustedAppsSheet(
  BuildContext context, {
  VoidCallback? onOpenSettings,
}) => showGlassSheet(
  context,
  builder: (context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 28,
            backgroundColor: scheme.primary.withValues(alpha: 0.05),
            child: Icon(Icons.verified_user_outlined, color: scheme.primary),
          ),
          const SizedBox(height: 16),
          Text(
            'Enable trusted Flutter apps',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 8),
          Text(
            'Turn on Trusted Flutter apps in Settings, then scan the QR code from your computer.',
            textAlign: TextAlign.start,
            style: TextStyle(color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 20),
          if (onOpenSettings != null)
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () {
                  Navigator.pop(context);
                  onOpenSettings();
                },
                child: const Text('Open Settings'),
              ),
            ),
          SizedBox(
            width: double.infinity,
            child: TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(onOpenSettings == null ? 'OK' : 'Cancel'),
            ),
          ),
        ],
      ),
    );
  },
);

Future<bool> pairProject(
  BuildContext context,
  PreviewController controller, {
  Future<PairingTicket?> Function()? scan,
}) async {
  if (controller.busy) return false;
  final ticket = scan != null
      ? await scan()
      : await Navigator.push<PairingTicket>(
          context,
          MaterialPageRoute(builder: (_) => const ScanScreen()),
        );
  if (ticket == null || !context.mounted || controller.busy) return false;
  final kernel = ticket.runtime.matches(kernelProfile);
  final application = kernel || ticket.runtime.matches(applicationProfile);
  if (application && !controller.allowApplications) {
    await showEnableTrustedAppsSheet(context);
    return false;
  }
  final approved = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text('Open ${ticket.project}?'),
      content: Text(
        [
          ticket.endpoint.toString(),
          'Only open code from your trusted computer.',
          if (controller.hasPreview || controller.connected)
            'Opening this project stops the current preview and its connection.',
          if (kernel)
            'Full Flutter app · runs with this runner’s permissions and bundled native plugins.'
          else if (application)
            'Interpreted Flutter application · native plugins unavailable.'
          else
            'Bounded preview · native capabilities: none.',
        ].join('\n\n'),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Pair'),
        ),
      ],
    ),
  );
  if (approved != true || !context.mounted) return false;
  return controller.connect(ticket);
}
