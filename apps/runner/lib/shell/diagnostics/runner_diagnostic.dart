import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:zapbird_protocol/zapbird_protocol.dart';

import '../../kernel/bundled_plugins.dart';
import 'diagnostic_screen.dart';

/// Which Zapbird this is, and the native packages built into it.
class RunnerDiagnostic extends StatefulWidget {
  const RunnerDiagnostic({super.key});

  @override
  State<RunnerDiagnostic> createState() => _RunnerDiagnosticState();
}

class _RunnerDiagnosticState extends State<RunnerDiagnostic> {
  late final Future<PackageInfo> _info = PackageInfo.fromPlatform();

  Map<String, String> get _packages {
    try {
      final all = NativePluginManifest.decode(utf8.encode(bundledPluginJson));
      return all.platforms[Platform.isIOS ? 'ios' : 'android'] ?? const {};
    } on Object catch (_) {
      return const {};
    }
  }

  @override
  Widget build(BuildContext context) {
    final packages = _packages;
    final names = packages.keys.toList()..sort();
    return DiagnosticScreen(
      title: 'Runner build',
      children: [
        FutureBuilder<PackageInfo>(
          future: _info,
          builder: (context, snapshot) {
            final info = snapshot.data;
            return DiagnosticGroup(
              children: [
                DiagnosticRow(label: 'App', value: info?.appName ?? 'Reading…'),
                DiagnosticRow(
                  label: 'Version',
                  value: info == null
                      ? '…'
                      : '${info.version} (${info.buildNumber})',
                ),
                DiagnosticRow(
                  label: 'Platform',
                  value: Platform.isIOS ? 'iOS' : 'Android',
                ),
                DiagnosticRow(
                  label: 'Native packages',
                  value: '${names.length} built in',
                ),
              ],
            );
          },
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Text(
            'Native code cannot be downloaded, so the packages below are part '
            'of this build. The SDK on your computer has to be made for this build: '
            'run zapbird sdk upgrade if it says they do not match.',
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        if (names.isNotEmpty)
          DiagnosticGroup(
            heading: 'Built-in native packages',
            children: [
              for (final name in names)
                DiagnosticRow(label: name, value: packages[name]!),
            ],
          ),
      ],
    );
  }
}
