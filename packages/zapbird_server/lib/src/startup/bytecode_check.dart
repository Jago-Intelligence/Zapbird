import 'dart:convert';
import 'dart:io';
import '../bytecode/bytecode_compiler.dart';
import '../bytecode/bytecode_host.dart';
import '../bytecode/dart_defines.dart';
import '../bytecode/firebase_options_check.dart';
import '../bytecode/native_plugin_check.dart';
import '../bytecode/package_alignment.dart';
import '../bytecode/secret_scan.dart';
import '../kernel/project_files.dart' show findPackageConfig;
import 'development_check.dart';

/// What would stop a project from running in this runner, found before the first
/// compile: the packages it needs, their versions and the keys it holds.
Future<List<DevelopmentCheck>> checkBytecodeProject(
  BytecodeHost host,
  Directory project, {
  DartDefines defines = DartDefines.none,
  bool allowSecrets = false,
}) async {
  final checks = <DevelopmentCheck>[];
  void add(String name, CheckLevel level, String message) =>
      checks.add(DevelopmentCheck(name, level, message));

  final config = await findPackageConfig(project);
  if (config == null) {
    add(
      'Dependencies',
      CheckLevel.fail,
      'Dependencies are unresolved. Run flutter pub get in ${project.path}.',
    );
    return checks;
  }
  try {
    final theirs = (jsonDecode(await config.readAsString()) as Map)
        .cast<String, Object?>();
    final runner = (jsonDecode(await host.packages.readAsString()) as Map)
        .cast<String, Object?>();
    final aligned = alignPackages(
      project: theirs,
      projectBase: config.uri,
      runner: runner,
      host: host,
    );
    if (aligned.mismatches.isEmpty) {
      add(
        'Package versions',
        CheckLevel.pass,
        'Every package the runner contains is at the version it has.',
      );
    } else {
      add('Package versions', CheckLevel.fail, aligned.mismatches.join('\n'));
    }
  } on Object {
    add(
      'Package versions',
      CheckLevel.fail,
      'Package configuration is invalid. Run flutter pub get to recreate it.',
    );
  }
  try {
    await checkNativePlugins(host, project, platform: host.targetPlatform);
    add(
      'Native packages',
      CheckLevel.pass,
      'Every native package the project needs is in the runner.',
    );
  } on BytecodeCompileException catch (error) {
    add('Native packages', CheckLevel.fail, error.message);
  }
  final firebase = await badFirebaseKeys(project);
  if (firebase.isNotEmpty) {
    add(
      'Firebase keys',
      CheckLevel.fail,
      UnsafeFirebaseOptions(firebase).message,
    );
  }
  final found = await scanForSecrets(project, defines: defines);
  if (found.isEmpty) {
    add('Keys', CheckLevel.pass, 'No server-side keys in the project.');
  } else {
    final message = SecretsInProject(found).message;
    add('Keys', allowSecrets ? CheckLevel.warning : CheckLevel.fail, message);
  }
  return checks;
}
