import 'dart:async';
import 'dart:typed_data';

Future<Uint8List> readBounded(
  Stream<List<int>> stream,
  int limit, {
  Duration deadline = const Duration(seconds: 5),
}) async {
  final timer = Stopwatch()..start();
  final iterator = StreamIterator(stream);
  final bytes = BytesBuilder(copy: false);
  try {
    while (true) {
      final remaining = deadline - timer.elapsed;
      if (remaining <= Duration.zero) throw TimeoutException('Read deadline');
      if (!await iterator.moveNext().timeout(remaining)) break;
      final chunk = iterator.current;
      if (bytes.length + chunk.length > limit)
        throw StateError('Response limit exceeded');
      bytes.add(chunk);
    }
    return bytes.takeBytes();
  } finally {
    await iterator.cancel();
  }
}
