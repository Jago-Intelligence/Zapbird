import 'dart:convert';
import 'dart:io';
import 'package:zapbird_server/src/kernel/plugin_inventory.dart';

/// Updates what the runner knows about its own plugins.
///
///   runner_plugins.dart                      rewrite the inventory
///   runner_plugins.dart --check              fail if the inventory is stale
///   runner_plugins.dart --registrant FILE [--platform ios|android]
///                                            write the Dart plugin registrant

Future<void> main(List<String> args) async {
  final root = Directory.current;
  final runner = Directory('${root.path}/apps/runner');
  final registrant = args.indexOf('--registrant');
  if (registrant >= 0) {
    if (registrant + 1 >= args.length) {
      stderr.writeln('Use --registrant with the file to write.');
      exitCode = 64;
      return;
    }
    final platform = args.contains('--platform')
        ? args[args.indexOf('--platform') + 1]
        : 'ios';
    if (!const {'ios', 'android'}.contains(platform)) {
      stderr.writeln('Use --platform ios or --platform android.');
      exitCode = 64;
      return;
    }
    final plugins = await dartPlugins(runner, platform);
    await File(args[registrant + 1]).writeAsString(registrantSource(plugins));
    stdout.writeln('Registered ${plugins.length} Dart plugins.');
    return;
  }
  final plugins = await projectPlugins(runner);
  final target = File('${runner.path}/lib/kernel/bundled_plugins.dart');
  final source =
      "const bundledPluginJson =\n    r'''${jsonEncode(plugins.toJson())}''';\n";
  if (args.contains('--check')) {
    if (!await target.exists() || await target.readAsString() != source) {
      stderr.writeln(
        'Runner plugin inventory changed. Run dart run packages/zapbird_server/tool/runner_plugins.dart before rebuilding.',
      );
      exitCode = 1;
    }
    return;
  }
  await target.writeAsString(source);
  stdout.writeln(
    'Runner plugin inventory updated. Rebuild the runner to include it.',
  );
}
