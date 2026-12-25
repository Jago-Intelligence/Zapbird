import 'dart:io';
import 'package:zapbird_server/zapbird_server.dart';

/// Records what the source asks of the compiler and writes recognisable files.
final class FakeCompiler implements IncrementalCompiler {
  FakeCompiler(this.directory);
  final Directory directory;
  final calls = <String>[];
  final recompiled = <List<String>>[];
  List<String>? errorsOnNextRecompile;
  List<String>? errorsOnNextCompile;
  int _compiles = 0;
  int _deltas = 0;

  @override
  Future<CompileOutput> compile() async {
    calls.add('compile');
    final errors = errorsOnNextCompile;
    errorsOnNextCompile = null;
    final file = File('${directory.path}/full${++_compiles}.dill');
    await file.writeAsString('full kernel $_compiles');
    return CompileOutput(file, errors ?? const []);
  }

  @override
  Future<CompileOutput> recompile(List<Uri> changed) async {
    calls.add('recompile');
    recompiled.add([for (final uri in changed) uri.toFilePath()]);
    final errors = errorsOnNextRecompile;
    errorsOnNextRecompile = null;
    final file = File('${directory.path}/delta${++_deltas}.dill');
    await file.writeAsString('delta $_deltas for ${changed.length} files');
    return CompileOutput(file, errors ?? const []);
  }

  @override
  Future<void> accept() async => calls.add('accept');
  @override
  Future<void> reject() async => calls.add('reject');
  @override
  Future<void> reset() async => calls.add('reset');
  @override
  Future<void> close() async => calls.add('close');
}
