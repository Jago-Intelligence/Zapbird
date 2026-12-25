import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'incremental_compiler.dart';

/// The Dart front end the Flutter tool uses for hot reload, started once and
/// driven over its standard input. It is part of the Flutter SDK.
final class FrontendServer implements IncrementalCompiler {
  FrontendServer._(this._process, this.entry) {
    _lines = StreamIterator(
      _process.stdout.transform(utf8.decoder).transform(const LineSplitter()),
    );
    _process.stderr.transform(utf8.decoder).listen((text) {
      if (_stderr.length < 4000) _stderr.write(text);
    });
  }

  final Process _process;

  /// The program's entry library, as a file URI.
  final Uri entry;
  late final StreamIterator<String> _lines;
  final _stderr = StringBuffer();
  var _compiled = false;
  Future<void> _queue = Future.value();
  var _counter = 0;
  static const _timeout = Duration(minutes: 5);

  /// Starts the compiler for the project at [project] using the Flutter SDK at
  /// [flutterRoot]. [packages] is the project's package configuration.
  static Future<FrontendServer> start({
    required String flutterRoot,
    required Directory project,
    required File packages,
    required Directory workspace,
  }) async {
    final bin = '$flutterRoot/bin/cache/dart-sdk/bin';
    final runtime = '$bin/dartaotruntime${Platform.isWindows ? '.exe' : ''}';
    final snapshot = '$bin/snapshots/frontend_server_aot.dart.snapshot';
    final sdkRoot =
        '$flutterRoot/bin/cache/artifacts/engine/common/flutter_patched_sdk/';
    for (final path in [runtime, snapshot, '${sdkRoot}platform_strong.dill']) {
      if (!await File(path).exists()) {
        throw StateError('The Flutter SDK is missing $path');
      }
    }
    final output = File('${workspace.path}/app.dill');
    final registrant = File(
      '${project.path}/.dart_tool/flutter_build/dart_plugin_registrant.dart',
    );
    final process = await Process.start(runtime, [
      snapshot,
      '--sdk-root',
      sdkRoot,
      '--incremental',
      '--target=flutter',
      '--output-dill',
      output.path,
      '--packages',
      packages.path,
      if (await registrant.exists()) ...[
        '--source',
        registrant.uri.toString(),
        '--source',
        'package:flutter/src/dart_plugin_registrant.dart',
        '-Dflutter.dart_plugin_registrant=${registrant.uri}',
      ],
      '--enable-asserts',
      '--track-widget-creation',
      '-Ddart.vm.profile=false',
      '-Ddart.vm.product=false',
      '--no-print-incremental-dependencies',
      '--verbosity=error',
    ], workingDirectory: project.path);
    return FrontendServer._(process, Uri.file('${project.path}/lib/main.dart'));
  }

  Future<T> _exclusive<T>(Future<T> Function() action) {
    final result = _queue.then((_) => action());
    _queue = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }

  void _send(String line) => _process.stdin.writeln(line);

  /// Reads one response: `result <key>`, any messages, then
  /// `<key> <output> <error count>`. The compiler chooses the key. Commands
  /// are sent one at a time, so the next `result` is the answer.
  Future<CompileOutput> _response() async {
    final messages = <String>[];
    String? current;
    var started = false;
    while (await _lines.moveNext().timeout(_timeout)) {
      final line = _lines.current;
      if (!started) {
        if (line.startsWith('result ')) {
          started = true;
          current = line.substring(7);
        }
        continue;
      }
      if (line.startsWith('$current ')) {
        final parts = line.substring(current!.length + 1).split(' ');
        final errors = int.tryParse(parts.last) ?? 0;
        final path = parts.sublist(0, parts.length - 1).join(' ');
        return CompileOutput(
          File(path),
          errors > 0
              ? (messages.isEmpty ? ['The source has errors'] : messages)
              : const [],
        );
      }
      if (line != current) messages.add(line);
    }
    throw StateError('The compiler stopped. ${_stderr.toString().trim()}');
  }

  /// Marks the end of the list of changed files in a `recompile`.
  String _boundary() =>
      'go${DateTime.now().microsecondsSinceEpoch}_${_counter++}';

  @override
  Future<CompileOutput> compile() => _exclusive(() async {
    _send('compile ${entry.toString()}');
    final output = await _response();
    _compiled = true;
    return output;
  });

  @override
  Future<CompileOutput> recompile(List<Uri> changed) => _exclusive(() async {
    final key = _boundary();
    _send('recompile ${entry.toString()} $key');
    for (final uri in changed) {
      _send(uri.toString());
    }
    _send(key);
    return _response();
  });

  @override
  Future<void> accept() => _exclusive(() async => _send('accept'));

  @override
  Future<void> reject() => _exclusive(() async {
    _send('reject');
    // The answer is `result <key>` followed by a line holding only the key.
    String? key;
    while (await _lines.moveNext().timeout(_timeout)) {
      final line = _lines.current;
      if (key == null) {
        if (line.startsWith('result ')) key = line.substring(7);
      } else if (line == key) {
        return;
      }
    }
    throw StateError('The compiler stopped. ${_stderr.toString().trim()}');
  });

  @override
  Future<void> reset() => _exclusive(() async {
    // The compiler has nothing to forget, and fails, before its first compile.
    if (_compiled) _send('reset');
  });

  @override
  Future<void> close() async {
    try {
      _send('quit');
      await _process.stdin.flush();
      await _process.exitCode.timeout(const Duration(seconds: 3));
    } catch (_) {
      _process.kill(ProcessSignal.sigkill);
    }
    await _lines.cancel();
  }
}
