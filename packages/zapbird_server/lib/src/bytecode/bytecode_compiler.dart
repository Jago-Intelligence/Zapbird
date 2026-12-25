import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import '../kernel/project_files.dart';
import 'bytecode_host.dart';
import 'compile_hints.dart';
import 'package_alignment.dart';

/// The project could not be turned into bytecode. [message] is shown on the
/// computer; the phone only learns that the compile failed.
base class BytecodeCompileException implements Exception {
  const BytecodeCompileException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// A module and, when asked for and possible, the patch made with it.
final class CompiledWithPatch {
  const CompiledWithPatch(this.module, this.patch, this.problem);
  final Uint8List module;
  final Uint8List? patch;

  /// Why there is no patch, when it was asked for.
  final String? problem;
}

/// The compiler cannot turn these bodies into a patch. The project may still
/// build; the runner has to load it again.
final class BytecodePatchUnsupported extends BytecodeCompileException {
  const BytecodePatchUnsupported(super.message);
}

abstract interface class BytecodeCompiler {
  /// Compiles [package], the Flutter project in [project], into bytecode.
  /// [work] is a scratch folder the compiler may write into. [module] names this
  /// compile. A runner can only load a library once, so two modules loaded into
  /// the same runner must have different names.
  Future<Uint8List> compile({
    required Directory project,
    required String package,
    required Directory work,
    required String module,
    Map<String, String> defines,

    /// Dart files, as file URIs, that changed since the last compile. A compiler
    /// that keeps state uses them to recompile only what it must.
    List<String> changed,
  });

  /// Compiles only the bodies of [members] of the current sources into a patch
  /// for the module named [rootModule], which is what a runner has loaded. The
  /// patch refers to that module's declarations by name and carries the new
  /// bodies as functions of its own, named [module]. Throws
  /// [BytecodePatchUnsupported] when a body cannot be expressed that way.
  Future<Uint8List> compilePatch({
    required Directory project,
    required String package,
    required Directory work,
    required String module,
    required String rootModule,
    required List<Map<String, String>> members,
    Map<String, String> defines,
  });

  /// [compile], and in the same pass a patch for the module named [patchRoot]
  /// with the bodies of [patchMembers] (see [compilePatch]). A compiler that
  /// cannot do both at once returns no patch.
  Future<CompiledWithPatch> compileWithPatch({
    required Directory project,
    required String package,
    required Directory work,
    required String module,
    required String patchRoot,
    required String patchModule,
    required List<Map<String, String>> patchMembers,
    Map<String, String> defines,
    List<String> changed,
  });

  /// Forgets what the compiler kept, so the next compile starts from nothing.
  Future<void> restart();

  /// Stops anything the compiler keeps running.
  Future<void> close();
}

/// Compiles with the compiler pinned by the host, validating the result against
/// the host's interface. Nothing in the project is changed.
final class PinnedBytecodeCompiler implements BytecodeCompiler {
  PinnedBytecodeCompiler(
    this.host, {
    this.timeout = const Duration(minutes: 2),
    this.maxDiagnostics = 12,
  });
  final BytecodeHost host;
  final Duration timeout;

  /// How many compiler errors to report. A project has few; a probe of many
  /// packages has more.
  final int maxDiagnostics;

  static const _maxOutput = 256 * 1024;

  @override
  Future<Uint8List> compile({
    required Directory project,
    required String package,
    required Directory work,
    required String module,
    Map<String, String> defines = const {},
    List<String> changed = const [],
  }) async {
    final staged = await stageProject(host, project, package, work);
    final packages = staged.packages;
    final entry = staged.entry;
    final output = File('${work.path}/app.bytecode');
    if (await output.exists()) await output.delete();
    // Keys go in a private file for the compiler, never on its command line.
    final definesFile = File('${work.path}/defines.json');
    if (defines.isNotEmpty) {
      await definesFile.writeAsString(jsonEncode(defines));
      if (!Platform.isWindows) {
        await Process.run('chmod', ['600', definesFile.path]);
      }
    }
    try {
      return await _run(
        host,
        work,
        packages,
        entry,
        output,
        module,
        definesFile,
        defines.isNotEmpty,
      );
    } finally {
      if (await definesFile.exists()) await definesFile.delete();
    }
  }

  @override
  Future<CompiledWithPatch> compileWithPatch({
    required Directory project,
    required String package,
    required Directory work,
    required String module,
    required String patchRoot,
    required String patchModule,
    required List<Map<String, String>> patchMembers,
    Map<String, String> defines = const {},
    List<String> changed = const [],
  }) async => CompiledWithPatch(
    await compile(
      project: project,
      package: package,
      work: work,
      module: module,
      defines: defines,
      changed: changed,
    ),
    null,
    'The one-shot compiler makes patches on request.',
  );

  @override
  Future<Uint8List> compilePatch({
    required Directory project,
    required String package,
    required Directory work,
    required String module,
    required String rootModule,
    required List<Map<String, String>> members,
    Map<String, String> defines = const {},
  }) async {
    final staged = await stageProject(host, project, package, work);
    final output = File('${work.path}/patch.bytecode');
    if (await output.exists()) await output.delete();
    final list = File('${work.path}/patch-members.json');
    await list.writeAsString(jsonEncode(members));
    final definesFile = File('${work.path}/defines.json');
    if (defines.isNotEmpty) {
      await definesFile.writeAsString(jsonEncode(defines));
      if (!Platform.isWindows) {
        await Process.run('chmod', ['600', definesFile.path]);
      }
    }
    try {
      return await _run(
        host,
        work,
        staged.packages,
        staged.entry,
        output,
        module,
        definesFile,
        defines.isNotEmpty,
        patch: ['--patch-root-id', rootModule, '--patch-members', list.path],
      );
    } finally {
      if (await definesFile.exists()) await definesFile.delete();
    }
  }

  @override
  Future<void> restart() async {}

  @override
  Future<void> close() async {}

  Future<Uint8List> _run(
    BytecodeHost host,
    Directory work,
    File packages,
    File entry,
    File output,
    String module,
    File definesFile,
    bool hasDefines, {
    List<String> patch = const [],
  }) async {
    final process = await Process.start(host.runtime.path, [
      '--disable-dart-dev',
      host.moduleCompiler.path,
      '--module-id',
      module,
      ...patch,
      '--target',
      'flutter',
      '--packages',
      packages.path,
      '-Ddart.vm.profile=false',
      '-Ddart.vm.product=true',
      '--platform',
      host.platform.path,
      '--import-dill',
      host.kernel.path,
      '--validate',
      host.interface.uri.toString(),
      if (hasDefines) ...['--defines-file', definesFile.path],
      '--output',
      output.path,
      entry.uri.toString(),
    ], workingDirectory: work.path);
    final log = StringBuffer();
    void collect(Stream<List<int>> stream) {
      stream.transform(utf8.decoder).listen((text) {
        if (log.length < _maxOutput) log.write(text);
      });
    }

    collect(process.stdout);
    collect(process.stderr);
    final int code;
    try {
      code = await process.exitCode.timeout(timeout);
    } on TimeoutException {
      process.kill(ProcessSignal.sigkill);
      throw const BytecodeCompileException('The compiler took too long.');
    }
    if (code == 66 && patch.isNotEmpty) {
      throw BytecodePatchUnsupported(log.toString().trim());
    }
    if (code != 0 || !await output.exists()) {
      throw BytecodeCompileException(
        _diagnostics(log.toString(), code, maxDiagnostics),
      );
    }
    return Uint8List.fromList(await output.readAsBytes());
  }
}

/// The files a compiler needs next to the project: the package configuration that
/// puts the runner's own packages in place of the project's, and the entry that
/// starts the project. Files are written only when their content changed, so a
/// compiler that keeps state does not see them change.
Future<({File packages, File entry})> stageProject(
  BytecodeHost host,
  Directory project,
  String package,
  Directory work,
) async {
  final config = await findPackageConfig(project);
  if (config == null) {
    throw BytecodeCompileException(
      'Dependencies are unresolved. Run flutter pub get in ${project.path}.',
    );
  }
  final Map<String, Object?> theirs;
  final Map<String, Object?> runner;
  try {
    theirs = (jsonDecode(await config.readAsString()) as Map)
        .cast<String, Object?>();
    runner = (jsonDecode(await host.packages.readAsString()) as Map)
        .cast<String, Object?>();
  } on Object {
    throw const BytecodeCompileException(
      'Package configuration is invalid. Run flutter pub get to recreate it.',
    );
  }
  final aligned = alignPackages(
    project: theirs,
    projectBase: config.uri,
    runner: runner,
    host: host,
  );
  if (aligned.mismatches.isNotEmpty) {
    throw BytecodeCompileException(aligned.mismatches.join('\n'));
  }
  final packages = File('${work.path}/packages.json');
  await _writeIfChanged(packages, jsonEncode(aligned.config));
  final entry = File('${work.path}/entry.dart');
  await _writeIfChanged(
    entry,
    "import 'package:$package/main.dart' as application;\n\n"
    "@pragma('dyn-module:entry-point')\n"
    'Future<Object?> dynamicModuleEntrypoint() async {\n'
    '  await Future<void>.sync(application.main);\n'
    "  return 'zapbird:application-started';\n"
    '}\n',
  );
  return (packages: packages, entry: entry);
}

Future<void> _writeIfChanged(File file, String content) async {
  if (await file.exists() && await file.readAsString() == content) return;
  await file.writeAsString(content);
}

/// The error lines of the compiler's output, with the code they point at.
String _diagnostics(String log, int code, int limit) {
  final lines = log.split('\n');
  final found = <String>[];
  for (var i = 0; i < lines.length && found.length < limit; i++) {
    if (!lines[i].contains('Error:')) continue;
    final next = <String>[lines[i].trim()];
    // The compiler follows an error with a hint and the line of code.
    for (var j = i + 1; j < lines.length && j <= i + 3; j++) {
      if (lines[j].contains('Error:')) break;
      if (lines[j].trim().isNotEmpty) next.add(lines[j].trimRight());
    }
    final hint = hintFor(next.join('\n'));
    if (hint != null) next.add('  Hint: $hint');
    found.add(next.join('\n'));
  }
  if (found.isEmpty) {
    return 'The compiler failed (exit $code).${log.trim().isEmpty ? '' : '\n${log.trim()}'}';
  }
  final packages = packagesIn(found);
  final head = packages.isEmpty
      ? ''
      : 'These errors involve: ${packages.join(', ')}\n';
  return '$head${found.join('\n')}';
}

/// Starts the process a [ResidentBytecodeCompiler] talks to. A test supplies its
/// own.
typedef WorkerLauncher =
    Future<Process> Function(BytecodeHost host, List<String> arguments);

Future<Process> _launchResident(BytecodeHost host, List<String> arguments) =>
    Process.start(host.runtime.path, [
      '--disable-dart-dev',
      host.residentCompiler.path,
      ...arguments,
    ]);

/// Compiles with a compiler that stays running between saves.
///
/// The first compile starts it and loads the platform and the runner's host, which
/// takes most of a second. After that a save recompiles the files that changed and
/// writes the module, which for an ordinary project takes tens of milliseconds. It
/// produces the same bytecode as [PinnedBytecodeCompiler] for the same sources.
///
/// The compiler is started again when something it was started with changes (the
/// packages, the defines, the entry), when it fails in a way it cannot recover from,
/// and when it stops answering.
final class ResidentBytecodeCompiler implements BytecodeCompiler {
  ResidentBytecodeCompiler(
    this.host, {
    this.timeout = const Duration(minutes: 2),
    this.maxDiagnostics = 12,
    WorkerLauncher? launcher,
  }) : _launcher = launcher ?? _launchResident;
  final BytecodeHost host;
  final Duration timeout;
  final int maxDiagnostics;
  final WorkerLauncher _launcher;

  /// How long the last compile took inside the compiler, and how much of that was
  /// the front end. Null before the first.
  ({int total, int frontEnd})? lastTimings;

  _Worker? _worker;
  Future<void> _queue = Future.value();
  var _requests = 0;
  var _closed = false;

  /// How many times a compiler was started. A test reads it.
  int get starts => _starts;
  var _starts = 0;

  @override
  Future<Uint8List> compile({
    required Directory project,
    required String package,
    required Directory work,
    required String module,
    Map<String, String> defines = const {},
    List<String> changed = const [],
  }) {
    // One compile at a time: the compiler holds the state of the last one.
    return _queued(
      () => _compile(project, package, work, module, defines, changed),
    ).then((compiled) => compiled.module);
  }

  Future<CompiledWithPatch> _queued(Future<CompiledWithPatch> Function() run) {
    final result = _queue.then((_) => run());
    _queue = result.then((_) {}, onError: (Object _) {});
    return result;
  }

  @override
  Future<CompiledWithPatch> compileWithPatch({
    required Directory project,
    required String package,
    required Directory work,
    required String module,
    required String patchRoot,
    required String patchModule,
    required List<Map<String, String>> patchMembers,
    Map<String, String> defines = const {},
    List<String> changed = const [],
  }) => _queued(
    () => _compile(project, package, work, module, defines, changed, {
      'root': patchRoot,
      'module': patchModule,
      'members': patchMembers,
    }),
  );

  Future<CompiledWithPatch> _compile(
    Directory project,
    String package,
    Directory work,
    String module,
    Map<String, String> defines,
    List<String> changed, [
    Map<String, Object?>? patch,
  ]) async {
    if (_closed)
      throw const BytecodeCompileException('The compiler is closed.');
    final staged = await stageProject(host, project, package, work);
    final key = [
      sha256.convert(await staged.packages.readAsBytes()),
      sha256.convert(utf8.encode(jsonEncode(defines))),
      staged.entry.path,
    ].join('|');
    final output = File('${work.path}/app.bytecode');
    final patchOutput = File('${work.path}/patch-resident.bytecode');
    for (var attempt = 0; ; attempt++) {
      final worker = await _ensure(key, staged, defines, work);
      if (output.existsSync()) output.deleteSync();
      if (patchOutput.existsSync()) patchOutput.deleteSync();
      final Map<String, Object?>? reply;
      try {
        reply = await worker.request({
          'id': ++_requests,
          'module': module,
          'output': output.path,
          'changed': changed,
          if (patch != null) 'patch': {...patch, 'output': patchOutput.path},
        }, timeout);
      } on TimeoutException {
        await _stop();
        throw const BytecodeCompileException('The compiler took too long.');
      }
      if (reply != null && reply['ok'] == true && output.existsSync()) {
        final total = reply['milliseconds'];
        final front = reply['frontEndMilliseconds'];
        if (total is int && front is int) {
          lastTimings = (total: total, frontEnd: front);
        }
        final module = Uint8List.fromList(await output.readAsBytes());
        if (patch == null) return CompiledWithPatch(module, null, null);
        final made = reply['patch'];
        if (made is Map && made['ok'] == true && patchOutput.existsSync()) {
          return CompiledWithPatch(
            module,
            Uint8List.fromList(await patchOutput.readAsBytes()),
            null,
          );
        }
        return CompiledWithPatch(
          module,
          null,
          made is Map ? '${made['problem']}' : 'No patch was made.',
        );
      }
      if (reply != null && reply['fatal'] != true) {
        final messages = (reply['messages'] as List? ?? const []).join('\n');
        throw BytecodeCompileException(
          _diagnostics(messages, 1, maxDiagnostics),
        );
      }
      // The compiler died or reported that it cannot go on. Its state is gone, so a
      // new one compiles everything once. A second failure is the project's.
      final detail = reply == null
          ? worker.errors
          : (reply['messages'] as List? ?? const []).join('\n');
      await _stop();
      if (attempt >= 1) {
        throw BytecodeCompileException(
          'The compiler stopped unexpectedly.${detail.isEmpty ? '' : '\n$detail'}',
        );
      }
    }
  }

  Future<_Worker> _ensure(
    String key,
    ({File packages, File entry}) staged,
    Map<String, String> defines,
    Directory work,
  ) async {
    final current = _worker;
    if (current != null && current.key == key && !current.exited) {
      return current;
    }
    await _stop();
    final definesFile = File('${work.path}/defines.json');
    if (defines.isNotEmpty) {
      // Keys go in a private file, never on a command line.
      await definesFile.writeAsString(jsonEncode(defines));
      if (!Platform.isWindows) {
        await Process.run('chmod', ['600', definesFile.path]);
      }
    }
    _starts++;
    final process = await _launcher(host, [
      '--platform',
      host.platform.path,
      '--packages',
      staged.packages.path,
      '--import-dill',
      host.kernel.path,
      '--validate',
      host.interface.uri.toString(),
      '--target',
      'flutter',
      '--entry',
      staged.entry.path,
      '-Ddart.vm.profile=false',
      '-Ddart.vm.product=true',
      if (defines.isNotEmpty) ...['--defines-file', definesFile.path],
    ]);
    final worker = _Worker(process, key);
    _worker = worker;
    try {
      final ready = await worker.read(timeout);
      if (ready == null || ready['ready'] != true) {
        final errors = worker.errors;
        await _stop();
        throw BytecodeCompileException(
          'The compiler did not start.${errors.isEmpty ? '' : '\n$errors'}',
        );
      }
    } on TimeoutException {
      await _stop();
      throw const BytecodeCompileException(
        'The compiler took too long to start.',
      );
    } finally {
      // It has read its keys by now.
      if (await definesFile.exists()) await definesFile.delete();
    }
    return worker;
  }

  Future<void> _stop() async {
    final worker = _worker;
    _worker = null;
    await worker?.stop();
  }

  /// A patch compiles the whole project once in a process of its own: it is
  /// asked for only when a save can be applied in place, and it must not disturb
  /// the compiler that stays running.
  @override
  Future<Uint8List> compilePatch({
    required Directory project,
    required String package,
    required Directory work,
    required String module,
    required String rootModule,
    required List<Map<String, String>> members,
    Map<String, String> defines = const {},
  }) =>
      PinnedBytecodeCompiler(
        host,
        timeout: timeout,
        maxDiagnostics: maxDiagnostics,
      ).compilePatch(
        project: project,
        package: package,
        work: work,
        module: module,
        rootModule: rootModule,
        members: members,
        defines: defines,
      );

  @override
  Future<void> restart() async {
    await _queue;
    await _stop();
  }

  @override
  Future<void> close() async {
    _closed = true;
    await _queue;
    await _stop();
  }
}

/// A running compiler process and its line-by-line answers.
final class _Worker {
  _Worker(this.process, this.key) {
    process.stdout
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen(
          (line) {
            _lines.add(line);
            _wake();
          },
          onDone: () {
            _done = true;
            _wake();
          },
        );
    process.stderr.transform(utf8.decoder).listen((text) {
      if (_errors.length < 8192) _errors.write(text);
    });
    process.exitCode.then((_) {
      exited = true;
      _done = true;
      _wake();
    });
    // The process may be gone before anyone writes to it.
    process.stdin.done.then((_) {}, onError: (Object _) {});
  }
  final Process process;
  final String key;
  final _lines = <String>[];
  final _errors = StringBuffer();
  Completer<void>? _signal;
  var _done = false;
  bool exited = false;

  String get errors => _errors.toString().trim();

  void _wake() {
    final signal = _signal;
    _signal = null;
    if (signal != null && !signal.isCompleted) signal.complete();
  }

  /// The next answer, or null if the process ended first.
  Future<Map<String, Object?>?> read(Duration timeout) async {
    final deadline = DateTime.now().add(timeout);
    while (_lines.isEmpty) {
      if (_done) return null;
      final left = deadline.difference(DateTime.now());
      if (left <= Duration.zero) throw TimeoutException('compiler');
      final signal = _signal = Completer<void>();
      await signal.future.timeout(left);
    }
    final line = _lines.removeAt(0);
    final Object? decoded;
    try {
      decoded = jsonDecode(line);
    } on FormatException {
      return null;
    }
    return decoded is Map ? decoded.cast<String, Object?>() : null;
  }

  Future<Map<String, Object?>?> request(
    Map<String, Object?> body,
    Duration timeout,
  ) async {
    if (exited) return null;
    try {
      process.stdin.writeln(jsonEncode(body));
      await process.stdin.flush();
    } on Object {
      return null;
    }
    final reply = await read(timeout);
    if (reply != null && reply['id'] != body['id'] && reply['fatal'] != true) {
      return null;
    }
    return reply;
  }

  Future<void> stop() async {
    try {
      await process.stdin.close();
    } on Object {}
    process.kill();
    try {
      await process.exitCode.timeout(const Duration(seconds: 2));
    } on TimeoutException {
      process.kill(ProcessSignal.sigkill);
    }
  }
}
