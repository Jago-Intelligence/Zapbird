import 'dart:async';

import 'package:test/test.dart';
import 'package:zapbird_transport/zapbird_transport.dart';

void main() {
  test('bounds streamed bodies independent of Content-Length', () async {
    expect(
      await readBounded(
        Stream.fromIterable([
          [1],
          [2, 3],
        ]),
        3,
      ),
      [1, 2, 3],
    );
    await expectLater(
      readBounded(Stream.value([1, 2, 3]), 2),
      throwsStateError,
    );
  });
  test('a stalled body is cancelled at a total deadline', () async {
    var cancelled = false;
    final stream = StreamController<List<int>>(
      onCancel: () {
        cancelled = true;
      },
    );
    await expectLater(
      readBounded(
        stream.stream,
        10,
        deadline: const Duration(milliseconds: 20),
      ),
      throwsA(isA<TimeoutException>()),
    );
    expect(cancelled, isTrue);
    await stream.close();
  });
}
