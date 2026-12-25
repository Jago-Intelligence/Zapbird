import 'dart:convert';

import 'package:test/test.dart';
import 'package:zapbird_protocol/zapbird_protocol.dart';

void main() {
  Map<String, Object?> update(int sequence, [String digest = 'a']) => {
    'sequence': sequence,
    'digest': digest * 64,
    'size': 100,
  };
  Map<String, Object?> list() => {
    'schemaVersion': 1,
    'base': 'b' * 64,
    'error': null,
    'errorMessage': null,
    'epoch': 0,
    'updates': [update(3), update(4)],
  };

  test('a list round trips and keeps its order', () {
    final value = list();
    final decoded = KernelUpdateList.decode(utf8.encode(jsonEncode(value)));
    expect(decoded.toJson(), value);
    expect(decoded.updates.map((u) => u.sequence), [3, 4]);
    expect(
      KernelUpdateList.fromJson({
        ...value,
        'updates': <Object?>[],
        'error': 'compile_failed',
      }).error,
      'compile_failed',
    );
  });

  test('an error carries its message and restarts are counted', () {
    final decoded = KernelUpdateList.fromJson({
      ...list(),
      'error': 'compile_failed',
      'errorMessage': 'lib/main.dart:3:1: Error: nope\n  ^',
      'epoch': 4,
    });
    expect(decoded.errorMessage, contains('Error: nope'));
    expect(decoded.epoch, 4);
  });

  test('malformed lists fail closed', () {
    for (final value in <Map<String, Object?>>[
      {
        ...list(),
        'updates': [update(3), update(5)],
      },
      {
        ...list(),
        'updates': [update(4), update(3)],
      },
      {
        ...list(),
        'updates': [update(0)],
      },
      {
        ...list(),
        'updates': [
          {...update(1), 'size': 32 * 1024 * 1024 + 1},
        ],
      },
      {
        ...list(),
        'updates': [for (var i = 1; i <= 65; i++) update(i)],
      },
      {...list(), 'base': 'short'},
      {...list(), 'error': 'private compiler output'},
      {...list(), 'epoch': -1},
      {...list(), 'errorMessage': 'a\x00b'},
      {...list(), 'errorMessage': 'x' * 4001},
      {...list(), 'extra': true},
      {...list(), 'schemaVersion': 2},
    ]) {
      expect(
        () => KernelUpdateList.fromJson(value),
        throwsA(isA<ContractException>()),
      );
    }
  });
}
