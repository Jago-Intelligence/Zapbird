import 'dart:io';

/// What the compiler produced for one request.
final class CompileOutput {
  const CompileOutput(this.file, this.errors);

  /// The kernel file. For a full compile it holds the whole program; for a
  /// recompile it holds only the libraries that changed.
  final File file;

  /// Compiler messages when the source has errors, otherwise empty.
  final List<String> errors;
  bool get failed => errors.isNotEmpty;
}

/// A compiler that keeps the previous program in memory, so that a change to
/// one file compiles in milliseconds.
abstract interface class IncrementalCompiler {
  /// Compiles the whole program.
  Future<CompileOutput> compile();

  /// Compiles what changed in [changed] since the last accepted compile.
  Future<CompileOutput> recompile(List<Uri> changed);

  /// Keeps the last result as the state later recompiles build on.
  Future<void> accept();

  /// Discards the last result.
  Future<void> reject();

  /// Forgets everything. The next [compile] starts from scratch.
  Future<void> reset();

  Future<void> close();
}
