import 'dart:io';

import 'package:yaml/yaml.dart';
import 'package:zapbird_server/zapbird_server.dart';

import 'permission_catalog.dart';
import 'project_config.dart';

/// Runs `flutter create` for `zapbird create`. Its output goes to the
/// terminal as it comes.
typedef FlutterCreate =
    Future<int> Function(String flutter, List<String> arguments);

Future<int> runFlutterCreate(String flutter, List<String> arguments) async {
  final tool = resolveExecutable(flutter);
  final process = await Process.start(
    tool.executable,
    ['create', ...arguments],
    mode: ProcessStartMode.inheritStdio,
    runInShell: tool.shell,
  );
  return process.exitCode;
}

/// `zapbird init`, `config`, `create` and `release`. Output and the project
/// folder are passed in so each can run in a test.
final class ProjectCommands {
  ProjectCommands({
    required this.out,
    required this.err,
    required this.cwd,
    FlutterCreate? create,
  }) : _create = create ?? runFlutterCreate;

  final StringSink out;
  final StringSink err;
  final Directory cwd;
  final FlutterCreate _create;

  /// Reads `--project <folder>` and the given flags; anything else is refused.
  ({Directory project, Set<String> flags}) _parse(
    List<String> args,
    Set<String> flags,
    String usage,
  ) {
    var project = cwd;
    final seen = <String>{};
    for (var i = 0; i < args.length; i++) {
      final arg = args[i];
      if (arg == '--project') {
        if (i + 1 >= args.length)
          throw ArgumentError('--project needs a folder.');
        project = Directory(args[++i]);
      } else if (flags.contains(arg)) {
        seen.add(arg);
      } else {
        throw ArgumentError('Unknown option "$arg". $usage');
      }
    }
    if (!File('${project.path}/pubspec.yaml').existsSync()) {
      throw ArgumentError(
        'No pubspec.yaml in ${project.path}. Run it in your app folder or pass --project.',
      );
    }
    return (project: project.absolute, flags: seen);
  }

  void _print(List<ConfigFinding> findings) {
    for (final finding in findings) {
      final label = switch (finding.level) {
        FindingLevel.ok => 'OK',
        FindingLevel.changed => 'SET',
        FindingLevel.note => 'NOTE',
        FindingLevel.fail => 'FAIL',
      };
      out.writeln('[$label] ${finding.message}');
    }
  }

  Future<int> init(List<String> args) async {
    final parsed = _parse(args, {
      '--force',
    }, 'Use zapbird init [--force] [--project <folder>].');
    final file = File('${parsed.project.path}/$configFileName');
    final existed = file.existsSync();
    final update = await createConfig(
      parsed.project,
      force: parsed.flags.contains('--force'),
    );
    if (update.created) {
      out.writeln(
        existed
            ? 'Wrote $configFileName again from your packages.'
            : 'Created $configFileName.',
      );
    } else if (update.added.isNotEmpty) {
      out.writeln('Added to $configFileName: ${update.added.join(', ')}.');
    } else {
      out.writeln('$configFileName already lists what your code needs.');
    }
    final config = await ProjectConfig.read(parsed.project);
    final todo = [
      for (final p in config?.permissions.values ?? <ConfiguredPermission>[])
        if (p.placeholder) p.spec.id,
    ];
    if (config != null && config.permissions.isNotEmpty) {
      out.writeln('Permissions: ${config.permissions.keys.join(', ')}.');
    }
    if (todo.isNotEmpty) {
      out.writeln(
        'Write a reason for ${todo.join(', ')} in $configFileName: iOS shows it to your users.',
      );
    }
    out.writeln(
      'Nothing changes on the phone. Before a store build run zapbird config apply.',
    );
    return 0;
  }

