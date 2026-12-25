import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';
import '../../../kernel/kernel_environment.dart';
import '../brand/runner_logo.dart';
import '../common/group_card.dart';
import 'settings_row.dart';

/// Which Zapbird this is and which Flutter SDK it was built with, so the
/// computer's SDK can be matched to it.
class AppInfoCard extends StatefulWidget {
  const AppInfoCard({super.key, this.environment});

  final KernelEnvironment? environment;

  @override
  State<AppInfoCard> createState() => _AppInfoCardState();
}

class _AppInfoCardState extends State<AppInfoCard> {
  late final KernelEnvironment _env =
      widget.environment ?? KernelEnvironment.current();
  late final Future<PackageInfo> _info = PackageInfo.fromPlatform();

  String _or(String value) => value.isEmpty ? 'Unknown' : value;

  String _engine() {
    final e = _env.engineRevision;
    return e.isEmpty ? 'Unknown' : (e.length > 10 ? e.substring(0, 10) : e);
  }

  List<(String, String)> _rows(PackageInfo? info) => [
    (
      'Client version',
      info == null ? '…' : '${info.version} (${info.buildNumber})',
    ),
    ('Supported Flutter SDK', _or(_env.flutterVersion)),
    ('Dart', _or(_env.dartVersion)),
    ('Engine', _engine()),
    ('Platform', Platform.isIOS ? 'iOS' : 'Android'),
  ];

  @override
  Widget build(BuildContext context) => FutureBuilder<PackageInfo>(
    future: _info,
    builder: (context, snapshot) {
      final rows = _rows(snapshot.data);
      return Column(
        children: [
          GroupCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                const SettingsRow.value(
                  title: 'Zapbird',
                  value: 'Runner',
                  leading: RunnerMark(size: 28),
                ),
                for (final (label, value) in rows) ...[
                  const SettingsDivider(),
                  SettingsRow.value(title: label, value: value),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
          GroupCard(
            onTap: () async {
              final text = [
                'Zapbird runner',
                for (final (label, value) in rows) '$label: $value',
              ].join('\n');
              await Clipboard.setData(ClipboardData(text: text));
              unawaited(HapticFeedback.mediumImpact());
            },
            child: const Center(child: Text('Copy build info')),
          ),
        ],
      );
    },
  );
}
