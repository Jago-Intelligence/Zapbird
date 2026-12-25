import 'dart:io';
import 'package:zapbird_server/zapbird_server.dart';
import '../zapbird_cli.dart';
import 'help.dart';
import 'project/project_commands.dart';

typedef StartServer = Future<void> Function(List<String> args);

/// The `zapbird` command. Output and the pieces that touch the computer are
/// passed in, so every command can be run in a test.
final class ZapbirdCli {
  ZapbirdCli({
    StringSink? out,
    StringSink? err,
    SdkStore? store,
    Map<String, String>? environment,
    StartServer? startServer,
    FlutterToolchain? toolchain,
    PubGet? pubGet,
    Directory? currentDirectory,
    FlutterCreate? flutterCreate,
    SelfUpdate? selfUpdate,
    this.updateNotices = true,
    Future<int> Function(String executable, List<String> args)? spawn,
  }) : out = out ?? stdout,
       err = err ?? stderr,
       environment = environment ?? Platform.environment,
       _store = store,
       _start = startServer,
       _toolchain = toolchain,
       _pubGet = pubGet,
       _cwd = currentDirectory ?? Directory.current,
       _flutterCreate = flutterCreate,
       _selfUpdate = selfUpdate,
       _spawn = spawn,
       _real = out == null;

  final StringSink out;
  final StringSink err;
  final Map<String, String> environment;
  final SdkStore? _store;

  /// Replaces the real server in tests.
  final StartServer? _start;
  final FlutterToolchain? _toolchain;
  final PubGet? _pubGet;
  final Directory _cwd;
  final FlutterCreate? _flutterCreate;
  final SelfUpdate? _selfUpdate;
  final Future<int> Function(String executable, List<String> args)? _spawn;

  /// True for the real command line. Tests pass their own output, and then no
  /// update note is shown unless a [SelfUpdate] is given.
  final bool _real;

  /// Whether to tell people about a newer zapbird before start and doctor.
  final bool updateNotices;

  SelfUpdate get _updates => _selfUpdate ?? SelfUpdate();

  ProjectCommands get _project =>
      ProjectCommands(out: out, err: err, cwd: _cwd, create: _flutterCreate);

  SdkStore get _sdks => _store ?? SdkStore.standard(environment);

  /// Runs the command and returns the exit code.
  Future<int> run(List<String> args) async {
    try {
      if (args.isEmpty) {
        out.writeln(overview());
        return 0;
      }
      final command = args.first;
      final rest = args.skip(1).toList();
      if (command == '--version' || command == '-v' || command == 'version') {
        out.writeln('zapbird $cliVersion');
        return 0;
      }
      if (command == '--help' || command == '-h') {
        out.writeln(overview());
        return 0;
      }
      if (command == 'help') {
        return _help(rest);
      }
      if (rest.contains('--help') || rest.contains('-h')) {
        final text = helpFor(command);
        if (text == null) return _unknown(command);
        out.writeln(text);
        return 0;
      }
      if (command == 'start' || command == 'doctor') await _noteUpdate();
      return switch (command) {
        'upgrade' => await _upgrade(rest),
        'start' => await _startCommand(rest),
        'doctor' => await _doctor(rest),
        'versions' => await _versions(rest),
        'sdk' => await _sdk(rest),
        'init' => await _project.init(rest),
        'config' => await _project.config(rest),
        'create' => await _project.createProject(rest),
        'release' => await _project.release(rest),
        _ => _unknown(command),
      };
    } catch (error) {
      err.writeln(startupErrorMessage(error));
      return error is ArgumentError ? 64 : 1;
    }
  }

  /// One line on the error stream when a newer zapbird is available. It checks
  /// at most once a day, waits at most a second and a half, and never fails.
  Future<void> _noteUpdate() async {
    if (!updateNotices || (!_real && _selfUpdate == null)) return;
    if ((environment['ZAPBIRD_NO_UPDATE_CHECK'] ?? '').isNotEmpty) return;
    try {
      final home = environment['ZAPBIRD_HOME'];
      final user = environment['HOME'] ?? environment['USERPROFILE'];
      final folder = home != null && home.isNotEmpty
          ? home
          : user == null
          ? null
          : '$user/.zapbird';
      if (folder == null) return;
      final message = await UpdateNotice(
        update: _updates,
        stateFile: File('$folder/update-check.json'),
      ).message();
      if (message != null) err.writeln('$message\n');
    } on Object {
      // A note must never stop a command.
    }
  }