  Future<int> config(List<String> args) async {
    const usage =
        'Use zapbird config apply [--force] or zapbird config check, with [--project <folder>].';
    if (args.isEmpty) throw ArgumentError(usage);
    switch (args.first) {
      case 'apply':
        final parsed = _parse(args.skip(1).toList(), {'--force'}, usage);
        final findings = await applyConfig(
          parsed.project,
          force: parsed.flags.contains('--force'),
        );
        if (!findings.any((f) => f.level == FindingLevel.changed)) {
          out.writeln('Nothing to change.');
        }
        _print(findings);
        final failed = findings.any((f) => f.level == FindingLevel.fail);
        out.writeln(
          failed
              ? 'Some settings were not written. Fix the lines marked FAIL and run it again.'
              : 'Done. Review the change with git diff.',
        );
        return failed ? 1 : 0;
      case 'check':
        final parsed = _parse(args.skip(1).toList(), const {}, usage);
        final findings = await checkConfig(parsed.project);
        _print(findings);
        final failed = findings.any((f) => f.level == FindingLevel.fail);
        out.writeln(
          failed
              ? 'Not ready for a store build. Fix the lines marked FAIL.'
              : 'Ready: the project files match $configFileName.',
        );
        return failed ? 1 : 0;
      default:
        throw ArgumentError(usage);
    }
  }

  Future<int> createProject(List<String> args) async {
    const usage =
        'Use zapbird create <folder> [--org <com.yourcompany>] [--flutter <path>].';
    if (args.isEmpty || args.first.startsWith('-')) throw ArgumentError(usage);
    var flutter = 'flutter';
    final passed = <String>[];
    for (var i = 1; i < args.length; i++) {
      if (args[i] == '--flutter' && i + 1 < args.length) {
        flutter = args[++i];
      } else if (args[i] == '--org' && i + 1 < args.length) {
        passed.addAll(['--org', args[++i]]);
      } else {
        throw ArgumentError('Unknown option "${args[i]}". $usage');
      }
    }
    final folder = Directory(
      args.first.startsWith('/') ? args.first : '${cwd.path}/${args.first}',
    );
    if (folder.existsSync() && folder.listSync().isNotEmpty) {
      throw ArgumentError('${folder.path} already exists and is not empty.');
    }
    final code = await _create(flutter, [...passed, folder.path]);
    if (code != 0) {
      err.writeln('flutter create failed (exit $code).');
      return code;
    }
    // A new project made with a newer Flutter would ask for a Dart the runner
    // cannot read, so it is set to the runner's now.
    final dart = await matchDartToRunner(folder, flutter: flutter);
    for (final line in dart.lines) {
      out.writeln(line);
    }
    await createConfig(folder);
    out.writeln('Created $configFileName in ${folder.path}.');
    out.writeln('Next:\n  cd ${args.first}\n  zapbird start');
    return 0;
  }

  Future<int> release(List<String> args) async {
    const usage = 'Use zapbird release check [--project <folder>].';
    if (args.isEmpty || args.first != 'check') throw ArgumentError(usage);
    final parsed = _parse(args.skip(1).toList(), const {}, usage);
    final project = parsed.project;
    final findings = <ConfigFinding>[...await checkConfig(project)];
    void say(FindingLevel level, String message) =>
        findings.add(ConfigFinding(level, message));

    final spec = loadYaml(
      await File('${project.path}/pubspec.yaml').readAsString(),
    );
    final version = spec is Map ? spec['version'] : null;
    if (version is! String || version.trim().isEmpty) {
      say(
        FindingLevel.fail,
        'pubspec.yaml has no version. Set one like 1.0.0+1.',
      );
    } else {
      say(
        FindingLevel.ok,
        'Version $version (raise the number after + for every upload).',
      );
    }
    final iosId = await _iosBundleId(project);
    if (iosId == null) {
      say(
        FindingLevel.note,
        'Could not read the iOS bundle id from the Xcode project.',
      );
    } else if (iosId.startsWith('com.example.')) {
      say(
        FindingLevel.fail,
        'iOS bundle id is $iosId. The App Store refuses com.example; change PRODUCT_BUNDLE_IDENTIFIER in Xcode.',
      );
    } else {
      say(FindingLevel.ok, 'iOS bundle id $iosId.');
    }
    final androidId = await _androidApplicationId(project);
    if (androidId == null) {
      say(
        FindingLevel.note,
        'Could not read applicationId from android/app/build.gradle.',
      );
    } else if (androidId.startsWith('com.example.')) {
      say(
        FindingLevel.fail,
        'Android applicationId is $androidId. Google Play refuses com.example; change applicationId in android/app/build.gradle(.kts).',
      );
    } else {
      say(FindingLevel.ok, 'Android applicationId $androidId.');
    }
    final signing = await _androidReleaseSigning(project);
    if (signing == false) {
      say(
        FindingLevel.fail,
        'The Android release build is signed with the debug key. Set up a release key: https://docs.flutter.dev/deployment/android#sign-the-app',
      );
    }
    _print(findings);
    final failed = findings.any((f) => f.level == FindingLevel.fail);
    out.writeln(
      failed
          ? 'Not ready to upload. Fix the lines marked FAIL, then run it again.'
          : 'Ready to build: flutter build ipa / flutter build appbundle.',
    );
    return failed ? 1 : 0;
  }

