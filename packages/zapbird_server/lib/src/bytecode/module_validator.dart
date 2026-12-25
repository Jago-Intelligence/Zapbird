import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import '../portable_path.dart';

/// Decides whether a compiled module may be offered as an in-place patch.
///
/// The VM's bytecode loader aborts the whole process on a malformed module, and
/// a digest only shows the bytes arrived as sent. So a module is loaded once in
/// a throwaway process first; the runner's VM only ever sees modules that
/// survived that.
abstract interface class PatchModuleValidator {
  /// [modules] are loaded in order: the module the runner runs, then the patch.
  Future<bool> accepts(List<Uint8List> modules);

  /// Stops anything kept running between checks.
  Future<void> close();
}

/// Loads the module in a helper process built from the same VM as the runner's.
/// Anything but a clean exit that reports the load is a rejection: a crash, a
/// signal, a timeout, an error or no answer.
final class ProcessModuleValidator implements PatchModuleValidator {
  ProcessModuleValidator({
    required this.executable,
    required this.arguments,
    this.timeout = const Duration(seconds: 20),
    this.confirmation = 'LOADED',
  });
  final String executable;

  /// The helper's command line for the modules stored at the given paths.
  final List<String> Function(List<String> paths) arguments;
  final Duration timeout;
  final String confirmation;

  @override
  Future<void> close() async {}

  @override
  Future<bool> accepts(List<Uint8List> modules) async {
    final directory = await Directory.systemTemp.createTemp('zapbird_module_');
    try {
      final paths = <String>[];
      for (var i = 0; i < modules.length; i++) {
        final file = File('${directory.path}/module$i.bytecode');
        await file.writeAsBytes(modules[i], flush: true);
        paths.add(file.path);
      }
      final Process process;
      try {
        process = await Process.start(executable, arguments(paths));
      } on ProcessException {
        return false;
      }
      // A helper that serves further modules ends when its input does.
      unawaited(
        process.stdin.close().then<void>((_) {}, onError: (Object _) {}),
      );
      final output = StringBuffer();
      final done = Future.wait([
        process.stdout.transform(const SystemEncoding().decoder).forEach((
          text,
        ) {
          if (output.length < 4096) output.write(text);
        }),
        process.stderr.drain<void>(),
      ]);
      final int code;
      try {
        code = await process.exitCode.timeout(timeout);
      } on TimeoutException {
        process.kill(ProcessSignal.sigkill);
        return false;
      }
      await done;
      return code == 0 && output.toString().contains(confirmation);
    } finally {
      await directory.delete(recursive: true);
    }
  }
}

/// Keeps the check running between saves. Starting an engine and loading the
/// running module takes most of the time of a check; a module is then just
/// loaded into the engine that is already there.
///
/// The helper is started with the path of the running module and prints
/// [confirmation] when it has loaded it. It then reads one module path per line
/// from its input and prints [confirmation] after loading each. It is started
/// again when the running module changes, after [maxLoads] modules (nothing is
/// ever unloaded) and whenever it exits, fails to answer or answers anything
/// else, since a module the VM cannot load takes the helper down with it.
final class ResidentModuleValidator implements PatchModuleValidator {
  ResidentModuleValidator({
    required this.executable,
    required this.arguments,
    this.timeout = const Duration(seconds: 20),
    this.confirmation = 'LOADED',
    this.maxLoads = 40,
  });
  final String executable;

  /// The helper's command line for the running module stored at [path].
  final List<String> Function(String path) arguments;
  final Duration timeout;
  final String confirmation;
  final int maxLoads;

  Process? _process;
  StreamIterator<String>? _lines;
  Directory? _directory;
  String? _root;
  var _loads = 0;
  final _loaded = <String>{};
  Future<void> _queue = Future.value();

  @override
  Future<bool> accepts(List<Uint8List> modules) {
    final result = _queue.then((_) => _accepts(modules));
    _queue = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }

  /// Starts the helper with [root] loaded, so the first patch check for it
  /// only loads the patch. Nothing happens when it already runs [root].
  Future<void> warm(Uint8List root) {
    final result = _queue.then((_) async {
      final key = sha256.convert(root).toString();
      if (_process != null && _root == key && _loads < maxLoads) return;
      await _stop();
      await _start(root, key);
    });
    _queue = result.then<void>((_) {}, onError: (Object _) {});
    return result.then<void>((_) {}, onError: (Object _) {});
  }

  Future<bool> _accepts(List<Uint8List> modules) async {
    if (modules.length != 2) return false;
    final key = sha256.convert(modules.first).toString();
    if (_process == null || _root != key || _loads >= maxLoads) {
      await _stop();
      if (!await _start(modules.first, key)) return false;
    }
    // A module cannot be loaded twice. One this helper has taken is fine.
    final patchKey = sha256.convert(modules.last).toString();
    if (_loaded.contains(patchKey)) return true;
    final directory = _directory!;
    final file = File('${directory.path}/patch${_loads++}.bytecode');
    try {
      await file.writeAsBytes(modules.last, flush: true);
      // One path per line, with forward slashes, which Windows accepts too, so
      // no reader of the line can take a backslash for an escape.
      _process!.stdin.writeln(portablePath(file.path));
      final answered = await _lines!.moveNext().timeout(timeout);
      if (answered && _lines!.current.trim() == confirmation) {
        _loaded.add(patchKey);
        return true;
      }
    } on Object {
      // Fall through: a helper that did not answer is not used again.
    }
    await _stop();
    return false;
  }

  Future<bool> _start(Uint8List root, String key) async {
    final directory = await Directory.systemTemp.createTemp('zapbird_check_');
    _directory = directory;
    final file = File('${directory.path}/root.bytecode');
    await file.writeAsBytes(root, flush: true);
    try {
      final process = await Process.start(
        executable,
        arguments(file.path),
        // The host's own time limit is for a single check.
        environment: {'ZAPBIRD_CHECK_SECONDS': '86400'},
      );
      _process = process;
      unawaited(process.stderr.drain<void>());
      _lines = StreamIterator(
        process.stdout.transform(utf8.decoder).transform(const LineSplitter()),
      );
      final ready = await _lines!.moveNext().timeout(timeout);
      if (ready && _lines!.current.trim() == confirmation) {
        _root = key;
        _loads = 0;
        return true;
      }
    } on Object {
      // Not started, or the running module did not load.
    }
    await _stop();
    return false;
  }

  Future<void> _stop() async {
    final process = _process;
    _process = null;
    _root = null;
    _loaded.clear();
    final lines = _lines;
    _lines = null;
    process?.kill(ProcessSignal.sigkill);
    try {
      await lines?.cancel();
    } on Object {
      // The helper is gone.
    }
    final directory = _directory;
    _directory = null;
    try {
      await directory?.delete(recursive: true);
    } on FileSystemException {
      // Left in the temporary folder.
    }
  }

  @override
  Future<void> close() => _queue.then((_) => _stop());
}
