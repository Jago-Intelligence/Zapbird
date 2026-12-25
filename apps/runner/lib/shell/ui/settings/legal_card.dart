import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../app/branding.dart';
import '../brand/runner_logo.dart';
import '../common/group_card.dart';
import 'settings_row.dart';

/// The licences of everything the app is built with, and, in the App Store
/// build, its privacy policy, terms and support page. The open-source runner has
/// no addresses of its own, so it shows only the licences.
class LegalCard extends StatelessWidget {
  const LegalCard({super.key, this.version = '0.1.0'});

  final String version;

  Future<void> _open(BuildContext context, Uri address) async {
    final messenger = ScaffoldMessenger.of(context);
    var opened = false;
    try {
      opened = await launchUrl(address, mode: LaunchMode.externalApplication);
    } on Object {
      opened = false;
    }
    if (!opened) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text('Could not open ${address.host}.')),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    final branding = Branding.of(context);
    final rows = <Widget>[
      for (final (title, address) in [
        ('Privacy policy', branding.privacy),
        ('Terms of service', branding.terms),
        ('Support', branding.support),
      ])
        if (address != null)
          SettingsRow(
            title: title,
            trailing: Icon(Icons.arrow_outward_rounded, size: 20, color: muted),
            onTap: () => _open(context, address),
          ),
      SettingsRow(
        title: 'Open-source licences',
        trailing: Icon(Icons.chevron_right_rounded, color: muted),
        onTap: () => showLicensePage(
          context: context,
          applicationName: 'Zapbird',
          applicationVersion: version,
          applicationIcon: const Padding(
            padding: EdgeInsets.all(8),
            child: RunnerMark(size: 48),
          ),
        ),
      ),
    ];
    return GroupCard(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0) const SettingsDivider(),
            rows[i],
          ],
        ],
      ),
    );
  }
}
