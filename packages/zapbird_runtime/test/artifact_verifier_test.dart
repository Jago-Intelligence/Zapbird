import 'dart:typed_data';

import 'package:test/test.dart';
import 'package:zapbird_protocol/zapbird_protocol.dart';
import 'package:zapbird_runtime/zapbird_runtime.dart';

ArtifactManifest manifest({
  List<String> capabilities = const [],
  String version = '0.8.5',
}) => ArtifactManifest.fromJson({
  'schemaVersion': 1,
  'digest': 'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad',
  'size': 3,
  'runtime': {'id': 'dart_eval', 'version': version},
  'entrypoint': {
    'library': 'package:demo/main.dart',
    'function': 'createPreview',
  },
  'capabilities': capabilities,
});

void main() {
  final runtime = RuntimeDescriptor.fromJson({
    'id': 'dart_eval',
    'version': '0.8.5',
  });
  final verifier = ArtifactVerifier(runtime: runtime);
  final bytes = Uint8List.fromList([97, 98, 99]);
  Matcher failure(VerificationError code) => throwsA(
    isA<VerificationException>().having((error) => error.code, 'code', code),
  );

  test('accepts known SHA-256 vector with matching runtime', () {
    final verified = verifier.verify(manifest(), bytes);
    expect(verified.bytes, [97, 98, 99]);
  });
  test(
    'verified bytes cannot be mutated or changed through caller buffers',
    () {
      final source = Uint8List.fromList(bytes);
      final verified = verifier.verify(manifest(), source);
      source[0] = 0;
      expect(verified.bytes, [97, 98, 99]);
      expect(() => verified.bytes[0] = 0, throwsUnsupportedError);
    },
  );
  test('rejects truncated bytes', () {
    expect(
      () => verifier.verify(manifest(), Uint8List(2)),
      failure(VerificationError.sizeMismatch),
    );
  });
  test('rejects modified bytes of the same size', () {
    expect(
      () => verifier.verify(manifest(), Uint8List.fromList([99, 98, 97])),
      failure(VerificationError.digestMismatch),
    );
  });
  test('requires exact runtime compatibility', () {
    expect(
      () => verifier.verify(manifest(version: '0.8.6'), bytes),
      failure(VerificationError.incompatibleRuntime),
    );
  });
  test('native capabilities are denied by default', () {
    expect(
      () => verifier.verify(manifest(capabilities: ['camera.v1']), bytes),
      failure(VerificationError.missingCapability),
    );
  });
  test('capability policy is immutable and cannot be expanded by caller', () {
    final allowed = <String>{};
    final policy = ArtifactVerifier(runtime: runtime, capabilities: allowed);
    allowed.add('camera.v1');
    expect(
      () => policy.verify(manifest(capabilities: ['camera.v1']), bytes),
      failure(VerificationError.missingCapability),
    );
    expect(() => policy.capabilities.add('camera.v1'), throwsUnsupportedError);
  });
  test(
    'declared capability can be matched without invoking any native API',
    () {
      final policy = ArtifactVerifier(
        runtime: runtime,
        capabilities: {'camera.v1'},
      );
      expect(
        policy
            .verify(manifest(capabilities: ['camera.v1']), bytes)
            .manifest
            .size,
        3,
      );
    },
  );
}
