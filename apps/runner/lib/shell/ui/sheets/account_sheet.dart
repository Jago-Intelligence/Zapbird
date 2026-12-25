import 'package:flutter/material.dart';
import '../../../connection/preview_controller.dart';
import 'glass_sheet.dart';

Future<void> showAccountSheet(
  BuildContext context,
  PreviewController controller,
) => showGlassSheet(
  context,
  builder: (context) => _AccountSheet(controller: controller),
);

class _AccountSheet extends StatelessWidget {
  const _AccountSheet({required this.controller});

  final PreviewController controller;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('Account', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 16),
          ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 4),
            leading: CircleAvatar(
              backgroundColor: scheme.primary.withValues(alpha: .16),
              child: Icon(Icons.person_outline, color: scheme.primary),
            ),
            title: const Text(
              'Local developer',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            subtitle: const Text('This device'),
            trailing: Icon(Icons.check_circle, color: scheme.primary),
          ),
          const Divider(),
          const ListTile(
            contentPadding: EdgeInsets.symmetric(horizontal: 4),
            leading: Icon(Icons.computer_rounded),
            title: Text('Local development'),
            subtitle: Text('No cloud account required'),
          ),
          const SizedBox(height: 16),
          if (controller.connected && controller.bytecode != null) ...[
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () async {
                  await controller.goOffline();
                  if (context.mounted) Navigator.pop(context);
                },
                child: const Text('Disconnect, keep the app running'),
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                onPressed: () async {
                  await controller.disconnect();
                  if (context.mounted) Navigator.pop(context);
                },
                child: const Text('Disconnect and close the app'),
              ),
            ),
          ] else
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () async {
                  if (controller.connected || controller.offline) {
                    await controller.disconnect();
                  }
                  if (context.mounted) Navigator.pop(context);
                },
                child: Text(
                  controller.connected
                      ? 'Disconnect'
                      : controller.offline
                      ? 'Close the app'
                      : 'Done',
                ),
              ),
            ),
        ],
      ),
    );
  }
}
