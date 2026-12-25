import 'dart:async';

import 'package:test/test.dart';
import 'package:zapbird_server/src/bytecode/parallel_reads.dart';

void main() {
  test('overlaps reads within the limit and returns input order', () async {
    final gates = List.generate(4, (_) => Completer<int>());
    final started = <int>[];
    final result = parallelReads([0, 1, 2, 3], (int index) {
      started.add(index);
      return gates[index].future;
    }, concurrency: 2);
    expect(started, [0, 1]);
    gates[1].complete(11);
    await Future<void>.delayed(Duration.zero);
    expect(started, [0, 1, 2]);
    gates[2].complete(12);
    await Future<void>.delayed(Duration.zero);
    expect(started, [0, 1, 2, 3]);
    gates[3].complete(13);
    gates[0].complete(10);
    expect(await result, [10, 11, 12, 13]);
  });

  test(
    'a failed read fails the result instead of accepting partial metadata',
    () {
      expect(
        parallelReads([1, 2], (int value) async {
          if (value == 2) throw StateError('unreadable');
          return value;
        }),
        throwsStateError,
      );
    },
  );

  test('empty input and invalid concurrency', () async {
    expect(await parallelReads<int, int>([], (value) async => value), isEmpty);
    await expectLater(
      parallelReads([1], (int value) async => value, concurrency: 0),
      throwsArgumentError,
    );
  });
}
