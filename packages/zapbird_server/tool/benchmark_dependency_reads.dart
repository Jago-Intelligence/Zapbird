import 'dart:convert';
import 'dart:io';
import '../lib/src/bytecode/parallel_reads.dart';

Future<void> main(List<String> arguments) async {
  final config = File(arguments.single).absolute;
  final json = jsonDecode(await config.readAsString()) as Map;
  final files = [
    for (final package
        in (json['packages'] as List).cast<Map<String, Object?>>())
      File.fromUri(config.uri.resolve('${package['rootUri']}/pubspec.yaml')),
  ];
  Future<String> read(File file) async {
    final stat = await file.stat();
    return '${stat.modified.microsecondsSinceEpoch} ${stat.size}';
  }

  final serial = <int>[];
  final parallel = <int>[];
  for (var round = 0; round < 11; round++) {
    for (final limit in round.isEven ? [1, 8] : [8, 1]) {
      final clock = Stopwatch()..start();
      final values = await parallelReads(files, read, concurrency: limit);
      if (values.length != files.length) throw StateError('Incomplete read');
      if (round > 0) {
        (limit == 1 ? serial : parallel).add(clock.elapsedMicroseconds);
      }
    }
  }
  double median(List<int> samples) {
    samples.sort();
    return (samples[4] + samples[5]) / 2000;
  }

  stdout.writeln(
    jsonEncode({
      'packages': files.length,
      'samples': serial.length,
      'serialMedianMs': median(serial),
      'parallelMedianMs': median(parallel),
      'scope': 'Local package metadata reads; excludes compiler and phone',
    }),
  );
}
