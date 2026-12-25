import 'package:flutter/material.dart';
import '../connection/preview_controller.dart';
import '../preview/offline_pill.dart';
import 'ui/common/app_icon_tile.dart';
import 'ui/common/command_block.dart';
import 'ui/common/group_card.dart';
import 'ui/common/headline_page.dart';
import 'ui/common/hint_text.dart';
import 'ui/common/project_card.dart';
import 'ui/common/section_label.dart';
import 'ui/sheets/help_sheet.dart';

class HomePage extends StatelessWidget {
  const HomePage({
    super.key,
    required this.controller,
    required this.onScan,
    required this.onOpen,
    this.onLink,
    this.onPlayground,
    this.onAccount,
  });

  final PreviewController controller;
  final VoidCallback onScan;
  final VoidCallback onOpen;
  final VoidCallback? onLink;
  final VoidCallback? onPlayground;
  final VoidCallback? onAccount;

  /// The name a project gives its app, else the name it was paired under.
  String _nameOf(String? project) =>
      (project == null ? null : controller.infoFor(project)?.name) ??
      project ??
      'Your project';

  /// [status], with the project's bundle identifier under it when it has one.
  String _withId(String status, String? project) {
    final info = project == null ? null : controller.infoFor(project);
    final id = info?.bundleId ?? info?.androidId;
    return id == null ? status : '$status\n$id';
  }

  Widget? _iconOf(String? project) {
    final info = project == null ? null : controller.infoFor(project);
    return info == null ? null : AppIconTile(info: info);
  }

  @override
  Widget build(BuildContext context) {
    final openable = controller.canOpen;
    final reopenable = controller.canOpen || controller.canOpenOffline;
    return HeadlinePage(
      title: 'Zapbird',
      highlight: 'Go',
      logo: true,
      onAccount: onAccount,
      children: [
        SectionLabel(
          'Development Servers',
          isFirst: true,
          action: TextButton(
            onPressed: () => showRunnerHelp(context),
            child: const Text('HELP'),
          ),
        ),
        if (controller.connected)
          ProjectCard(
            title: _nameOf(controller.projectName),
            subtitle: _withId(
              controller.busy
                  ? 'Opening project…'
                  : openable
                  ? 'Active · ${controller.endpoint?.host ?? 'Connected'}'
                  : 'Connected · preview unavailable',
              controller.projectName,
            ),
            icon: Icons.laptop_mac_rounded,
            leading: _iconOf(controller.projectName),
            highlight: true,
            onTap: openable ? onOpen : null,
          )
        else if (controller.offline)
          ProjectCard(
            title: _nameOf(controller.projectName),
            subtitle: _withId(
              controller.lastBuildAt == null
                  ? 'Offline · tap to open'
                  : 'Offline · last build ${OfflinePill.clock(controller.lastBuildAt!)} · tap to open',
              controller.projectName,
            ),
            icon: Icons.cloud_off_rounded,
            leading: _iconOf(controller.projectName),
            highlight: true,
            onTap: controller.canOpenOffline ? onOpen : null,
          )
        else ...[
          const Text('Start a local development server with:'),
          const SizedBox(height: 12),
          const CommandBlock('zapbird start', fontSize: 16),
          const HintText('Scan its QR code to connect securely.'),
          const SizedBox(height: 16),
        ],
        if (!controller.connected && !controller.offline)
          ProjectCard(
            title: 'Scan QR',
            subtitle: 'Open a project from your computer',
            icon: Icons.qr_code_scanner_rounded,
            highlight: true,
            onTap: controller.busy ? null : onScan,
          )
        else if (!controller.busy) ...[
          ProjectCard(
            title: controller.offline
                ? 'Reconnect with a QR code'
                : 'Open another project',
            subtitle: controller.offline
                ? 'Scan the QR code of your computer again'
                : 'Scan the QR code of another project',
            icon: Icons.qr_code_scanner_rounded,
            onTap: onScan,
          ),
        ],
        if (onLink != null)
          ProjectCard(
            title: 'Open with a link',
            subtitle: 'Type the address, like 192.168.0.65:8443',
            icon: Icons.link_rounded,
            onTap: controller.busy ? null : onLink,
          ),
        if (onPlayground != null)
          ProjectCard(
            title: 'Open playground',
            subtitle: 'Write Flutter code and see it live, no computer needed',
            icon: Icons.data_object,
            onTap: controller.busy ? null : onPlayground,
          ),
        if (controller.offline && !controller.busy)
          ProjectCard(
            title: 'Close project',
            subtitle: 'Stop the app and free its memory',
            icon: Icons.close_rounded,
            onTap: controller.disconnect,
          ),
        if (controller.busy)
          const Padding(
            padding: EdgeInsets.only(top: 4),
            child: LinearProgressIndicator(),
          ),
        SectionLabel(
          'Recently Opened',
          action: controller.recentProjects.isEmpty
              ? null
              : TextButton(
                  onPressed: controller.clearRecentProjects,
                  child: const Text('CLEAR'),
                ),
        ),
        if (controller.historyError != null) HintText(controller.historyError!),
        if (controller.recentProjects.isEmpty)
          const GroupCard(child: Text('Projects you pair with appear here.')),
        for (final project in controller.recentProjects)
          ProjectCard(
            title: _nameOf(project),
            leading: _iconOf(project),
            subtitle: _withId(
              reopenable && project == controller.projectName
                  ? (controller.offline
                        ? 'Offline · open the last build'
                        : 'Active · open preview')
                  : 'Disconnected · scan a fresh QR',
              project,
            ),
            icon: reopenable && project == controller.projectName
                ? Icons.folder_open
                : Icons.folder_outlined,
            highlight: reopenable && project == controller.projectName,
            onTap: controller.busy
                ? null
                : reopenable && project == controller.projectName
                ? onOpen
                : onScan,
          ),
        const SectionLabel('Projects'),
        ProjectCard(
          title: 'Flutter counter',
          subtitle: 'Example · widgets, taps and state',
          icon: Icons.auto_awesome_rounded,
          highlight: true,
          onTap: () => showRunnerHelp(context, counter: true),
        ),
      ],
    );
  }
}
