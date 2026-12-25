import 'dart:io';
import 'package:flutter/material.dart';
import '../../connection/preview_controller.dart';
import 'diagnostic_screen.dart';

/// Whether this phone is connected to the computer, and a test that reaches for
/// the computer to see if it answers.
class ConnectionDiagnostic extends StatefulWidget {
  const ConnectionDiagnostic({super.key, required this.controller});

  final PreviewController controller;

  @override
  State<ConnectionDiagnostic> createState() => _ConnectionDiagnosticState();
}

class _ConnectionDiagnosticState extends State<ConnectionDiagnostic> {
  bool _testing = false;
  String? _result;
  bool? _reached;

  Future<void> _test() async {
    final server = widget.controller.endpoint;
    if (server == null) return;
    final port = server.hasPort ? server.port : 8443;
    setState(() {
      _testing = true;
      _result = null;
      _reached = null;
    });
    final clock = Stopwatch()..start();
    String message;
    bool reached;
    try {
      final socket = await Socket.connect(
        server.host,
        port,
        timeout: const Duration(seconds: 4),
      );
      socket.destroy();
      message =
          'Reached ${server.host}:$port in ${clock.elapsedMilliseconds} ms.';
      reached = true;
    } on Object catch (_) {
      message =
          'Could not reach ${server.host}:$port. Check that the computer is on, '
          'zapbird is running, both are on the same Wi-Fi, and the computer’s '
          'firewall allows port $port.';
      reached = false;
    }
    if (!mounted) return;
    setState(() {
      _testing = false;
      _result = message;
      _reached = reached;
    });
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final server = controller.endpoint;
    return DiagnosticScreen(
      title: 'Connection',
      children: [
        DiagnosticGroup(
          children: [
            DiagnosticRow(
              label: 'State',
              value: controller.connected ? 'Connected' : 'Not connected',
              good: controller.connected,
            ),
            DiagnosticRow(label: 'Status', value: controller.status),
            DiagnosticRow(
              label: 'Project',
              value: controller.projectName ?? 'None paired',
            ),
            DiagnosticRow(
              label: 'Server',
              value: server?.toString() ?? 'Scan a QR code to connect',
            ),
            DiagnosticRow(label: 'Runtime', value: controller.runtimeLabel),
          ],
        ),
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            onPressed: server == null || _testing ? null : _test,
            icon: _testing
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.network_ping_rounded),
            label: Text(_testing ? 'Testing…' : 'Test the connection'),
          ),
        ),
        if (_result != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(
              _result!,
              style: TextStyle(
                color: _reached == true
                    ? Colors.green
                    : Theme.of(context).colorScheme.error,
              ),
            ),
          ),
        if (controller.diagnostic != null) ...[
          const SizedBox(height: 20),
          DiagnosticGroup(
            heading: 'Last error',
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: SelectableText(controller.diagnostic!),
              ),
            ],
          ),
        ],
      ],
    );
  }
}
