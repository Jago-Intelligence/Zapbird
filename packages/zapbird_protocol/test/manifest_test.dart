import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';
import 'package:zapbird_protocol/zapbird_protocol.dart';

Map<String, Object?> fixture(String name) =>
    jsonDecode(File('test/fixtures/${name}_v1.json').readAsStringSync())
        as Map<String, Object?>;

void main() {
  final rejectsContract = throwsA(isA<ContractException>());
  test('artifact v1 fixture round-trips without changing fields', () {
    final input = fixture('artifact');
    final manifest = ArtifactManifest.decode(utf8.encode(jsonEncode(input)));
    expect(manifest.toJson(), input);
  });
  test('a bytecode artifact names the runner build it was compiled for', () {
    final input = {...fixture('artifact'), 'host': 'b' * 64};
    final manifest = ArtifactManifest.decode(utf8.encode(jsonEncode(input)));
    expect(manifest.host, 'b' * 64);
    expect(manifest.toJson(), input);
    expect(ArtifactManifest.fromJson(fixture('artifact')).host, isNull);
  });
  test('an artifact can name the asset bundle to fetch', () {
    final input = {
      ...fixture('artifact'),
      'host': 'b' * 64,
      'assets': 'c' * 64,
    };
    final manifest = ArtifactManifest.decode(utf8.encode(jsonEncode(input)));
    expect(manifest.assets, 'c' * 64);
    expect(manifest.toJson(), input);
    expect(ArtifactManifest.fromJson(fixture('artifact')).assets, isNull);
    expect(
      () => ArtifactManifest.fromJson({...fixture('artifact'), 'assets': 'x'}),
      throwsA(isA<ContractException>()),
    );
  });
  test('a bytecode artifact may be larger than a widget artifact', () {
    final bytecode = {
      ...fixture('artifact'),
      'runtime': {'id': bytecodeRuntimeId, 'version': '0.1.0'},
      'size': ProtocolLimits.maxBytecodeArtifactBytes,
    };
    expect(
      ArtifactManifest.fromJson(bytecode).size,
      ProtocolLimits.maxBytecodeArtifactBytes,
    );
    expect(
      () => ArtifactManifest.fromJson({
        ...bytecode,
        'size': ProtocolLimits.maxBytecodeArtifactBytes + 1,
      }),
      throwsA(isA<ContractException>()),
    );
    expect(
      () => ArtifactManifest.fromJson({
        ...fixture('artifact'),
        'size': ProtocolLimits.maxArtifactBytes + 1,
      }),
      throwsA(isA<ContractException>()),
    );
  });
  test('a host that is not a digest is rejected', () {
    expect(
      () => ArtifactManifest.fromJson({
        ...fixture('artifact'),
        'host': 'not-a-digest',
      }),
      throwsA(isA<ContractException>()),
    );
    expect(
      () => ArtifactManifest.fromJson({...fixture('artifact'), 'host': null}),
      throwsA(isA<ContractException>()),
    );
  });
  test('project v1 fixture round-trips without changing fields', () {
    final input = fixture('project');
    final manifest = ProjectManifest.decode(utf8.encode(jsonEncode(input)));
    expect(manifest.toJson(), input);
  });
  final cases = <String, Map<String, Object?>>{
    'new major': {'schemaVersion': 2},
    'floating version': {'schemaVersion': 1.0},
    'invalid hash': {'digest': 'g' * 64},
    'trailing newline': {'digest': '${'a' * 64}\n'},
    'zero bytes': {'size': 0},
    'oversized artifact': {'size': ProtocolLimits.maxArtifactBytes + 1},
    'floating size': {'size': 3.0},
    'boolean size': {'size': true},
    'duplicate capabilities': {
      'capabilities': ['camera.v1', 'camera.v1'],
    },
    'wildcard capability': {
      'capabilities': ['camera.*'],
    },
    'too many capabilities': {
      'capabilities': List.generate(33, (i) => 'module$i'),
    },
    'invalid capability type': {
      'capabilities': [1],
    },
    'runtime extension': {
      'runtime': {'id': 'dart_eval', 'version': '0.8.5', 'extra': true},
    },
    'noncanonical runtime version': {
      'runtime': {'id': 'dart_eval', 'version': '0.08.5'},
    },
    'filesystem entry': {
      'entrypoint': {'library': 'file:///etc/passwd', 'function': 'main'},
    },
    'traversal entry': {
      'entrypoint': {
        'library': 'package:demo/../main.dart',
        'function': 'main',
      },
    },
    'empty path segment': {
      'entrypoint': {'library': 'package:demo//main.dart', 'function': 'main'},
    },
    'unknown field': {'extra': true},
  };
  for (final entry in cases.entries) {
    test('artifact rejects ${entry.key}', () {
      expect(
        () =>
            ArtifactManifest.fromJson({...fixture('artifact'), ...entry.value}),
        rejectsContract,
      );
    });
  }
  test('missing and null fields fail closed', () {
    final missing = fixture('artifact')..remove('runtime');
    expect(() => ArtifactManifest.fromJson(missing), rejectsContract);
    expect(() => ArtifactManifest.fromJson(null), rejectsContract);
    expect(() => ArtifactManifest.fromJson([]), rejectsContract);
  });
  test(
    'invalid encoding and bounded decoding fail before model construction',
    () {
      expect(() => ArtifactManifest.decode([0xff]), rejectsContract);
      expect(() => ArtifactManifest.decode(utf8.encode('{')), rejectsContract);
      expect(
        () => ArtifactManifest.decode(List.filled(8193, 32)),
        rejectsContract,
      );
    },
  );
  for (final path in [
    '/lib/main.dart',
    'lib/../main.dart',
    'lib//main.dart',
    r'lib\main.dart',
    'lib/%2e%2e/main.dart',
  ]) {
    test('project rejects unsafe path $path', () {
      expect(
        () => ProjectManifest.fromJson({
          ...fixture('project'),
          'entrypoint': path,
        }),
        rejectsContract,
      );
    });
  }
  test('capabilities are copied and immutable', () {
    final input = <String>['camera.v1'];
    final value = ArtifactManifest.fromJson({
      ...fixture('artifact'),
      'capabilities': input,
    });
    input.clear();
    expect(value.capabilities, ['camera.v1']);
    expect(() => value.capabilities.add('network.v1'), throwsUnsupportedError);
  });
  test('errors do not echo supplied payloads', () {
    try {
      ProjectManifest.fromJson({
        ...fixture('project'),
        'name': 'secret-value!',
      });
      fail('Accepted invalid name');
    } on ContractException catch (error) {
      expect(error.toString(), isNot(contains('secret-value')));
    }
  });
}
