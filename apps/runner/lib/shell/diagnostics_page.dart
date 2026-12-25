import 'package:flutter/material.dart';
import '../connection/preview_controller.dart';
import 'diagnostics/connection_diagnostic.dart';
import 'diagnostics/diagnostic_screen.dart';
import 'diagnostics/network_diagnostic.dart';
import 'diagnostics/permissions_diagnostic.dart';
import 'diagnostics/runner_diagnostic.dart';
import 'execution_diagnostics.dart';
import 'ui/common/group_card.dart';
import 'ui/common/headline_page.dart';

/// A list of the checks Zapbird can make on this phone, each opening its own
/// page, with a line on what it is for.
class DiagnosticsPage extends StatelessWidget {
  const DiagnosticsPage({super.key, required this.controller, this.onAccount});

  final PreviewController controller;

  /// Opens the account sheet. The page has its own header, so the button the
  /// shell's bar would show is here instead.
  final VoidCallback? onAccount;

  void _open(BuildContext context, Widget page) =>
      Navigator.push<void>(context, MaterialPageRoute(builder: (_) => page));

  @override
  Widget build(BuildContext context) => HeadlinePage(
    title: 'Diagnostics',
    marker: const Color(0xFFFFB74D),
    onAccount: onAccount,
    children: [
      _Entry(
        title: 'Connection',
        text:
            'See whether this phone is connected to your computer: the project, the server address, and a test that checks the computer can be reached.',
        onTap: () =>
            _open(context, ConnectionDiagnostic(controller: controller)),
      ),
      _Entry(
        title: 'Network',
        text:
            'See this phone’s Wi-Fi address and connection type, and whether it looks to be on the same network as your computer. They have to be.',
        onTap: () => _open(context, NetworkDiagnostic(controller: controller)),
      ),
      _Entry(
        title: 'Runner build',
        text:
            'Which Zapbird this is, its version and the native packages built into it. The SDK on your computer must be made for this build.',
        onTap: () => _open(context, const RunnerDiagnostic()),
      ),
      _Entry(
        title: 'Permissions',
        text:
            'See which permissions Zapbird has been given, such as camera and location, and open Settings to change them.',
        onTap: () => _open(context, const PermissionsDiagnostic()),
      ),
      _Entry(
        title: 'Execution',
        text:
            'Details of how downloaded projects run on this phone, for when a project will not start.',
        onTap: () => _open(
          context,
          const DiagnosticScreen(
            title: 'Execution',
            children: [ExecutionDiagnostics()],
          ),
        ),
      ),
      _Entry(
        title: 'Security',
        text:
            'How the pairing code and every download are checked before a project runs.',
        onTap: () => _open(
          context,
          const DiagnosticScreen(
            title: 'Security',
            children: [
              GroupCard(
                child: Text(
                  'Connections use the certificate in your approved QR. Downloads are checked for size, runtime compatibility, capabilities and SHA-256 integrity before execution.',
                ),
              ),
            ],
          ),
        ),
      ),
    ],
  );
}

class _Entry extends StatelessWidget {
  const _Entry({required this.title, required this.text, required this.onTap});

  final String title;
  final String text;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: GroupCard(
        onTap: onTap,
        padding: const EdgeInsets.fromLTRB(20, 20, 16, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Icon(
                  Icons.chevron_right_rounded,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              text,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                height: 1.45,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
