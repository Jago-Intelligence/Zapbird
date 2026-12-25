import 'package:flutter/cupertino.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/palette.dart';
import '../haptics.dart';
import '../state/appearance_controller.dart';
import '../state/auth_controller.dart';

void showSettingsSheet(BuildContext context, String email) {
  final appearance = context.read<AppearanceController>();
  final auth = context.read<AuthController>();
  showCupertinoModalPopup<void>(
    context: context,
    builder: (_) => MultiProvider(
      providers: [
        ChangeNotifierProvider<AppearanceController>.value(value: appearance),
        ChangeNotifierProvider<AuthController>.value(value: auth),
      ],
      child: SettingsSheet(email: email),
    ),
  );
}

class SettingsSheet extends StatelessWidget {
  const SettingsSheet({super.key, required this.email});

  final String email;

  @override
  Widget build(BuildContext context) {
    final appearance = context.watch<AppearanceController>();
    return CupertinoTheme(
      data: appearance.isDark ? AppTheme.dark : AppTheme.light,
      child: Builder(builder: (context) => _content(context, appearance)),
    );
  }

  Widget _content(BuildContext context, AppearanceController appearance) {
    final palette = context.palette;
    return DefaultTextStyle(
      style: CupertinoTheme.of(context).textTheme.textStyle.copyWith(
        color: palette.ink,
        decoration: TextDecoration.none,
      ),
      child: CupertinoPopupSurface(
        isSurfacePainted: false,
        child: ColoredBox(
          color: palette.background,
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 24, 24, 12),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    email,
                    textAlign: TextAlign.start,
                    style: TextStyle(color: palette.muted),
                  ),
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      const Expanded(child: Text('Dark mode')),
                      CupertinoSwitch(
                        value: appearance.isDark,
                        activeTrackColor: palette.ink,
                        onChanged: (_) {
                          Haptics.select();
                          appearance.toggle();
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: CupertinoButton(
                      color: palette.danger,
                      borderRadius: BorderRadius.circular(16),
                      onPressed: () {
                        Haptics.tap();
                        final auth = context.read<AuthController>();
                        Navigator.pop(context);
                        auth.signOut();
                      },
                      child: Text(
                        'Sign out',
                        style: TextStyle(
                          color: palette.inverse,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
