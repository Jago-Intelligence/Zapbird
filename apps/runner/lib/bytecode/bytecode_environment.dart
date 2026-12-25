import 'package:zapbird_runtime/zapbird_runtime.dart';

/// What this runner build can do with bytecode projects.
///
/// Only a build made with the custom engine can load bytecode. It supplies the
/// loader that wraps the interpreter and the digest of its own host, which the
/// computer's bytecode must have been compiled for. Any other build uses
/// [BytecodeEnvironment.unavailable] and says so when a bytecode project is
/// opened, instead of failing partway.
final class BytecodeEnvironment {
  const BytecodeEnvironment({
    required this.loader,
    required String this.host,
    this.budget,
    this.patchTarget,
  });
  const BytecodeEnvironment.unavailable()
    : loader = const UnavailableBytecodeLoader(),
      host = null,
      budget = null,
      patchTarget = null;
  // Interpreter code survives connections and controller replacements.
  static final _processBudget = BytecodeLoadBudget();
  final BytecodeLoadBudget? budget;
  final BytecodeLoader loader;

  /// Replaces method bodies in the running project. Only a build whose engine
  /// has the method patch channel supplies one; without it every save reloads.
  final PatchTarget? patchTarget;
  final String? host;
  bool get available => host != null;

  BytecodeBackend backend() {
    final host = this.host;
    if (host == null) throw const BytecodeUnavailable();
    return BytecodeBackend(
      loader: loader,
      host: host,
      budget: budget ?? _processBudget,
    );
  }
}
