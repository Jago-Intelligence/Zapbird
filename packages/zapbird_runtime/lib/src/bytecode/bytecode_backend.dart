import 'dart:typed_data';
import 'package:zapbird_protocol/zapbird_protocol.dart';
import '../artifact_verifier.dart';
import '../runtime_backend.dart';
import 'bytecode_load_budget.dart';
import 'bytecode_profile.dart';

/// A loaded bytecode module. What it returned from its entry is [entry]: a
/// widget when the project can be shown inside the runner, or a marker that it
/// started the application itself.
abstract interface class BytecodeModule {
  Object? get entry;
  Future<void> dispose();
}

/// Loads bytecode into the running engine. The real one wraps the dynamic
/// modules interpreter, which only a runner built with the custom engine has.
abstract interface class BytecodeLoader {
  Future<BytecodeModule> load(Uint8List bytes);
}

/// For a runner built with the standard Flutter engine, which cannot load
/// bytecode. It fails with a message that says so, instead of a crash.
final class UnavailableBytecodeLoader implements BytecodeLoader {
  const UnavailableBytecodeLoader();
  @override
  Future<BytecodeModule> load(Uint8List bytes) =>
      Future.error(const BytecodeUnavailable());
}

final class BytecodeUnavailable implements Exception {
  const BytecodeUnavailable();
  static const message =
      'This Zapbird build cannot run bytecode projects. Use the release '
      'build, or start the project in kernel mode.';
  @override
  String toString() => 'BytecodeUnavailable';
}

final class BytecodeSession implements PreviewSession {
  BytecodeSession._(this._module);
  final BytecodeModule _module;
  bool _closed = false;
  Object? get entry => _closed ? null : _module.entry;

  @override
  Future<void> dispose() async {
    if (_closed) return;
    _closed = true;
    await _module.dispose();
  }
}

final class BytecodeBackend implements RuntimeBackend {
  /// [host] is the digest of this runner build's host. Bytecode made for
  /// another build is refused before it is loaded.
  BytecodeBackend({
    required this.loader,
    required this.host,
    BytecodeLoadBudget? budget,
  }) : budget = budget ?? BytecodeLoadBudget();
  final BytecodeLoadBudget budget;
  final BytecodeLoader loader;
  final String host;
  @override
  RuntimeDescriptor get descriptor => bytecodeProfile;
  @override
  Set<String> get capabilities => const {};

  /// Checks that [manifest] is a bytecode artifact for this build.
  ArtifactVerifier get verifier => ArtifactVerifier(
    runtime: descriptor,
    capabilities: capabilities,
    host: host,
  );

  /// Attempts include failed loads, which may have registered interpreter code.
  int get modulesLoaded => budget.attempts;
  static const reloadsBeforeAdvice = 150;
  bool get shouldRestart =>
      budget.attempts >= reloadsBeforeAdvice ||
      budget.bytes >= budget.maxBytes * 3 ~/ 4;

  @override
  Future<BytecodeSession> load(VerifiedArtifact artifact) async {
    final manifest = artifact.manifest;
    if (!descriptor.matches(manifest.runtime) ||
        manifest.entrypoint.function != bytecodeEntryFunction ||
        manifest.host != host) {
      throw StateError('Unsupported bytecode artifact');
    }
    budget.reserve(artifact.bytes.length);
    return BytecodeSession._(await loader.load(artifact.bytes));
  }
}
