import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:test/test.dart';
import 'package:zapbird_protocol/zapbird_protocol.dart';
import 'package:zapbird_runtime/zapbird_runtime.dart';

final bytes = Uint8List.fromList([1, 2, 3, 4]);
final host = 'a' * 64;

ArtifactManifest manifest({
  String? forHost,
  String function = bytecodeEntryFunction,
  RuntimeDescriptor? runtime,
}) => ArtifactManifest.fromJson({
  'schemaVersion': 1,
  'digest': sha256.convert(bytes).toString(),
  'size': bytes.length,
  'runtime': (runtime ?? bytecodeProfile).toJson(),
  'entrypoint': {'library': 'package:demo/main.dart', 'function': function},
  'capabilities': <String>[],
  if (forHost != null) 'host': forHost,
});

final class FakeModule implements BytecodeModule {
  FakeModule(this.entry);
  @override
  final Object? entry;
  bool disposed = false;
  @override
  Future<void> dispose() async => disposed = true;
}

final class FakeLoader implements BytecodeLoader {
  final loaded = <Uint8List>[];
  FakeModule? last;
  bool fail = false;
  @override
  Future<BytecodeModule> load(Uint8List bytes) async {
    loaded.add(bytes);
    if (fail) throw StateError('failed after interpreter entry');
    return last = FakeModule('entry');
  }
}

void main() {
  Matcher failure(VerificationError code) => throwsA(
    isA<VerificationException>().having((error) => error.code, 'code', code),
  );

  test('it counts loaded modules and advises a restart after many', () async {
    final backend = BytecodeBackend(loader: FakeLoader(), host: host);
    final verified = backend.verifier.verify(manifest(forHost: host), bytes);
    expect(backend.modulesLoaded, 0);
    for (var i = 0; i < BytecodeBackend.reloadsBeforeAdvice - 1; i++) {
      await backend.load(verified);
    }
    expect(backend.shouldRestart, isFalse);
    await backend.load(verified);
    expect(backend.modulesLoaded, BytecodeBackend.reloadsBeforeAdvice);
    expect(backend.shouldRestart, isTrue);
  });

  test('failed loads consume the shared budget across backends', () async {
    final loader = FakeLoader()..fail = true;
    final budget = BytecodeLoadBudget(maxAttempts: 1);
    final first = BytecodeBackend(loader: loader, host: host, budget: budget);
    final verified = first.verifier.verify(manifest(forHost: host), bytes);
    await expectLater(first.load(verified), throwsStateError);
    final second = BytecodeBackend(loader: loader, host: host, budget: budget);
    await expectLater(
      second.load(verified),
      throwsA(isA<BytecodeRestartRequired>()),
    );
    expect(loader.loaded, hasLength(1));
    expect(second.modulesLoaded, 1);
  });

  test('loads bytecode made for this build and disposes the module', () async {
    final loader = FakeLoader();
    final backend = BytecodeBackend(loader: loader, host: host);
    final verified = backend.verifier.verify(manifest(forHost: host), bytes);
    final session = await backend.load(verified);
    expect(loader.loaded.single, bytes);
    expect(session.entry, 'entry');
    await session.dispose();
    expect(loader.last!.disposed, isTrue);
    expect(session.entry, isNull);
  });

  test('refuses bytecode made for another build before loading it', () {
    final backend = BytecodeBackend(loader: FakeLoader(), host: host);
    expect(
      () => backend.verifier.verify(manifest(forHost: 'b' * 64), bytes),
      failure(VerificationError.incompatibleHost),
    );
  });

  test('refuses bytecode that names no build', () {
    final backend = BytecodeBackend(loader: FakeLoader(), host: host);
    expect(
      () => backend.verifier.verify(manifest(), bytes),
      failure(VerificationError.incompatibleHost),
    );
  });

  test('keeps the existing checks for runtime, size and digest', () {
    final backend = BytecodeBackend(loader: FakeLoader(), host: host);
    expect(
      () => backend.verifier.verify(
        manifest(forHost: host, runtime: kernelProfile),
        bytes,
      ),
      failure(VerificationError.incompatibleRuntime),
    );
    expect(
      () => backend.verifier.verify(manifest(forHost: host), Uint8List(2)),
      failure(VerificationError.sizeMismatch),
    );
    expect(
      () => backend.verifier.verify(
        manifest(forHost: host),
        Uint8List.fromList([4, 3, 2, 1]),
      ),
      failure(VerificationError.digestMismatch),
    );
  });

  test('only starts the documented entry function', () async {
    final backend = BytecodeBackend(loader: FakeLoader(), host: host);
    final verified = ArtifactVerifier(
      runtime: bytecodeProfile,
      host: host,
    ).verify(manifest(forHost: host, function: 'main'), bytes);
    expect(() => backend.load(verified), throwsStateError);
  });

  test('a build without the interpreter says so', () {
    expect(
      const UnavailableBytecodeLoader().load(bytes),
      throwsA(isA<BytecodeUnavailable>()),
    );
  });

  test('other runtimes ignore the host field', () {
    final verifier = ArtifactVerifier(runtime: kernelProfile);
    final plain = ArtifactManifest.fromJson({
      ...manifest(runtime: kernelProfile).toJson(),
    });
    expect(verifier.verify(plain, bytes).bytes, bytes);
  });
}
