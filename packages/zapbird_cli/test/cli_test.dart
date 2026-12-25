@Timeout(Duration(minutes: 2))
library;

import 'dart:io';

import 'package:test/test.dart';
import 'package:zapbird_cli/zapbird_cli.dart';
import 'package:zapbird_server/zapbird_server.dart';

Future<SdkStore> _store() async {
  final root = await Directory.systemTemp.createTemp('zapbird-cli-sdk-');
  addTearDown(() => root.delete(recursive: true));
  final folder = Directory('${root.path}/sdk-a')..createSync();
  File('${folder.path}/sdk.json').writeAsStringSync(
    '{"schemaVersion":1,"name":"sdk-a","version":"1.0.0","host":"${'a' * 64}","files":{}}',
  );
  return SdkStore(root);
}

void main() {
  test('a bytecode start without an SDK uses the installed one', () async {
    expect(
      await withInstalledSdk(
        ['--runtime', 'bytecode'],
        store: await _store(),
        environment: const {},
      ),
      hasLength(4),
    );
  });
  test('an SDK that was named is left alone', () async {
    final named = ['--runtime', 'bytecode', '--host-sdk', '/mine'];
    expect(
      await withInstalledSdk(
        named,
        store: await _store(),
        environment: const {},
      ),
      named,
    );
    expect(
      await withInstalledSdk(
        ['--runtime', 'bytecode'],
        store: await _store(),
        environment: const {'ZAPBIRD_HOST_SDK': '/env'},
      ),
      ['--runtime', 'bytecode'],
    );
    expect(
      await withInstalledSdk(
        ['--project', 'x'],
        store: await _store(),
        environment: const {},
      ),
      ['--project', 'x'],
    );
  });

  test('start forwards an immutable option list', () {
    final input = ['start', '--project', 'example'];
    final command = StartCommand.parse(input);
    input.clear();
    expect(command.arguments, ['--project', 'example']);
    expect(() => command.arguments.add('value'), throwsUnsupportedError);
  });
  test('unknown commands fail without starting a server', () {
    for (final args in [
      <String>[],
      ['init'],
      ['stop'],
    ]) {
      expect(() => StartCommand.parse(args), throwsArgumentError);
    }
  });
  test(
    'executable help and invalid options use appropriate exit codes',
    () async {
      final help = await Process.run(Platform.resolvedExecutable, [
        'run',
        'bin/zapbird.dart',
        '--help',
      ]);
      expect(help.exitCode, 0);
      expect(help.stdout, contains('zapbird start'));
      final invalid = await Process.run(Platform.resolvedExecutable, [
        'run',
        'bin/zapbird.dart',
        'start',
        '--host',
        '0.0.0.0',
      ]);
      expect(invalid.exitCode, 64);
    },
  );
  test(
    'startup errors preserve specific fixes without dumping unknown exceptions',
    () {
      expect(
        startupErrorMessage(ArgumentError('Unknown option --bad')),
        contains('--bad'),
      );
      expect(
        startupErrorMessage(const SocketException('sensitive detail')),
        contains('unused --port'),
      );
      expect(
        startupErrorMessage(Exception('sensitive detail')),
        isNot(contains('sensitive detail')),
      );
    },
  );
  test(
    'doctor rejects invalid options before inspecting the environment',
    () async {
      final invalid = await Process.run(Platform.resolvedExecutable, [
        'run',
        'bin/zapbird.dart',
        'doctor',
        '--bad',
        'value',
      ]);
      expect(invalid.exitCode, 64);
      expect(invalid.stderr, contains('Unknown or duplicate option: --bad'));
    },
  );
}