  Future<String?> _iosBundleId(Directory project) async {
    final file = File('${project.path}/ios/Runner.xcodeproj/project.pbxproj');
    if (!await file.exists()) return null;
    final ids = RegExp(r'PRODUCT_BUNDLE_IDENTIFIER = "?([^";]+)"?;')
        .allMatches(await file.readAsString())
        .map((m) => m.group(1)!)
        .where((id) => !id.endsWith('.RunnerTests'))
        .toSet();
    return ids.isEmpty ? null : ids.first;
  }

  Future<String?> _androidApplicationId(Directory project) async {
    for (final name in ['build.gradle.kts', 'build.gradle']) {
      final file = File('${project.path}/android/app/$name');
      if (!await file.exists()) continue;
      final match = RegExp(
        r'''applicationId\s*=?\s*["']([^"']+)["']''',
      ).firstMatch(await file.readAsString());
      if (match != null) return match.group(1);
    }
    return null;
  }

  /// False when the release build type signs with the debug key, as
  /// `flutter create` sets it up; null when it cannot be told.
  Future<bool?> _androidReleaseSigning(Directory project) async {
    for (final name in ['build.gradle.kts', 'build.gradle']) {
      final file = File('${project.path}/android/app/$name');
      if (!await file.exists()) continue;
      final text = await file.readAsString();
      final release = RegExp(
        r'release\s*\{[^}]*signingConfig\s*=?\s*signingConfigs\.(?:getByName\("(\w+)"\)|(\w+))',
        dotAll: true,
      ).firstMatch(text);
      if (release == null) return null;
      return (release.group(1) ?? release.group(2)) != 'debug';
    }
    return null;
  }
}

/// Keeps `zapbird.yaml` current as `zapbird start` begins: creates it for
/// a project that has none, and adds what newly imported packages need. It
/// never stops start; a problem is printed and start goes on.
Future<void> prepareProjectConfig(Directory project, StringSink out) async {
  try {
    final pubspec = File('${project.path}/pubspec.yaml');
    if (!pubspec.existsSync()) return;
    // Only a Flutter app has store files to describe.
    final spec = loadYaml(await pubspec.readAsString());
    final depends = spec is Map ? spec['dependencies'] : null;
    if (depends is! Map || !depends.containsKey('flutter')) return;
    final update = await updateConfig(project);
    if (update.created) {
      out.writeln(
        'Created $configFileName for your store build. Review the permissions before you ship (zapbird config check).',
      );
    } else if (update.added.isNotEmpty) {
      final named = [
        for (final id in update.added) PermissionCatalog.byId(id)?.title ?? id,
      ];
      out.writeln(
        'Added ${named.join(', ')} to $configFileName: your code now uses a package that needs it.',
      );
    }
  } on Object catch (error) {
    out.writeln('Could not update $configFileName: $error');
  }
}

/// One line for `zapbird doctor` about the store build, or null for a folder
/// that is not a Flutter app. It never fails doctor: the preview does not need
/// any of it.
Future<String?> storeBuildSummary(Directory project) async {
  try {
    final pubspec = File('${project.path}/pubspec.yaml');
    if (!pubspec.existsSync()) return null;
    final spec = loadYaml(await pubspec.readAsString());
    final depends = spec is Map ? spec['dependencies'] : null;
    if (depends is! Map || !depends.containsKey('flutter')) return null;
    final config = await ProjectConfig.read(project);
    if (config == null) {
      return 'no $configFileName yet; zapbird start creates it.';
    }
    final todo = [
      for (final p in config.permissions.values)
        if (p.placeholder) p.spec.id,
    ];
    return todo.isEmpty
        ? '$configFileName lists ${config.permissions.length} permissions. Run zapbird config check before you ship.'
        : 'write a reason for ${todo.join(', ')} in $configFileName before you ship.';
  } on Object catch (error) {
    return '$configFileName: $error';
  }
}
