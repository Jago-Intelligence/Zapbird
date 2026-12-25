import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'diagnostic_screen.dart';

/// What the phone has allowed Zapbird to use. A project you run can only use
/// what is allowed here.
class PermissionsDiagnostic extends StatefulWidget {
  const PermissionsDiagnostic({super.key});

  @override
  State<PermissionsDiagnostic> createState() => _PermissionsDiagnosticState();
}

class _PermissionsDiagnosticState extends State<PermissionsDiagnostic> {
  static const _asked = <(String, Permission)>[
    ('Camera', Permission.camera),
    ('Microphone', Permission.microphone),
    ('Location', Permission.locationWhenInUse),
    ('Contacts', Permission.contacts),
    ('Notifications', Permission.notification),
    ('Bluetooth', Permission.bluetooth),
  ];

  late Future<List<(String, PermissionStatus?)>> _read = _load();

  Future<List<(String, PermissionStatus?)>> _load() async => [
    for (final (name, permission) in _asked) (name, await _status(permission)),
  ];

  static Future<PermissionStatus?> _status(Permission permission) async {
    try {
      return await permission.status;
    } on Object catch (_) {
      return null;
    }
  }

  static (String, bool?) _words(PermissionStatus? status) => switch (status) {
    null => ('Not available', null),
    PermissionStatus.granted => ('Allowed', true),
    PermissionStatus.limited ||
    PermissionStatus.provisional => ('Limited', true),
    PermissionStatus.permanentlyDenied => ('Turned off', false),
    PermissionStatus.restricted => ('Restricted', false),
    PermissionStatus.denied => ('Not allowed yet', null),
  };

  @override
  Widget build(BuildContext context) => DiagnosticScreen(
    title: 'Permissions',
    children: [
      FutureBuilder<List<(String, PermissionStatus?)>>(
        future: _read,
        builder: (context, snapshot) {
          final rows = snapshot.data;
          if (rows == null) {
            return const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator()),
            );
          }
          return DiagnosticGroup(
            children: [
              for (final (name, status) in rows)
                DiagnosticRow(
                  label: name,
                  value: _words(status).$1,
                  good: _words(status).$2,
                ),
            ],
          );
        },
      ),
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Text(
          'A project asks for these when it needs them. "Not allowed yet" means '
          'it has not asked. To change one, open Settings.',
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ),
      SizedBox(
        width: double.infinity,
        child: FilledButton.icon(
          onPressed: openAppSettings,
          icon: const Icon(Icons.settings_outlined),
          label: const Text('Open Settings'),
        ),
      ),
      TextButton.icon(
        onPressed: () => setState(() => _read = _load()),
        icon: const Icon(Icons.refresh),
        label: const Text('Refresh'),
      ),
    ],
  );
}