  /// `zapbird upgrade`: the program first, then the runner SDK.
  Future<int> _upgrade(List<String> rest) async {
    final check = rest.contains('--check');
    final extra = rest.where((a) => a != '--check');
    if (extra.isNotEmpty) {
      throw ArgumentError(
        'Unknown option "${extra.first}". Use zapbird upgrade [--check].',
      );
    }
    final update = _updates;
    out.writeln('zapbird ${update.version}: checking for a newer version...');
    CliRelease? release;
    try {
      release = await update.latest();
    } on Object catch (error) {
      err.writeln('Could not reach the update list: $error');
      return 1;
    }
    var replaced = false;
    if (release == null) {
      out.writeln(
        'No zapbird is published for this computer (${update.platform}).',
      );
    } else {
      final digest =
          release.version == null && File(update.executable).existsSync()
          ? await update.ownDigest()
          : null;
      if (!update.isNewer(release, ownDigest: digest)) {
        out.writeln('zapbird is up to date (${update.version}).');
      } else if (check) {
        out.writeln(
          'A newer zapbird is available: ${update.version} -> ${release.version ?? 'newer build'}. '
          'Run zapbird upgrade to install it.',
        );
        return 0;
      } else {
        out.writeln(
          'Downloading zapbird ${release.version ?? ''}'.trimRight() + '...',
        );
        try {
          await update.install(release);
        } on SelfUpdateException catch (error) {
          err.writeln(error.message);
          return 1;
        }
        out.writeln(
          'Checked the checksum and the publisher signature. '
          'zapbird is now ${release.version ?? 'the newest build'}.',
        );
        replaced = true;
      }
    }
    if (check) return 0;
    out.writeln('');
    out.writeln('Checking the runner SDK...');
    if (replaced) {
      // The new program does the SDK step, so it uses the new code.
      final spawn = _spawn ?? _runProgram;
      return spawn(update.executable, ['sdk', 'upgrade']);
    }
    return _sdk(['upgrade']);
  }

  static Future<int> _runProgram(String executable, List<String> args) async {
    final process = await Process.start(
      executable,
      args,
      mode: ProcessStartMode.inheritStdio,
    );
    return process.exitCode;
  }

  int _help(List<String> rest) {
    if (rest.isEmpty) {
      out.writeln(overview());
      return 0;
    }
    final text = helpFor(rest.first);
    if (text == null) return _unknown(rest.first);
    out.writeln(text);
    return 0;
  }

  int _unknown(String command) {
    final near = closestCommand(command);
    err.writeln(
      'Unknown command "$command".'
      '${near == null ? '' : ' Did you mean "$near"?'}\n'
      'Run zapbird help to see the commands.',
    );
    return 64;
  }

  Future<int> _sdk(List<String> rest) async {
    final before = {for (final sdk in await _sdks.list()) sdk.host};
    out.writeln(
      await runSdkCommand(rest, store: _sdks, environment: environment),
    );
    // What was just installed is what a start uses next. After an upgrade that found
    // nothing new, the newest one installed is, so an older one the phone matched
    // before does not keep being chosen.
    final command = rest.isEmpty ? '' : rest.first;
    if (command == 'install' || command == 'upgrade') {
      final all = await _sdks.list();
      final fresh = all.where((sdk) => !before.contains(sdk.host)).toList();
      if (fresh.isNotEmpty) {
        await _remember(await _latest(fresh));
      } else if (command == 'upgrade' && all.isNotEmpty) {
        await _remember(await _latest(all));
      }
    }
    return 0;
  }

