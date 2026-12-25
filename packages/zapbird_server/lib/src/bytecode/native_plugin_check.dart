import 'dart:io';
import 'package:zapbird_protocol/zapbird_protocol.dart';
import '../kernel/plugin_inventory.dart';
import 'bytecode_compiler.dart';
import 'bytecode_host.dart';

/// Native code a project needs that the runner was not built with.
///
/// Native code cannot be sent to a phone, so a project can only use the plugins
/// compiled into its runner. Compiling would succeed and the project would then
/// fail on the phone with a missing-plugin error, so this is checked first.
final class MissingNativePlugins extends BytecodeCompileException {
  MissingNativePlugins(
    this.missing,
    this.neededBy,
    this.available,
    String platform,
  ) : super(_message(missing, neededBy, available, platform));
  final Map<String, String> missing;

  /// For each missing plugin, the packages the project lists that lead to it.
  final Map<String, Set<String>> neededBy;
  final List<String> available;

  static String _message(
    Map<String, String> missing,
    Map<String, Set<String>> neededBy,
    List<String> available,
    String platform,
  ) {
    final lines = <String>[
      'This runner has no $platform native code for:',
      for (final entry in missing.entries)
        '  ${entry.key} ${entry.value}'
            '${neededBy[entry.key]?.isNotEmpty == true ? ' (from ${(neededBy[entry.key]!.toList()..sort()).join(', ')})' : ''}',
      'Native code is part of the app, so it cannot be downloaded. Remove the '
          'package, or use a runner built with it.',
      for (final name in missing.keys)
        if (pluginAdvice[_family(name)] case final advice?) '  $name: $advice',
    ];
    if (available.isNotEmpty) {
      lines.add(
        'Packages with native code in this runner: ${available.join(', ')}.',
      );
    }
    lines.add(
      'Run zapbird versions to see which runner build this computer is set up for.',
    );
    return lines.join('\n');
  }

  /// `google_sign_in_ios` and `google_sign_in_android` are one package to a person.
  static String _family(String name) => name.replaceFirst(
    RegExp(r'_(ios|android|darwin|foundation|avfoundation|wkwebview|apple)$'),
    '',
  );

  /// What to use instead of a package this runner cannot carry.
  static const pluginAdvice = {
    'google_sign_in':
        'use Supabase signInWithOAuth, flutter_appauth or the Firebase Auth '
        'provider sign-in. They open the browser and return to the runner.',
    'firebase_ui_auth': 'use firebase_auth directly.',
    'flutter_inappwebview': 'use webview_flutter, which the runner has.',
    'flutter_facebook_auth': 'use flutter_appauth or Supabase OAuth.',
  };
}

/// Throws [MissingNativePlugins] when [project] needs a plugin that [host] lacks.
/// Versions are not compared: the plugin's Dart code and native code both come
/// from the runner, so they always agree with each other.
Future<void> checkNativePlugins(
  BytecodeHost host,
  Directory project, {
  String platform = 'ios',
}) async {
  final List<ClosurePackage> closure;
  final NativePluginManifest needed;
  try {
    closure = await projectClosure(project);
    needed = await projectPlugins(project);
  } on StateError catch (error) {
    throw BytecodeCompileException(error.message);
  }
  final required = needed.platforms[platform] ?? const <String, String>{};
  final available =
      host.plugins.platforms[platform] ?? const <String, String>{};
  final missing = <String, String>{
    for (final plugin in required.entries)
      if (!available.containsKey(plugin.key)) plugin.key: plugin.value,
  };
  if (missing.isEmpty) return;
  throw MissingNativePlugins(
    missing,
    {
      for (final name in missing.keys)
        name: directDependenciesLeadingTo(name, closure),
    },
    host.nativePackages,
    platform,
  );
}
