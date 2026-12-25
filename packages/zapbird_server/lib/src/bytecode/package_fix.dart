import 'dart:convert';
import 'dart:io';

import '../kernel/project_files.dart' show findPackageConfig;
import '../portable_path.dart';
import 'bytecode_host.dart';
import 'dart_constraint.dart';
import 'package_alignment.dart';
import 'pubspec_fix.dart';

/// Packages in [project] whose version is not the one [host] has built in.
/// Null when the project's dependencies are not resolved yet.
Future<List<PackageMismatch>?> packageMismatches(
  BytecodeHost host,
  Directory project,
) async {
  final config = await findPackageConfig(project);
  if (config == null) return null;
  final theirs = (jsonDecode(await config.readAsString()) as Map)
      .cast<String, Object?>();
  final runner = (jsonDecode(await host.packages.readAsString()) as Map)
      .cast<String, Object?>();
  return alignPackages(
    project: theirs,
    projectBase: config.uri,
    runner: runner,
    host: host,
  ).mismatches;
}

typedef PubGet = Future<ProcessResult> Function(Directory project);

/// What `zapbird doctor --fix` did, as lines to print.
final class PackageFixResult {
  const PackageFixResult(this.lines, this.fixed);
  final List<String> lines;

  /// True when no package is at the wrong version afterwards.
  final bool fixed;
}

/// Sets the packages that differ from the runner to the runner's versions in
/// `pubspec.yaml`, then runs `flutter pub get`.
Future<PackageFixResult> fixPackageVersions(
  BytecodeHost host,
  Directory project, {
  String flutter = 'flutter',
  PubGet? pubGet,
}) async {
  final lines = <String>[];
  Future<ProcessResult> get(Directory dir) =>
      (pubGet ??
      (d) => Process.run(
        resolveExecutable(flutter).executable,
        ['pub', 'get'],
        workingDirectory: d.path,
        runInShell: resolveExecutable(flutter).shell,
      ))(dir);

  final dart = await matchDartToRunner(
    project,
    flutter: flutter,
    pubGet: pubGet,
  );
  lines.addAll(dart.lines);
  if (!dart.ok) return PackageFixResult(lines, false);

  var mismatches = await packageMismatches(host, project);
  if (mismatches == null) {
    lines.add('Dependencies are not resolved yet. Running flutter pub get.');
    final result = await get(project);
    if (result.exitCode != 0) {
      lines.add(_tail('flutter pub get failed', result));
      return PackageFixResult(lines, false);
    }
    mismatches = await packageMismatches(host, project);
  }
  if (mismatches == null || mismatches.isEmpty) {
    lines.add('Every package the runner contains is already at its version.');
    return PackageFixResult(lines, true);
  }
  final file = File('${project.path}/pubspec.yaml');
  if (!await file.exists()) {
    lines.add('No pubspec.yaml in ${project.path}.');
    return PackageFixResult(lines, false);
  }
  final fix = pinPackages(await file.readAsString(), {
    for (final m in mismatches) m.name: m.runner,
  });
  if (fix.changed) {
    await file.writeAsString(fix.text);
    lines.add('Changed pubspec.yaml:');
    lines.addAll(fix.changes.map((c) => '  $c'));
  }
  for (final note in fix.manual) {
    lines.add('Do by hand: $note');
  }
  if (!fix.changed) return PackageFixResult(lines, false);
  final result = await get(project);
  if (result.exitCode != 0) {
    lines.add(_tail('flutter pub get could not use these versions', result));
    lines.add(
      'pubspec.yaml was changed. Undo it with git, or adjust the other packages that need a different version.',
    );
    return PackageFixResult(lines, false);
  }
  final left = await packageMismatches(host, project) ?? const [];
  if (left.isEmpty) {
    lines.add('Ran flutter pub get. Every package now matches the runner.');
  } else {
    lines.add('Still different after flutter pub get:');
    lines.addAll(
      left.map((m) => '  ${m.name} ${m.project}, runner ${m.runner}'),
    );
  }
  return PackageFixResult(lines, left.isEmpty && fix.manual.isEmpty);
}