  /// Chooses the runner SDK: the one named with --sdk, else the only one
  /// installed. Bytecode is used whenever an SDK is chosen and no mode was named.
  Future<List<String>> _withDefaults(List<String> args) async {
    final named = args.indexOf('--sdk');
    if (named >= 0) {
      if (named + 1 >= args.length) {
        throw ArgumentError('--sdk needs a name or runner build.');
      }
      final sdk = await _sdks.resolve(args[named + 1]);
      await _remember(sdk);
      args = [
        for (var i = 0; i < args.length; i++)
          if (i != named && i != named + 1) args[i],
        '--host-sdk',
        sdk.directory.path,
        if (!args.contains('--runtime')) ...['--runtime', 'bytecode'],
      ];
      out.writeln(
        'Using the bytecode runner SDK ${sdk.name} (runner build ${sdk.host.substring(0, 12)}).',
      );
    } else if (!args.contains('--runtime') &&
        !args.contains('--host-sdk') &&
        (environment['ZAPBIRD_HOST_SDK'] ?? '').isEmpty) {
      final all = await _sdks.list();
      if (all.isEmpty) {
        out.writeln(
          'No runner SDK is installed, so this uses full Flutter (kernel) mode. '
          'For the fast mode run: zapbird sdk install',
        );
      } else if (all.length > 1) {
        final sdk = await _preferred(all);
        out.writeln(
          'Using the bytecode runner SDK ${sdk.name} (runner build ${sdk.host.substring(0, 12)}). '
          '${all.length} are installed; if your phone runs another one, zapbird switches to it.',
        );
        args = [
          ...args,
          '--host-sdk',
          sdk.directory.path,
          '--runtime',
          'bytecode',
        ];
      } else {
        final sdk = all.single;
        out.writeln(
          'Using the bytecode runner SDK ${sdk.name} (runner build ${sdk.host.substring(0, 12)}).',
        );
        args = [...args, '--runtime', 'bytecode'];
      }
    }
    return withInstalledSdk(args, store: _sdks, environment: environment);
  }

  /// On a computer with no SDK yet, a start gets the newest one first.
  Future<void> _firstSdk(List<String> rest) async {
    if (_start != null ||
        rest.contains('--runtime') ||
        rest.contains('--host-sdk') ||
        rest.contains('--sdk') ||
        (environment['ZAPBIRD_HOST_SDK'] ?? '').isNotEmpty ||
        (await _sdks.list()).isNotEmpty) {
      return;
    }
    out.writeln('No runner SDK is installed yet. Getting the newest one…');
    try {
      out.writeln(
        await runSdkCommand(
          ['install'],
          store: _sdks,
          environment: environment,
          progress: out.writeln,
        ),
      );
    } on Object catch (error) {
      out.writeln(
        'Could not get it: ${error is SdkException ? error.message : error}',
      );
    }
  }

  Future<int> _startCommand(List<String> rest) async {
    await _firstSdk(rest);
    var args = await _withDefaults(rest);
    final options = ServerOptions.parse(args, environment: environment);
    await prepareProjectConfig(options.project, out);
    final start = _start;
    if (start != null) {
      await start(args);
      return 0;
    }
    // Only an SDK chosen here can be swapped for the phone's; one named with
    // --host-sdk or ZAPBIRD_HOST_SDK stays as it is.
    final chosen = rest.contains('--host-sdk') ? null : _hostSdk(args);
    var installed = chosen == null
        ? const <InstalledSdk>[]
        : await _sdks.list();
    DevelopmentCarry? carry;
    final tried = <String>{};
    while (true) {
      final current = _hostSdk(args);
      try {
        await runDevelopmentServer(
          args,
          carry: carry,
          switchRunner: (build) {
            final match = installed.where((s) => s.host.startsWith(build));
            if (match.isEmpty) {
              if (!tried.add(build)) return false;
              // The SDK for the phone's runner is fetched, then the server
              // starts again with it. One named with --host-sdk stays.
              if (chosen != null) return true;
              out.writeln(
                'Your phone runs runner build $build, and --host-sdk names '
                'another one. Start without --host-sdk and zapbird gets '
                'the SDK for it.',
              );
              return false;
            }
            // Any of its SDKs already serves that build.
            final serving = current == null
                ? null
                : Directory(current).absolute.path;
            return !match.any((s) => s.directory.absolute.path == serving);
          },
        );
        return 0;
      } on RunnerBuildMismatch catch (mismatch) {
        carry = mismatch.carry;
        if (!installed.any((s) => s.host.startsWith(mismatch.build))) {
          out.writeln(
            'Your phone runs runner build ${mismatch.build}. Getting the SDK for it…',
          );
          try {
            await runSdkCommand(
              ['install', '--build', mismatch.build],
              store: _sdks,
              environment: environment,
              progress: out.writeln,
            );
            installed = await _sdks.list();
          } on Object catch (error) {
            out.writeln(
              'Could not get the SDK for runner build ${mismatch.build}: '
              '${error is SdkException ? error.message : error}\n'
              'Install the runner that matches this computer, or try '
              'zapbird sdk upgrade later.',
            );
            continue;
          }
        }
        final sdk = await _latest([
          for (final s in installed)
            if (s.host.startsWith(mismatch.build)) s,
        ]);
        await _remember(sdk);
        out.writeln(
          'Using the bytecode runner SDK ${sdk.name} (runner build ${sdk.host.substring(0, 12)}).',
        );
        final at = args.indexOf('--host-sdk');
        args = [...args]..[at + 1] = sdk.directory.path;
      }
    }
  }

