import 'package:flutter/widgets.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app.dart';
import 'core/dependencies.dart';
import 'core/env.dart';
import 'presentation/pages/startup_error_page.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    final env = await Env.load();
    await Supabase.initialize(
      url: env.supabaseUrl,
      publishableKey: env.supabaseAnonKey,
    );
    runApp(DemoApp(dependencies: await Dependencies.create(env)));
  } on Object catch (error) {
    runApp(StartupErrorPage(message: '$error'));
  }
}
