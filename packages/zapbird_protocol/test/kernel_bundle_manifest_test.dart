import 'dart:convert';

import 'package:test/test.dart';
import 'package:zapbird_protocol/zapbird_protocol.dart';

void main() {
  Map<String, Object?> file(String path, [String digest = 'a']) => {
    'path': path,
    'digest': digest * 64,
    'size': 10,
  };
  Map<String, Object?> manifest() => {
    'schemaVersion': 1,
    'digest': 'c' * 64,
    'runtime': {'id': 'zapbird_kernel', 'version': '0.1.0'},
    'flutter': {'version': '3.41.7', 'engine': 'd' * 40, 'dart': '3.11.5'},
    'files': [file('kernel_blob.bin'), file('fonts/Icons.otf', 'b')],
  };

  test('a manifest round trips and finds files by digest', () {
    final value = manifest();
    final decoded = KernelBundleManifest.decode(utf8.encode(jsonEncode(value)));
    expect(decoded.toJson(), value);
    expect(decoded.file('b' * 64)?.path, 'fonts/Icons.otf');
    expect(decoded.file('e' * 64), isNull);
  });

  test('paths cannot leave the bundle or hide control characters', () {
    for (final path in [
      '../kernel_blob.bin',
      '/kernel_blob.bin',
      'a/../b',
      'a//b',
      'a/./b',
      'a\\b',
      'c:/x',
      'trailing/',
      '',
      'tab\there',
      'x' * 241,
    ]) {
      expect(
        () => KernelBundleManifest.fromJson({
          ...manifest(),
          'files': [file('kernel_blob.bin'), file(path, 'b')],
        }),
        throwsA(isA<ContractException>()),
        reason: path,
      );
    }
  });

  test('malformed manifests fail closed', () {
    for (final value in <Map<String, Object?>>[
      {...manifest(), 'files': <Object?>[]},
      {
        ...manifest(),
        'files': [file('fonts/Icons.otf')],
      },
      {
        ...manifest(),
        'files': [file('kernel_blob.bin'), file('kernel_blob.bin', 'b')],
      },
      {
        ...manifest(),
        'files': [
          {...file('kernel_blob.bin'), 'size': 256 * 1024 * 1024 + 1},
        ],
      },
      {
        ...manifest(),
        'files': [
          for (var i = 0; i < 4097; i++)
            file(i == 0 ? 'kernel_blob.bin' : 'f$i'),
        ],
      },
      {...manifest(), 'digest': 'short'},
      {
        ...manifest(),
        'flutter': {'version': '3.41.7', 'engine': 'xyz', 'dart': '3.11.5'},
      },
      {...manifest(), 'extra': true},
      {
        ...manifest(),
        'flutter': {'version': '3.41.7', 'engine': 'd' * 40},
      },
      {...manifest(), 'schemaVersion': 2},
    ]) {
      expect(
        () => KernelBundleManifest.fromJson(value),
        throwsA(isA<ContractException>()),
      );
    }
  });

  test('the total size is bounded', () {
    final big = {...file('kernel_blob.bin'), 'size': 256 * 1024 * 1024};
    expect(
      () => KernelBundleManifest.fromJson({
        ...manifest(),
        'files': [
          big,
          for (var i = 0; i < 2; i++)
            {...big, 'path': 'f$i', 'digest': 'b' * 64},
          {...big, 'path': 'g', 'digest': 'c' * 64},
        ],
      }),
      throwsA(isA<ContractException>()),
    );
  });

  test('oversized manifests are rejected before parsing', () {
    expect(
      () => KernelBundleManifest.decode(List.filled(1024 * 1024 + 1, 32)),
      throwsA(isA<ContractException>()),
    );
  });
}
