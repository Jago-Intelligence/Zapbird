import 'package:flutter/cupertino.dart';
import 'package:provider/provider.dart';

import 'core/dependencies.dart';
import 'core/theme/app_theme.dart';
import 'presentation/pages/auth_gate.dart';
import 'presentation/state/appearance_controller.dart';

class DemoApp extends StatelessWidget {
  const DemoApp({super.key, required this.dependencies});

  final Dependencies dependencies;

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: dependencies.appearance),
        ChangeNotifierProvider.value(value: dependencies.auth),
        ChangeNotifierProvider.value(value: dependencies.chat),
        ChangeNotifierProvider.value(value: dependencies.saved),
        ChangeNotifierProvider.value(value: dependencies.voice),
        ChangeNotifierProvider.value(value: dependencies.reader),
      ],
      child: const _Themed(),
    );
  }
}

class _Themed extends StatelessWidget {
  const _Themed();

  @override
  Widget build(BuildContext context) {
    final dark = context.select<AppearanceController, bool>((a) => a.isDark);
    return CupertinoApp(
      title: 'Demo Chat',
      debugShowCheckedModeBanner: false,
      theme: dark ? AppTheme.dark : AppTheme.light,
      home: const AuthGate(),
    );
  }
}