  String? _hostSdk(List<String> args) {
    final at = args.indexOf('--host-sdk');
    return at >= 0 && at + 1 < args.length ? args[at + 1] : null;
  }

  File get _lastRunner => File('${_sdks.root.path}/.last-runner');

  /// The SDK the phone last matched, else the one installed last.
  Future<InstalledSdk> _preferred(List<InstalledSdk> all) async {
    try {
      final last = (await _lastRunner.readAsString()).trim();
      final same = [
        for (final sdk in all)
          if (sdk.host == last) sdk,
      ];
      if (same.isNotEmpty) return _latest(same);
    } on FileSystemException {
      // Nothing remembered yet.
    }
    return _latest(all);
  }

  /// The newest SDK: the highest version, so patch 10 is after patch 9. Of equal versions, the
  /// one installed last. File times alone are not enough: an unpacked SDK can carry any time,
  /// even the same one as every other, and then the first in the list would win.
  Future<InstalledSdk> _latest(List<InstalledSdk> all) async {
    final times = {
      for (final sdk in all)
        sdk.name: (await File(
          '${sdk.directory.path}/sdk.json',
        ).stat()).modified,
    };
    final sorted = [...all]
      ..sort((a, b) {
        final byVersion = _compareVersions(a.version, b.version);
        if (byVersion != 0) return byVersion;
        final byTime = times[a.name]!.compareTo(times[b.name]!);
        return byTime != 0 ? byTime : a.name.compareTo(b.name);
      });
    return sorted.last;
  }

  /// Compares the numbers in two versions, such as `0.5.0-patch9` and `0.5.0-patch10`.
  static int _compareVersions(String a, String b) {
    List<int> numbers(String version) => [
      for (final part in RegExp(r'\d+').allMatches(version))
        int.parse(part.group(0)!),
    ];
    final x = numbers(a);
    final y = numbers(b);
    for (var i = 0; i < x.length || i < y.length; i++) {
      final p = i < x.length ? x[i] : 0;
      final q = i < y.length ? y[i] : 0;
      if (p != q) return p.compareTo(q);
    }
    return 0;
  }

  /// Remembers the runner build the phone uses, so the next start picks it.
  Future<void> _remember(InstalledSdk sdk) async {
    try {
      await _lastRunner.writeAsString(sdk.host);
    } on FileSystemException {
      // Only the choice next time is lost.
    }
  }

