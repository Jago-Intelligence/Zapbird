import 'dart:convert';

import 'package:test/test.dart';
import 'package:zapbird_protocol/zapbird_protocol.dart';

void main() {
  final credential = 'A' * 43;
  final runtime = {'id': 'zapbird_kernel', 'version': '0.1.0'};

  test('resume messages round trip', () {
    final request = {
      'schemaVersion': 1,
      'resume': credential,
      'runtime': runtime,
    };
    expect(
      ResumeRequest.decode(utf8.encode(jsonEncode(request))).toJson(),
      request,
    );
    final grant = {'schemaVersion': 1, 'resume': credential};
    expect(ResumeGrant.decode(utf8.encode(jsonEncode(grant))).toJson(), grant);
  });

  test('malformed resume messages fail closed', () {
    for (final value in <Map<String, Object?>>[
      {'schemaVersion': 1, 'resume': 'short', 'runtime': runtime},
      {'schemaVersion': 1, 'resume': credential},
      {'schemaVersion': 1, 'resume': credential, 'runtime': runtime, 'x': 1},
      {'schemaVersion': 2, 'resume': credential, 'runtime': runtime},
    ]) {
      expect(
        () => ResumeRequest.fromJson(value),
        throwsA(isA<ContractException>()),
      );
    }
    expect(
      () => ResumeGrant.fromJson({'schemaVersion': 1, 'resume': '!' * 43}),
      throwsA(isA<ContractException>()),
    );
  });

  test('an attach request needs a VM service on this computer', () {
    final request = {
      'schemaVersion': 1,
      'vmService': 'http://127.0.0.1:50730/abc=/',
      'runnerIsolate': 'isolates/1',
    };
    expect(
      KernelAttachRequest.decode(utf8.encode(jsonEncode(request))).toJson(),
      request,
    );
    expect(
      KernelAttachRequest.fromJson({
        ...request,
        'runnerIsolate': null,
      }).runnerIsolate,
      isNull,
    );
    for (final address in [
      'http://192.168.0.5:50730/abc=/',
      'http://evil.example:50730/abc=/',
      'http://localhost@evil.com:1/x/',
    ]) {
      expect(
        () => KernelAttachRequest.fromJson({...request, 'vmService': address}),
        throwsA(isA<ContractException>()),
        reason: address,
      );
    }
  });
}
