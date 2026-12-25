import 'package:flutter/material.dart';
import '../connection/preview_controller.dart';
import '../shell/ui/sheets/glass_sheet.dart' show sheetRadius;

typedef ReloadAction = Future<void> Function(Future<void> Function() action);

/// The ways to bring a project up to date, named as in `flutter run`. When the
/// computer is not connected it offers to reconnect or to close the project.
Future<void> showReloadSheet(
  BuildContext context, {
  required PreviewController controller,
  required ReloadAction onAct,
  required VoidCallback onEdit,
  VoidCallback? onLeave,
}) {
  final scheme = Theme.of(context).colorScheme;
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    backgroundColor: scheme.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(sheetRadius)),
    ),
    builder: (sheet) => SafeArea(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (controller.offline)
              ..._offline(sheet, controller, onLeave)
            else
              ..._live(sheet, controller, onAct, onEdit),
            if (controller.log.lastError != null &&
                controller.log.latestError == null)
              _Option(
                icon: Icons.error_outline_rounded,
                title: 'Show last error',
                subtitle: controller.log.lastError!.summary,
                onTap: () {
                  Navigator.pop(sheet);
                  controller.log.reopen();
                },
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    ),
  );
}

List<Widget> _live(
  BuildContext sheet,
  PreviewController controller,
  ReloadAction onAct,
  VoidCallback onEdit,
) {
  return [
    _Option(
      icon: Icons.bolt_rounded,
      title: 'Hot reload',
      subtitle: 'Take the latest code from your computer',
      onTap: () {
        Navigator.pop(sheet);
        onAct(controller.hotReload);
      },
    ),
    _Option(
      icon: Icons.restart_alt_rounded,
      title: 'Hot restart',
      subtitle: 'Start the app again from its first screen',
      onTap: () {
        Navigator.pop(sheet);
        onAct(controller.hotRestart);
      },
    ),
    _Option(
      icon: Icons.replay_circle_filled_rounded,
      title: 'Full restart',
      subtitle: 'Rebuild code and download assets again',
      onTap: () {
        Navigator.pop(sheet);
        onAct(controller.fullRestart);
      },
    ),
    if (controller.editable)
      _Option(
        icon: Icons.code_rounded,
        title: 'Edit code',
        subtitle: 'Change the Dart files from this phone',
        onTap: () {
          Navigator.pop(sheet);
          onEdit();
        },
      ),
  ];
}

List<Widget> _offline(
  BuildContext sheet,
  PreviewController controller,
  VoidCallback? onLeave,
) {
  return [
    const _Note(
      'The computer is not connected. The app keeps running with its last '
      'build.',
    ),
    if (onLeave != null)
      _Option(
        icon: Icons.link_rounded,
        title: 'Reconnect',
        subtitle: 'Go back, then scan the QR code or open with a link',
        onTap: () {
          Navigator.pop(sheet);
          onLeave();
        },
      ),
    _Option(
      icon: Icons.close_rounded,
      title: 'Close project',
      subtitle: 'Stop the app and free its memory',
      onTap: () {
        Navigator.pop(sheet);
        controller.disconnect();
        onLeave?.call();
      },
    ),
  ];
}

class _Option extends StatelessWidget {
  const _Option({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ListTile(
    leading: Icon(icon),
    title: Text(title),
    subtitle: Text(subtitle, maxLines: 2, overflow: TextOverflow.ellipsis),
    onTap: onTap,
  );
}

class _Note extends StatelessWidget {
  const _Note(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
    child: Text(text, style: Theme.of(context).textTheme.bodySmall),
  );
}