  Future<int> _doctor(List<String> rest) async {
    final fix = rest.contains('--fix');
    var args = [
      for (final arg in rest)
        if (arg != '--fix') arg,
    ];
    final hasProject =
        args.contains('--project') || File('lib/main.dart').existsSync();
    args = await _withDefaults(args);
    final options = ServerOptions.parse(args);
    if (fix && !options.bytecode) {
      err.writeln(
        'doctor --fix matches your packages to the runner, so it needs the '
        'bytecode runner SDK. Install one with zapbird sdk install.',
      );
      return 64;
    }
    var report = await inspectDevelopmentEnvironment(
      args,
      requireProject: hasProject,
      toolchain: _toolchain,
    );
    if (fix) {
      final host = await BytecodeHost.open(options.hostSdk!);
      out.writeln('Zapbird doctor --fix');
      final result = await fixPackageVersions(
        host,
        options.project,
        flutter: options.flutterExecutable,
        pubGet: _pubGet,
      );
      for (final line in result.lines) {
        out.writeln(line);
      }
      out.writeln('');
      report = await inspectDevelopmentEnvironment(
        args,
        requireProject: hasProject,
        toolchain: _toolchain,
      );
    }
    // Green for what is fine, yellow for a note, red for what must be fixed.
    final console = Console(out: out, err: err);
    out.writeln('Zapbird doctor');
    for (final check in report.checks) {
      final (label, level) = switch (check.level) {
        CheckLevel.pass => ('OK', LogLevel.success),
        CheckLevel.warning => ('NOTE', LogLevel.warning),
        CheckLevel.fail => ('FAIL', LogLevel.error),
      };
      out.writeln(
        '${console.paint(level, '[$label]')} ${check.name}: ${check.message}',
      );
    }
    final store = await storeBuildSummary(options.project);
    if (store != null) {
      out.writeln(
        '${console.paint(LogLevel.warning, '[NOTE]')} Store build: $store',
      );
    }
    final differs = report.checks.any(
      (c) => c.name == 'Package versions' && c.level == CheckLevel.fail,
    );
    out.writeln(
      report.ready
          ? console.paint(
              LogLevel.success,
              'Ready. Keep your phone on the same Wi-Fi, then run zapbird start.',
            )
          : console.paint(
              LogLevel.error,
              'Not ready. Fix the lines marked FAIL${differs && !fix ? ', or run zapbird doctor --fix for the package versions' : ''}, then run doctor again.',
            ),
    );
    return report.ready ? 0 : 1;
  }

  Future<int> _versions(List<String> given) async {
    final listPackages = given.contains('--packages');
    final rest = [
      for (final arg in given)
        if (arg != '--packages') arg,
    ];
    final values = <String, String>{};
    for (var i = 0; i < rest.length; i += 2) {
      if (i + 1 >= rest.length ||
          !{'--project', '--flutter'}.contains(rest[i])) {
        throw ArgumentError(
          'Use zapbird versions [--packages] [--project <folder>] [--flutter <path>].',
        );
      }
      values[rest[i]] = rest[i + 1];
    }
    final project = Directory(values['--project'] ?? _cwd.path);
    out.writeln('zapbird  $cliVersion');
    try {
      final build =
          await (_toolchain ??
                  FlutterCommandToolchain(
                    executable: values['--flutter'] ?? 'flutter',
                    timeout: const Duration(seconds: 20),
                  ))
              .describe();
      out.writeln(
        'Flutter     ${build.version} (engine ${build.engineRevision})',
      );
      out.writeln('Dart        ${build.dartVersion}');
    } catch (_) {
      out.writeln(
        'Flutter     not found. Install Flutter or pass --flutter <path>.',
      );
    }
    final store = _sdks;
    final installed = await store.list();
    BytecodeHost? current;
    if (installed.isEmpty) {
      out.writeln('Runner SDK  none installed. Run zapbird sdk install.');
    } else {
      out.writeln('Runner SDKs:');
      for (final sdk in installed) {
        String detail;
        try {
          final host = await store.open(sdk);
          current ??= host;
          detail =
              '${host.targetPlatform == 'android' ? 'Android' : 'iOS'} runner build ${sdk.host.substring(0, 12)}, ${host.bundled.length} packages built in';
        } on Object {
          detail =
              'runner build ${sdk.host.substring(0, 12)} (files unreadable)';
        }
        out.writeln('  ${sdk.name}  version ${sdk.version}  $detail');
      }
      out.writeln(
        'Your phone shows its build in the runner. It must match one of these builds.',
      );
      if (listPackages && current != null) {
        out.writeln(
          'Packages built into the runner (${current.bundled.length}):',
        );
        for (final entry in current.bundled.entries) {
          out.writeln('  ${entry.key} ${entry.value}');
        }
      }
    }
    if (File('${project.path}/pubspec.yaml').existsSync()) {
      out.writeln('Project     ${project.path}');
      if (current == null) {
        out.writeln('  No SDK to compare packages with.');
      } else {
        final found = await packageMismatches(current, project);
        if (found == null) {
          out.writeln('  Dependencies are not resolved. Run flutter pub get.');
        } else if (found.isEmpty) {
          out.writeln('  Every package the runner contains is at its version.');
        } else {
          out.writeln('  Packages that differ from the runner:');
          for (final m in found) {
            out.writeln(
              '    ${m.name}  project ${m.project}  runner ${m.runner}',
            );
          }
          out.writeln('  Run zapbird doctor --fix to set them.');
        }
      }
    }
    return 0;
  }
}
