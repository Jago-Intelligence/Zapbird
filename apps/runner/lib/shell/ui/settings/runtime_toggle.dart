import 'package:flutter/material.dart';
import '../../../connection/preview_controller.dart';
import '../common/group_card.dart';
import 'settings_row.dart';

class RuntimeToggle extends StatelessWidget {
  const RuntimeToggle({
    super.key,
    required this.controller,
    required this.onChanged,
  });

  final PreviewController controller;
  final ValueChanged<bool> onChanged;

  Future<void> _toggle(BuildContext context, bool enabled) async {
    if (!enabled) {
      onChanged(false);
      return;
    }
    final approved = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text(
          'Run your own Flutter code?',
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.w500),
        ),
        content: const Text(
          'Only use projects from your own trusted computer. Flutter callbacks run on the UI thread; a loop can freeze the app. Native plugins are unavailable.',
          style: TextStyle(color: Colors.grey),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Enable'),
          ),
        ],
      ),
    );
    if (approved == true) onChanged(true);
  }

  @override
  Widget build(BuildContext context) => GroupCard(
    padding: EdgeInsets.zero,
    child: SettingsRow(
      title: 'Trusted Flutter apps',
      detail: 'Run your own main() and runApp() code.',
      trailing: Switch.adaptive(
        value: controller.allowApplications,
        activeColor: Colors.black,
        onChanged: controller.connected
            ? null
            : (enabled) => _toggle(context, enabled),
      ),
    ),
  );
}
