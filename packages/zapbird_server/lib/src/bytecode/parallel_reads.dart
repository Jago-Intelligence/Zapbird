/// Runs independent reads with bounded concurrency and stable result order.
Future<List<R>> parallelReads<T, R>(
  Iterable<T> input,
  Future<R> Function(T value) read, {
  int concurrency = 8,
}) async {
  if (concurrency < 1) throw ArgumentError.value(concurrency, 'concurrency');
  final values = input.toList();
  final output = List<R?>.filled(values.length, null);
  var next = 0;
  Future<void> worker() async {
    while (next < values.length) {
      final index = next++;
      output[index] = await read(values[index]);
    }
  }

  await Future.wait([
    for (var i = 0; i < concurrency && i < values.length; i++) worker(),
  ]);
  return [for (final value in output) value as R];
}
