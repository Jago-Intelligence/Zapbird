import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';
import 'package:zapbird_server/zapbird_server.dart';

import 'support/bytecode_fixture.dart';

void main() {
  late Directory hostDirectory;
  late Directory project;
  late BytecodeHost host;

  Future<void> resolve(Map<String, String> versions) async {
    await Directory('${project.path}/.dart_tool').create(recursive: true);
    await File('${project.path}/.dart_tool/package_config.json').writeAsString(
      jsonEncode({
        'configVersion': 2,
        'packages': [
          for (final e in versions.entries)
            {
              'name': e.key,
              'rootUri': 'file:///cache/hosted/pub.dev/${e.key}-${e.value}',
              'packageUri': 'lib/',
            },
        ],
      }),
    );
  }

  setUp(() async {
    hostDirectory = await hostFixture(
      packageEntries: [
        for (final name in ['get', 'provider'])
          {'name': name, 'rootUri': 'packages/$name', 'packageUri': 'lib/'},
      ],
    );
    host = await BytecodeHost.open(hostDirectory);
    project = await Directory.systemTemp.createTemp('zapbird_fix_');
    await File('${project.path}/pubspec.yaml').writeAsString(
      'name: app\ndependencies:\n  get: ^4.6.0\n  provider: ^6.0.0\n',
    );
  });
  tearDown(() async {
    await hostDirectory.delete(recursive: true);
    await project.delete(recursive: true);
  });

  test('finds packages at another version than the runner', () async {
    await resolve({'get': '4.6.0', 'provider': '6.1.5+1'});
    final found = (await packageMismatches(host, project))!;
    expect(found.map((m) => m.name), ['get']);
    expect(found.single.runner, '4.7.3');
  });

  test('is null when dependencies are not resolved', () async {
    expect(await packageMismatches(host, project), isNull);
  });

  test('fix edits the pubspec, runs pub get and checks again', () async {
    await resolve({'get': '4.6.0', 'provider': '6.1.5+1'});
    var runs = 0;
    final result = await fixPackageVersions(
      host,
      project,
      pubGet: (dir) async {
        runs++;
        await resolve({'get': '4.7.3', 'provider': '6.1.5+1'});
        return ProcessResult(0, 0, '', '');
      },
    );
    expect(result.fixed, isTrue);
    expect(runs, 1);
    expect(
      File('${project.path}/pubspec.yaml').readAsStringSync(),
      contains('  get: 4.7.3\n'),
    );
    expect(result.lines.join('\n'), contains('get: ^4.6.0 -> 4.7.3'));
  });

  test('a pub get that fails is reported and says the file changed', () async {
    await resolve({'get': '4.6.0', 'provider': '6.1.5+1'});
    final result = await fixPackageVersions(
      host,
      project,
      pubGet: (dir) async => ProcessResult(0, 1, '', 'version solving failed'),
    );
    expect(result.fixed, isFalse);
    final text = result.lines.join('\n');
    expect(text, contains('version solving failed'));
    expect(text, contains('pubspec.yaml was changed'));
  });

  test('a Dart newer than the runner\'s is lowered, then pub get runs', () async {
    await File('${project.path}/pubspec.yaml').writeAsString(
      'name: app\nenvironment:\n  sdk: ^3.13.0\ndependencies:\n  get: ^4.6.0\n  provider: ^6.0.0\n',
    );
    await resolve({'get': '4.7.3', 'provider': '6.1.5+1'});
    var runs = 0;
    final result = await fixPackageVersions(
      host,
      project,
      pubGet: (dir) async {
        runs++;
        return ProcessResult(0, 0, '', '');
      },
    );
    expect(result.fixed, isTrue);
    expect(runs, 1);
    expect(
      File('${project.path}/pubspec.yaml').readAsStringSync(),
      contains('  sdk: ^3.11.0\n'),
    );
    expect(result.lines.join('\n'), contains('^3.13.0 -> ^3.11.0'));
  });

  test('a pub get that fails after lowering the Dart says so', () async {
    await File(
      '${project.path}/pubspec.yaml',
    ).writeAsString('name: app\nenvironment:\n  sdk: ^3.13.0\n');
    await resolve({'get': '4.7.3', 'provider': '6.1.5+1'});
    final result = await fixPackageVersions(
      host,
      project,
      pubGet: (dir) async => ProcessResult(0, 1, '', 'needs Dart 3.13'),
    );
    expect(result.fixed, isFalse);
    expect(result.lines.join('\n'), contains('may need a newer Dart'));
  });

  test('nothing to fix leaves the file alone', () async {
    await resolve({'get': '4.7.3', 'provider': '6.1.5+1'});
    final before = File('${project.path}/pubspec.yaml').readAsStringSync();
    final result = await fixPackageVersions(
      host,
      project,
      pubGet: (dir) async => throw StateError('should not run'),
    );
    expect(result.fixed, isTrue);
    expect(File('${project.path}/pubspec.yaml').readAsStringSync(), before);
  });

  group('matchDartToRunner', () {
    Future<void> config(String language) async {
      await Directory('${project.path}/.dart_tool').create(recursive: true);
      await File(
        '${project.path}/.dart_tool/package_config.json',
      ).writeAsString(
        jsonEncode({
          'configVersion': 2,
          'packages': [
            {
              'name': 'app',
              'rootUri': '../',
              'packageUri': 'lib/',
              'languageVersion': language,
            },
          ],
        }),
      );
    }

    test('refreshes a stale language version with pub get', () async {
      await File(
        '${project.path}/pubspec.yaml',
      ).writeAsString('name: app\nenvironment:\n  sdk: ^3.11.0\n');
      await config('3.13');
      var runs = 0;
      final result = await matchDartToRunner(
        project,
        pubGet: (dir) async {
          runs++;
          return ProcessResult(0, 0, '', '');
        },
      );
      expect(result.ok, isTrue);
      expect(runs, 1);
      expect(result.lines.join('\n'), contains('3.13'));
    });

    test('lowers a Windows pubspec, runs pub get once', () async {
      await File(
        '${project.path}/pubspec.yaml',
      ).writeAsString('name: app\r\nenvironment:\r\n  sdk: ^3.13.7\r\n');
      var runs = 0;
      final result = await matchDartToRunner(
        project,
        pubGet: (dir) async {
          runs++;
          return ProcessResult(0, 0, '', '');
        },
      );
      expect(result.ok, isTrue);
      expect(runs, 1);
      expect(
        File('${project.path}/pubspec.yaml').readAsStringSync(),
        contains('sdk: ^3.11.0\r\n'),
      );
    });

    test('says nothing and runs nothing for a project that is fine', () async {
      await File(
        '${project.path}/pubspec.yaml',
      ).writeAsString('name: app\nenvironment:\n  sdk: ^3.11.0\n');
      await config('3.11');
      final result = await matchDartToRunner(
        project,
        pubGet: (dir) async => throw StateError('should not run'),
      );
      expect(result.ok, isTrue);
      expect(result.lines, isEmpty);
    });
  });
}