/// What [matchDartToRunner] did, as lines to print.
final class DartMatchResult {
  const DartMatchResult(this.lines, this.ok);
  final List<String> lines;

  /// False when something had to change and `flutter pub get` failed.
  final bool ok;
}

/// The Dart language version the project's own package is compiled with, as
/// `flutter pub get` last wrote it. Null when dependencies are not resolved.
Future<String?> resolvedLanguageVersion(Directory project) async {
  final config = await findPackageConfig(project);
  if (config == null) return null;
  try {
    final json = jsonDecode(await config.readAsString());
    if (json is! Map || json['packages'] is! List) return null;
    final base = config.parent.uri;
    final root = Directory(project.absolute.uri.normalizePath().toFilePath());
    for (final entry in json['packages'] as List) {
      if (entry is! Map || entry['rootUri'] is! String) continue;
      final dir = Directory(
        base.resolve(entry['rootUri'] as String).normalizePath().toFilePath(),
      );
      if (dir.path.replaceAll(RegExp(r'[\\/]+$'), '') ==
          root.path.replaceAll(RegExp(r'[\\/]+$'), '')) {
        return entry['languageVersion'] as String?;
      }
    }
  } on FormatException {
    return null;
  }
  return null;
}

/// Whether a language version such as `3.13` is newer than the runner's.
bool languageTooNew(String version) {
  final parts = version.split('.');
  final runner = runnerDartLanguage.split('.').map(int.parse).toList();
  final major = int.tryParse(parts.first) ?? 0;
  final minor = parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0;
  return major > runner[0] || (major == runner[0] && minor > runner[1]);
}

/// Makes the project readable by the runner's compiler: lowers a Dart
/// constraint that is newer than the runner's, and runs `flutter pub get` when
/// the pubspec changed or the resolved language version is still too new (it
/// is only rewritten by `pub get`, so a pubspec fixed by hand leaves it stale).
/// Does nothing, and returns no lines, when the project is already fine.
Future<DartMatchResult> matchDartToRunner(
  Directory project, {
  String flutter = 'flutter',
  PubGet? pubGet,
}) async {
  final lines = <String>[];
  Future<ProcessResult> get() =>
      (pubGet ??
      (d) => Process.run(
        resolveExecutable(flutter).executable,
        ['pub', 'get'],
        workingDirectory: d.path,
        runInShell: resolveExecutable(flutter).shell,
      ))(project);

  final manifest = File('${project.path}/pubspec.yaml');
  if (!await manifest.exists()) return DartMatchResult(lines, true);
  final dart = fixDartConstraint(await manifest.readAsString());
  var needsGet = false;
  if (dart.changed) {
    await manifest.writeAsString(dart.text!);
    lines.add(
      'Changed pubspec.yaml: environment sdk ${dart.from} -> ${dart.to}, the '
      'Dart in Flutter $runnerFlutterVersion that the runner is built with.',
    );
    needsGet = true;
  } else {
    final resolved = await resolvedLanguageVersion(project);
    if (resolved != null && languageTooNew(resolved)) {
      lines.add(
        'The resolved Dart language version is $resolved, newer than the '
        "runner's $runnerDartLanguage. Refreshing it.",
      );
      needsGet = true;
    }
  }
  if (!needsGet) return DartMatchResult(lines, true);
  final result = await get();
  if (result.exitCode != 0) {
    lines.add(_tail('flutter pub get failed', result));
    lines.add(
      'A package may need a newer Dart: use an older version of it, or '
      'use Flutter $runnerFlutterVersion. pubspec.yaml can be undone with git.',
    );
    return DartMatchResult(lines, false);
  }
  lines.add('Ran flutter pub get.');
  return DartMatchResult(lines, true);
}

String _tail(String title, ProcessResult result) {
  final text = '${result.stdout}\n${result.stderr}'.trim().split('\n');
  return '$title:\n${text.skip(text.length > 12 ? text.length - 12 : 0).map((l) => '  $l').join('\n')}';
}
