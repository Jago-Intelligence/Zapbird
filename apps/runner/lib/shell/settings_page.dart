import 'package:flutter/material.dart';
import '../connection/preview_controller.dart';
import 'ui/common/group_card.dart';
import 'ui/common/headline_page.dart';
import 'ui/common/section_label.dart';
import 'ui/settings/app_info_card.dart';
import 'ui/settings/legal_card.dart';
import 'ui/settings/runtime_toggle.dart';
import 'ui/settings/settings_row.dart';
import 'ui/settings/theme_mode_selector.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({
    super.key,
    required this.themeMode,
    required this.onThemeChanged,
    required this.controller,
    required this.onAllowApplications,
    this.onAccount,
  });

  final ThemeMode themeMode;
  final ValueChanged<ThemeMode> onThemeChanged;
  final PreviewController controller;
  final ValueChanged<bool> onAllowApplications;
  final VoidCallback? onAccount;

  @override
  Widget build(BuildContext context) => HeadlinePage(
    title: 'Settings',
    marker: const Color(0xFFB388FF),
    onAccount: onAccount,
    children: [
      const SectionLabel('Appearance', isFirst: true, large: true),
      ThemeModeSelector(themeMode: themeMode, onChanged: onThemeChanged),
      const SectionLabel('Runtime', large: true),
      RuntimeToggle(controller: controller, onChanged: onAllowApplications),
      const SectionLabel('Privacy', large: true),
      const GroupCard(
        padding: EdgeInsets.zero,
        child: SettingsRow(
          title: 'No tracking',
          detail:
              'No analytics. Pairing credentials stay in memory and recent project names last only for this session.',
        ),
      ),
      const SectionLabel('About', large: true),
      const AppInfoCard(),
      const SizedBox(height: 12),
      const LegalCard(),
      SizedBox(height: 24),
      Center(
        child: Text(
          'Powered by JAGO INTELLIGENCE',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w500,
            color: Colors.grey.withValues(alpha: 0.8),
          ),
        ),
      ),
    ],
  );
}
