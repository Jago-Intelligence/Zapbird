import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'app/appearance_store.dart';
import 'app/branding.dart';
import 'app/runner_app.dart';
import 'bytecode/project_log.dart';

void main() => runCapturingOutput(ProjectLog.shared, () async {
  WidgetsFlutterBinding.ensureInitialized();
  // Read before the first frame, so the app opens in the appearance chosen last
  // time, not in the phone's own and then switched.
  final mode = await AppearanceStore().load();
  // The store build carries a file with its addresses; the open-source one has none.
  final branding = await Branding.load(rootBundle);
  runApp(
    RunnerApp(showSplash: true, initialThemeMode: mode, branding: branding),
  );
});
