import 'dart:async';
import 'dart:convert';
import 'dart:io';
import '../portable_path.dart';

/// The Flutter SDK build the project is compiled with.
final class FlutterBuild {
  const FlutterBuild(
    this.version,
    this.engineRevision, {
    this.dartVersion = '0.0.0',
    this.root,
  });
  final String version;
  final String engineRevision;

  /// The Dart SDK that comes with it.
  final String dartVersion;

  /// Where the SDK is installed, when known.
  final String? root;
}

/// Runs the Flutter command line tool. Kept behind an interface so tests do not
/// need an SDK.
abstract interface class FlutterToolchain {
  Future<FlutterBuild> describe();

  /// Compiles [project] in debug mode and writes the asset bundle, which
  /// contains the kernel program, into [output].
  Future<void> buildBundle(Directory project, Directory output);
}

final class FlutterCommandException implements Exception {
  const FlutterCommandException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Uses the `flutter` executable. It runs without a shell, with the project as
/// its working directory, and its output is bounded.
final class FlutterCommandToolchain implements FlutterToolchain {
  const FlutterCommandToolchain({
    this.executable = 'flutter',
    this.timeout = const Duration(minutes: 5),
  });
  final String executable;
  final Duration timeout;

  static const _maxOutput = 64 * 1024;

  Future<String> _run(List<String> args, {Directory? directory}) async {
    final Process process;
    final tool = resolveExecutable(executable);
    try {
      process = await Process.start(
        tool.executable,
        args,
        workingDirectory: directory?.path,
        // Only Windows's .bat files need it; arguments are quoted for it.
        runInShell: tool.shell,
      );
    } on ProcessException {
      throw FlutterCommandException(
        'Could not start "$executable". Install Flutter or pass --flutter.',
      );
    }
    final out = <int>[];
    void keep(List<int> chunk) {
      if (out.length < _maxOutput) {
        out.addAll(chunk.take(_maxOutput - out.length));
      }
    }

    final done = Future.wait([
      process.stdout.forEach(keep),
      process.stderr.forEach(keep),
    ]);
    final code = await process.exitCode.timeout(
      timeout,
      onTimeout: () {
        process.kill(ProcessSignal.sigkill);
        throw FlutterCommandException('flutter ${args.first} timed out');
      },
    );
    await done;
    final text = utf8.decode(out, allowMalformed: true);
    if (code != 0) throw FlutterCommandException(text.trim());
    return text;
  }

  @override
  Future<FlutterBuild> describe() async {
    // Flutter writes the answer to `flutter --version` into its cache. Reading
    // it saves starting the tool; when it cannot be found, the tool is asked.
    final cached = await _cachedVersion();
    if (cached != null) return cached;
    final text = await _run(['--version', '--machine']);
    final start = text.indexOf('{');
    final json = jsonDecode(text.substring(start));
    if (json is! Map ||
        json['frameworkVersion'] is! String ||
        json['engineRevision'] is! String ||
        json['dartSdkVersion'] is! String) {
      throw const FlutterCommandException('Unrecognised flutter --version');
    }
    return FlutterBuild(
      json['frameworkVersion'] as String,
      json['engineRevision'] as String,
      dartVersion: json['dartSdkVersion'] as String,
      root: json['flutterRoot'] is String
          ? json['flutterRoot'] as String
          : null,
    );
  }

  Future<FlutterBuild?> _cachedVersion() async {
    try {
      final tool = await _locate(resolveExecutable(executable).executable);
      if (tool == null) return null;
      final bin = tool.parent;
      if (bin.uri.pathSegments.where((p) => p.isNotEmpty).last != 'bin') {
        return null;
      }
      final file = File('${bin.path}/cache/flutter.version.json');
      if (!await file.exists()) return null;
      final json = jsonDecode(await file.readAsString());
      if (json is! Map ||
          json['frameworkVersion'] is! String ||
          json['engineRevision'] is! String ||
          json['dartSdkVersion'] is! String) {
        return null;
      }
      // A cache older than the tool itself may describe an earlier version.
      if ((await file.stat()).modified.isBefore(
        (await File('${bin.path}/internal/engine.version').stat()).modified,
      )) {
        return null;
      }
      return FlutterBuild(
        json['frameworkVersion'] as String,
        json['engineRevision'] as String,
        dartVersion: json['dartSdkVersion'] as String,
        root: bin.parent.path,
      );
    } on Object {
      return null;
    }
  }

  /// The real file [name] runs: itself when it names a path, else the first
  /// match on PATH.
  static Future<File?> _locate(String name) async {
    if (name.contains(Platform.pathSeparator)) {
      final file = File(name);
      return await file.exists()
          ? File(await file.resolveSymbolicLinks())
          : null;
    }
    final path = Platform.environment['PATH'] ?? '';
    for (final folder in path.split(Platform.isWindows ? ';' : ':')) {
      if (folder.isEmpty) continue;
      final file = File('$folder${Platform.pathSeparator}$name');
      if (await file.exists()) return File(await file.resolveSymbolicLinks());
    }
    return null;
  }

  /// Writes the project's assets, with no program, into [output].
  Future<void> buildAssets(Directory project, Directory output) async {
    // The assets come from the pubspec, not from the code. Pointing the tool at
    // an empty program keeps it from compiling the app and the framework with
    // it, which on a first run is most of the time this takes.
    final target = File('${output.path}.main.dart');
    await target.writeAsString('void main() {}\n');
    try {
      await _run([
        'build',
        'bundle',
        '--release',
        '--no-pub',
        '--target-platform=android-arm64',
        '--target=${target.path}',
        '--asset-dir=${output.path}',
      ], directory: project);
    } finally {
      await target.delete().catchError((Object _) => target);
    }
  }

  @override
  Future<void> buildBundle(Directory project, Directory output) async {
    await _run([
      'build',
      'bundle',
      '--debug',
      '--no-pub',
      '--asset-dir=${output.path}',
    ], directory: project);
  }
}
