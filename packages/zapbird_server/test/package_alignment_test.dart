import 'dart:io';

import 'package:test/test.dart';
import 'package:zapbird_server/zapbird_server.dart';

import 'support/bytecode_fixture.dart';

Map<String, Object?> entry(String name, String root) => {
  'name': name,
  'rootUri': root,
  'packageUri': 'lib/',
  'languageVersion': '3.11',
};

Map<String, Object?> config(List<Map<String, Object?>> packages) => {
  'configVersion': 2,
  'packages': packages,
};

void main() {
  late Directory directory;
  late BytecodeHost host;
  setUp(() async {
    directory = await hostFixture();
    host = await BytecodeHost.open(directory);
  });
  tearDown(() => directory.delete(recursive: true));

  final base = Uri.parse('file:///work/app/.dart_tool/package_config.json');

  Map<String, Object?> find(AlignedPackages result, String name) =>
      (result.config['packages']! as List)
          .cast<Map<String, Object?>>()
          .firstWhere((p) => p['name'] == name);

  test('reads the version of a hosted package', () {
    expect(
      hostedVersion('get', 'file:///home/.pub-cache/hosted/pub.dev/get-4.7.3'),
      '4.7.3',
    );
    expect(hostedVersion('provider', 'file:///c/provider-6.1.5+1/'), '6.1.5+1');
    expect(hostedVersion('get', 'file:///work/get'), isNull);
    expect(hostedVersion('get', 'file:///work/widget-get-1.0.0'), isNull);
  });

  test('a host moved to another folder names its packages from there', () {
    final result = alignPackages(
      project: config([]),
      projectBase: base,
      runner: config([entry('get', 'packages/get')]),
      host: host,
    );
    expect(
      find(result, 'get')['rootUri'],
      host.packages.uri.resolve('packages/get').toString(),
    );
  });

  test('the project keeps its own code and other dependencies', () {
    final result = alignPackages(
      project: config([
        entry('app', '../'),
        entry('http', 'file:///cache/http-1.2.0'),
      ]),
      projectBase: base,
      runner: config([]),
      host: host,
    );
    expect(result.mismatches, isEmpty);
    expect(find(result, 'app')['rootUri'], 'file:///work/app/');
    expect(find(result, 'http')['rootUri'], 'file:///cache/http-1.2.0');
  });

  test('packages the runner contains come from the runner', () {
    final result = alignPackages(
      project: config([
        entry('app', '../'),
        entry('get', 'file:///cache/get-4.7.3'),
        entry('flutter', 'file:///installed/flutter/packages/flutter'),
      ]),
      projectBase: base,
      runner: config([
        entry('get', 'file:///runner/get-4.7.3'),
        entry('flutter', 'file:///runner/flutter/packages/flutter'),
        entry('http', 'file:///runner/http-0.0.1'),
      ]),
      host: host,
    );
    expect(result.mismatches, isEmpty);
    expect(find(result, 'get')['rootUri'], 'file:///runner/get-4.7.3');
    expect(
      find(result, 'flutter')['rootUri'],
      'file:///runner/flutter/packages/flutter',
    );
    // Not shared, so the runner's copy is not used.
    expect(
      (result.config['packages']! as List).any(
        (p) => (p as Map)['name'] == 'http',
      ),
      isFalse,
    );
  });

  test('a bundled package at another version is reported', () {
    final result = alignPackages(
      project: config([
        entry('app', '../'),
        entry('get', 'file:///cache/get-4.6.6'),
      ]),
      projectBase: base,
      runner: config([entry('get', 'file:///runner/get-4.7.3')]),
      host: host,
    );
    expect(result.mismatches, hasLength(1));
    expect(
      result.mismatches.single.toString(),
      allOf(contains('get 4.6.6'), contains('4.7.3'), contains('pubspec.yaml')),
    );
  });

  test('a shared package that is not bundled is not version checked', () {
    final result = alignPackages(
      project: config([entry('nested', 'file:///cache/nested-1.0.0')]),
      projectBase: base,
      runner: config([entry('nested', 'file:///runner/nested-1.0.1')]),
      host: host,
    );
    expect(result.mismatches, isEmpty);
    expect(find(result, 'nested')['rootUri'], 'file:///runner/nested-1.0.1');
  });

  test('a configuration without packages is rejected', () {
    expect(
      () => alignPackages(
        project: {'configVersion': 2},
        projectBase: base,
        runner: config([]),
        host: host,
      ),
      throwsFormatException,
    );
  });
}
