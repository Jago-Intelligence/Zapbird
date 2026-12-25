import 'dart:convert';

import 'package:test/test.dart';
import 'package:zapbird_protocol/zapbird_protocol.dart';

void main() {
  Map<String, Object?> request() => {
    'schemaVersion': 1,
    'vmService': 'http://127.0.0.1:50730/8IobVj7smvY=/',
    'update':
        'file:///var/mobile/Containers/Data/Application/ABC/Library/updates/x.dill',
    'runnerIsolate': 'isolates/123',
  };

  test('a request round trips', () {
    final value = request();
    expect(
      KernelReloadRequest.decode(utf8.encode(jsonEncode(value))).toJson(),
      value,
    );
    expect(
      KernelReloadRequest.fromJson({
        ...value,
        'runnerIsolate': null,
      }).runnerIsolate,
      isNull,
    );
  });

  test('the VM service must be on this computer', () {
    for (final address in [
      'http://192.168.0.5:50730/x/',
      'http://example.com:50730/x/',
      'http://127.0.0.1.evil.com:50730/x/',
      'http://localhost@evil.com:50730/x/',
      'ftp://127.0.0.1:50730/x/',
      'http://127.0.0.1:50730/../x/',
      'http://127.0.0.1/x/',
    ]) {
      expect(
        () =>
            KernelReloadRequest.fromJson({...request(), 'vmService': address}),
        throwsA(isA<ContractException>()),
        reason: address,
      );
    }
    for (final address in [
      'http://localhost:50730/abc=/',
      'http://[::1]:50730/abc=/',
      'https://127.0.0.1:50730/abc=/',
    ]) {
      expect(
        KernelReloadRequest.fromJson({
          ...request(),
          'vmService': address,
        }).vmService,
        address,
      );
    }
  });

  test('malformed requests fail closed', () {
    for (final value in <Map<String, Object?>>[
      {...request(), 'update': 'http://evil/x.dill'},
      {...request(), 'update': 'file:///x/y.txt'},
      {...request(), 'update': 'file:///x y.dill'},
      {...request(), 'runnerIsolate': 'a b'},
      {...request(), 'extra': true},
      {...request(), 'schemaVersion': 2},
    ]) {
      expect(
        () => KernelReloadRequest.fromJson(value),
        throwsA(isA<ContractException>()),
      );
    }
  });

  test('results round trip and bound the reason', () {
    final ok = KernelReloadResult.decode(
      utf8.encode(jsonEncode(const KernelReloadResult.success().toJson())),
    );
    expect(ok.ok, isTrue);
    final failed = KernelReloadResult.failure('bad\nthing ${'x' * 600}');
    expect(failed.reason, hasLength(500));
    expect(failed.reason, isNot(contains('\n')));
    expect(KernelReloadResult.fromJson(failed.toJson()).reason, failed.reason);
    expect(
      () => KernelReloadResult.fromJson({
        'schemaVersion': 1,
        'ok': false,
        'reason': 'a\x00b',
      }),
      throwsA(isA<ContractException>()),
    );
  });
}
