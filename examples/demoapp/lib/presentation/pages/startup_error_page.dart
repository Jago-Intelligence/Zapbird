import 'package:flutter/cupertino.dart';

import '../../core/theme/app_theme.dart';

class StartupErrorPage extends StatelessWidget {
  const StartupErrorPage({super.key, required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return CupertinoApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      home: CupertinoPageScaffold(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Text(message, textAlign: TextAlign.center),
          ),
        ),
      ),
    );
  }
}
