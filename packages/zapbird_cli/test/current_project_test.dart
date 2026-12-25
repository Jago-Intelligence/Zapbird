@Timeout(Duration(minutes: 2))
library;

import 'dart:io';
import 'package:test/test.dart';

void main() {
  // The shell launcher, or on Windows its batch twin.
  final launcher = File(
    Platform.isWindows ? '../../bin/zapbird.cmd' : '../../bin/zapbird',
  ).absolute.path;
  late Directory caller;

  setUp(() async {
    final temporary = await Directory.systemTemp.createTemp('zapbird caller ');
    caller = Directory(await temporary.resolveSymbolicLinks());
  });
  tearDown(() async => caller.delete(recursive: true));

  Future<ProcessResult> start(List<String> args) => Process.run(
    launcher,
    [
      'start',
      '--host',
      '127.0.0.1',
      '--flutter',
      '${caller.path}/missing-flutter',
      ...args,
    ],
    workingDirectory: caller.path,
    // Windows starts a batch file only through its shell.
    runInShell: Platform.isWindows,
    environment: {
      'PATH':
          '${File(Platform.resolvedExecutable).parent.path}${Platform.isWindows ? ';' : ':'}${Platform.environment['PATH']}',
    },
  );

  test(
    'launcher checks the caller folder instead of its own repository',
    () async {
      final result = await start([]);
      expect(result.exitCode, 1);
      expect(result.stderr, contains('No pubspec.yaml in ${caller.path}'));
      expect(result.stdout, isNot(contains('Serving')));
    },
  );

  test(
    'launcher resolves explicit project paths relative to the caller',
    () async {
      final app = await Directory('${caller.path}/selected app').create();
      await File(
        '${app.path}/pubspec.yaml',
      ).writeAsString('name: Invalid-Name\n');
      final result = await start(['--project', 'selected app']);
      expect(result.exitCode, 1);
      expect(
        result.stderr,
        contains('pubspec.yaml needs a valid Dart package name'),
      );
      expect(result.stdout, isNot(contains('Serving')));
    },
  );
}
