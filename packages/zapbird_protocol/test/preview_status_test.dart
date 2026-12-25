import 'dart:convert';

import 'package:test/test.dart';
import 'package:zapbird_protocol/zapbird_protocol.dart';

void main() {
  Map<String, Object?> status() => {
    'schemaVersion': 1,
    'digest': 'a' * 64,
    'error': null,
  };
  test('status round trips and permits no initial artifact', () {
    final value = status();
    expect(
      PreviewStatus.decode(utf8.encode(jsonEncode(value))).toJson(),
      value,
    );
    expect(
      PreviewStatus.fromJson({
        ...value,
        'digest': null,
        'error': 'compile_failed',
      }).digest,
      isNull,
    );
  });
  test('malformed status fails closed', () {
    for (final value in [
      {...status(), 'digest': 'invalid'},
      {...status(), 'error': 'private compiler output'},
      {...status(), 'extra': true},
      {...status(), 'schemaVersion': 2},
    ]) {
      expect(
        () => PreviewStatus.fromJson(value),
        throwsA(isA<ContractException>()),
      );
    }
  });
}
