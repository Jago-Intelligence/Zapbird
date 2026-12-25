import 'dart:async';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:yaml/yaml.dart';
import 'package:zapbird_protocol/zapbird_protocol.dart';

import 'flutter_toolchain.dart';
import 'frontend_server.dart';
import 'incremental_compiler.dart';
import 'kernel_bundle_builder.dart';
import 'kernel_bundle_source.dart';
import 'project_files.dart';

/// Starts the compiler that produces incremental updates.
typedef CompilerFactory =
    Future<IncrementalCompiler> Function({
      required Directory project,
      required FlutterBuild flutter,
      required File packages,
      required Directory workspace,
    });

Future<IncrementalCompiler> startFrontendServer({
  required Directory project,
  required FlutterBuild flutter,
  required File packages,
  required Directory workspace,
}) => FrontendServer.start(
  flutterRoot: flutter.root!,
  project: project,
  packages: packages,
  workspace: workspace,
);

final class _Update {
  _Update(this.sequence, this.digest, this.size);
  final int sequence;
  final String digest;
  final int size;
}

final class _CompileFailure implements Exception {
  const _CompileFailure(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Compiles an ordinary Flutter project and keeps it current.
///
/// The first build produces a bundle: the assets from the Flutter tool and the
/// program from the incremental compiler. After that, edits to Dart files are
/// recompiled in milliseconds into small updates the runner applies to the
/// running project. Anything else, such as a changed pubspec or asset, builds
/// a new bundle. A failed build leaves the previous state in place.
final class KernelProjectSource implements KernelBundleSource {
  KernelProjectSource._(
    this.root,
    this.name,
    this._toolchain,
    this._builder,
    this._compilerFactory,
    this.onDiagnostic,
  );

  final Directory root;
  final String name;
  final FlutterToolchain _toolchain;
  final KernelBundleBuilder _builder;
  final CompilerFactory? _compilerFactory;
  final void Function(String)? onDiagnostic;

  BuiltBundle? _bundle;
  IncrementalCompiler? _compiler;
  Directory? _workspace;
  ProjectFiles? _accepted;
  String? _attempted;
  String? _lastDiagnostic;
  bool _failed = false;
  String? _errorMessage;
  var _epoch = 0;
  final _updates = <_Update>[];
  var _sequence = 0;
  var _updateBytes = 0;
  Future<void>? _pending;
  Future<void> _lock = Future.value();
  var _changed = Completer<void>();

  /// Updates are replaced by a new bundle after this many bytes, so a runner
  /// that joins late does not replay a long history.
  static const _maxUpdateBytes = 64 * 1024 * 1024;

  static Future<KernelProjectSource> open(
    Directory directory, {
    FlutterToolchain toolchain = const FlutterCommandToolchain(),
    CompilerFactory? compiler = startFrontendServer,
    void Function(String)? onDiagnostic,
  }) async {
    final root = Directory(await directory.resolveSymbolicLinks());
    final pubspec = File('${root.path}/pubspec.yaml');
    if (!await pubspec.exists()) {
      throw StateError('Run this in a Flutter project: pubspec.yaml not found');
    }
    final Object? yaml;
    try {
      yaml = loadYaml(await pubspec.readAsString());
    } on YamlException {
      throw StateError('pubspec.yaml is not valid YAML');
    }
    final name = yaml is YamlMap ? yaml['name'] : null;
    final dependencies = yaml is YamlMap ? yaml['dependencies'] : null;
    if (name is! String || !RegExp(r'^[a-z][a-z0-9_]{0,63}$').hasMatch(name)) {
      throw StateError('pubspec.yaml needs a valid package name');
    }
    if (dependencies is! YamlMap || !dependencies.containsKey('flutter')) {
      throw StateError('This is not a Flutter project: no flutter dependency');
    }
    return KernelProjectSource._(
      root,
      name,
      toolchain,
      KernelBundleBuilder(toolchain),
      compiler,
      onDiagnostic,
    );
  }

  @override
  PreviewStatus get status => PreviewStatus.fromJson({
    'schemaVersion': 1,
    'digest': _bundle?.manifest.digest,
    'error': _failed ? 'compile_failed' : null,
  });

  @override
  Future<KernelBundleManifest?> currentManifest() async => _bundle?.manifest;

  @override
  Stream<List<int>> openFile(String digest) {
    final file = _bundle?.fileFor(digest);
    if (file == null) throw StateError('No such file in the current bundle');
    return file.openRead();
  }

  @override
  Future<KernelUpdateList?> updates() async {
    final bundle = _bundle;
    if (bundle == null) return null;
    return KernelUpdateList.fromJson({
      'schemaVersion': 1,
      'base': bundle.manifest.digest,
      'error': _failed ? 'compile_failed' : null,
      'errorMessage': _failed ? _errorMessage : null,
      'epoch': _epoch,
      'updates': [
        for (final update in _updates)
          {
            'sequence': update.sequence,
            'digest': update.digest,
            'size': update.size,
          },
      ],
    });
  }

  void _notify() {
    final waiting = _changed;
    _changed = Completer<void>();
    waiting.complete();
  }

  @override
  Future<KernelUpdateList?> waitForUpdates({
    required String base,
    required int after,
    required bool failed,
    required int epoch,
    required Duration timeout,
  }) async {
    final elapsed = Stopwatch()..start();
    while (true) {
      final list = await updates();
      if (list != null) {
        final latest = list.updates.isEmpty ? 0 : list.updates.last.sequence;
        if (list.base != base ||
            latest != after ||
            list.epoch != epoch ||
            (list.error != null) != failed) {
          return list;
        }
      }
      final remaining = timeout - elapsed.elapsed;
      if (remaining <= Duration.zero) return list;
      await _changed.future.timeout(remaining, onTimeout: () {});
    }
  }

  @override
  Stream<List<int>> openUpdate(String digest) {
    if (!_updates.any((update) => update.digest == digest)) {
      throw StateError('No such update');
    }
    return File('${_workspace!.path}/updates/$digest').openRead();
  }

  Future<T> _locked<T>(Future<T> Function() action) {
    final result = _lock.then((_) => action());
    _lock = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }

  /// Brings the bundle and updates up to date with the project. Overlapping
  /// calls share one pass.
  Future<void> refresh() => _pending ??= _locked(_refresh).whenComplete(() {
    _pending = null;
    _notify();
  });

  /// Asks runners to start the project again from the current bundle.
  void restart() {
    _epoch++;
    _notify();
  }

  @override
  Future<void> rebase() => _locked(_rebase).whenComplete(_notify);

  Future<void> _refresh() async {
    try {
      final files = await ProjectFiles.read(root);
      // A failed build is not retried until a file changes.
      if (files.fingerprint == _attempted) return;
      _attempted = files.fingerprint;
      final accepted = _accepted;
      final changes = accepted == null ? null : files.changesSince(accepted);
      if (changes != null && changes.isEmpty) {
        _accepted = files;
        _failed = false;
        return;
      }
      if (changes != null &&
          !changes.structural &&
          _compiler != null &&
          _bundle != null) {
        await _recompile(files, changes);
      } else {
        await _fullBuild(files);
      }
      _failed = false;
      _errorMessage = null;
      _lastDiagnostic = null;
    } catch (error) {
      _failed = true;
      final message = error.toString().replaceAll(
        RegExp(r'[\x00-\x08\x0b\x0c\x0e-\x1f\x7f-\x9f]'),
        ' ',
      );
      final bounded = message.length > 4000
          ? message.substring(0, 4000)
          : message;
      _errorMessage = bounded;
      if (bounded != _lastDiagnostic) {
        _lastDiagnostic = bounded;
        onDiagnostic?.call(bounded);
      }
      if (_bundle == null) rethrow;
    }
  }

  Future<Directory> _work() async {
    final existing = _workspace;
    if (existing != null) return existing;
    final directory = await Directory.systemTemp.createTemp('zapbird_fes_');
    await Directory('${directory.path}/updates').create();
    return _workspace = directory;
  }

  Future<IncrementalCompiler?> _startCompiler(FlutterBuild flutter) async {
    final existing = _compiler;
    if (existing != null) return existing;
    final factory = _compilerFactory;
    if (factory == null || flutter.root == null) return null;
    final packages = await findPackageConfig(root);
    if (packages == null) return null;
    try {
      return _compiler = await factory(
        project: root,
        flutter: flutter,
        packages: packages,
        workspace: await _work(),
      );
    } catch (error) {
      onDiagnostic?.call(
        'Hot reload is unavailable, so each save rebuilds the project: $error',
      );
      return null;
    }
  }

  Future<File> _compileAll(IncrementalCompiler compiler) async {
    final output = await compiler.compile();
    if (output.failed) {
      await compiler.reject();
      throw _CompileFailure(output.errors.join('\n'));
    }
    return output.file;
  }

  Future<void> _fullBuild(ProjectFiles files) async {
    final flutter = await _toolchain.describe();
    IncrementalCompiler? compiler;
    final built = await _builder.build(
      root,
      compileKernel: () async {
        await _compiler?.close();
        _compiler = null;
        compiler = await _startCompiler(flutter);
        final current = compiler;
        if (current == null) return null;
        await current.reset();
        return _compileAll(current);
      },
    );
    await compiler?.accept();
    await _adopt(built, files);
  }

  Future<void> _rebase() async {
    final compiler = _compiler;
    final bundle = _bundle;
    if (compiler == null || bundle == null) {
      _accepted = null;
      _attempted = null;
      await _refresh();
      return;
    }
    final files = await ProjectFiles.read(root);
    await compiler.reset();
    final kernel = await _compileAll(compiler);
    final built = await _builder.replaceKernel(bundle, kernel);
    await compiler.accept();
    _attempted = files.fingerprint;
    await _adopt(built, files);
    _failed = false;
  }

  Future<void> _recompile(ProjectFiles files, ProjectChanges changes) async {
    final compiler = _compiler!;
    final output = await compiler.recompile([
      for (final path in changes.dart) Uri.file(path),
    ]);
    if (output.failed) {
      await compiler.reject();
      throw _CompileFailure(output.errors.join('\n'));
    }
    final workspace = await _work();
    final staged = File('${workspace.path}/updates/incoming');
    await output.file.copy(staged.path);
    final digest = (await sha256.bind(staged.openRead()).first).toString();
    final size = await staged.length();
    await staged.rename('${workspace.path}/updates/$digest');
    await compiler.accept();
    _accepted = files;
    _updates.add(_Update(++_sequence, digest, size));
    _updateBytes += size;
    if (_updates.length >= ProtocolLimits.maxUpdates ||
        _updateBytes > _maxUpdateBytes) {
      await _rebase();
    }
  }

  Future<void> _adopt(BuiltBundle built, ProjectFiles files) async {
    final previous = _bundle;
    _bundle = built;
    _accepted = files;
    _updates.clear();
    _sequence = 0;
    _updateBytes = 0;
    final workspace = _workspace;
    if (workspace != null) {
      final updates = Directory('${workspace.path}/updates');
      if (await updates.exists()) await updates.delete(recursive: true);
      await updates.create();
    }
    await previous?.delete();
  }

  Future<void> close() async {
    await _compiler?.close();
    _compiler = null;
    await _bundle?.delete();
    _bundle = null;
    try {
      await _workspace?.delete(recursive: true);
    } on FileSystemException {}
  }
}
