@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';
import 'package:zapbird_server/zapbird_server.dart';

/// Runs the real pinned compiler. It needs a prepared runner host, so it only
/// runs when ZAPBIRD_TEST_HOST names that folder. Otherwise it is skipped.
void main() {
  final hostPath = Platform.environment['ZAPBIRD_TEST_HOST'];
  final skip = hostPath == null
      ? 'Set ZAPBIRD_TEST_HOST to a prepared runner host folder'
      : false;
  late BytecodeHost host;
  late PinnedBytecodeCompiler compiler;
  late Directory work;
  late Directory root;

  setUpAll(() async {
    if (hostPath == null) return;
    host = await BytecodeHost.open(Directory(hostPath));
    compiler = PinnedBytecodeCompiler(host);
    var directory = Directory.current.absolute;
    while (!File('${directory.path}/pubspec.lock').existsSync()) {
      directory = directory.parent;
    }
    root = directory;
  });
  setUp(() async {
    work = await Directory.systemTemp.createTemp('zapbird_pinned_');
  });
  tearDown(() => work.delete(recursive: true));

  /// A project outside the repository that resolves the workspace's packages.
  Future<Directory> scratchProject(String name, String source) async {
    final project = await Directory.systemTemp.createTemp('zapbird_app_');
    addTearDown(() => project.delete(recursive: true));
    await File('${project.path}/pubspec.yaml').writeAsString(
      'name: $name\ndependencies:\n  flutter:\n    sdk: flutter\n',
    );
    await Directory('${project.path}/lib').create();
    await File('${project.path}/lib/main.dart').writeAsString(source);
    final workspace = File('${root.path}/.dart_tool/package_config.json');
    final config =
        jsonDecode(workspace.readAsStringSync()) as Map<String, Object?>;
    final packages = [
      for (final entry
          in (config['packages']! as List).cast<Map<String, Object?>>())
        {
          ...entry,
          'rootUri': workspace.uri
              .resolve(entry['rootUri'] as String)
              .toString(),
        },
      {
        'name': name,
        'rootUri': project.uri.toString(),
        'packageUri': 'lib/',
        'languageVersion': '3.11',
      },
    ];
    await Directory('${project.path}/.dart_tool').create();
    await File(
      '${project.path}/.dart_tool/package_config.json',
    ).writeAsString(jsonEncode({'configVersion': 2, 'packages': packages}));
    return project;
  }

  test('compiles a small project that uses a bundled package', () async {
    final project = await scratchProject('small_app', '''
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

class Count extends ChangeNotifier {
  int value = 0;
}

void main() => runApp(
  ChangeNotifierProvider(
    create: (_) => Count(),
    child: const MaterialApp(home: Text('hi')),
  ),
);
''');
    final bytes = await compiler.compile(
      project: project,
      package: 'small_app',
      work: work,
      module: 'ma',
    );
    expect(bytes, isNotEmpty);
  }, skip: skip);

  test('defines are compiled in and leave no file behind', () async {
    final project = await scratchProject('keyed_app', '''
const apiKey = String.fromEnvironment('ZAPBIRD_TEST_KEY');
void main() { print(apiKey); }
''');
    const secret = 'test-value-8f3a91c2d7';
    final without = await compiler.compile(
      project: project,
      package: 'keyed_app',
      work: work,
      module: 'mk1',
    );
    final with_ = await compiler.compile(
      project: project,
      package: 'keyed_app',
      work: work,
      module: 'mk2',
      defines: {'ZAPBIRD_TEST_KEY': secret},
    );
    bool holds(List<int> bytes) =>
        latin1.decode(bytes, allowInvalid: true).contains(secret);
    expect(holds(without), isFalse);
    expect(holds(with_), isTrue);
    expect(File('${work.path}/defines.json').existsSync(), isFalse);
  }, skip: skip);

  test('reports what the compiler refuses, with the line', () async {
    final project = await scratchProject('bad_app', '''
void main() {
  dynamic value = 1;
  value.anything();
}
''');
    await expectLater(
      compiler.compile(
        project: project,
        package: 'bad_app',
        work: work,
        module: 'ma',
      ),
      throwsA(
        isA<BytecodeCompileException>().having(
          (e) => e.message,
          'message',
          allOf(contains('Dynamic calls'), contains('main.dart')),
        ),
      ),
    );
  }, skip: skip);

  test('reports a bundled package at another version', () async {
    final project = await scratchProject('old_app', 'void main() {}');
    final file = File('${project.path}/.dart_tool/package_config.json');
    final config =
        jsonDecode(await file.readAsString()) as Map<String, Object?>;
    for (final entry
        in (config['packages']! as List).cast<Map<String, Object?>>()) {
      if (entry['name'] == 'get') {
        entry['rootUri'] = 'file:///somewhere/get-3.0.0';
      }
    }
    await file.writeAsString(jsonEncode(config));
    await expectLater(
      compiler.compile(
        project: project,
        package: 'old_app',
        work: work,
        module: 'ma',
      ),
      throwsA(
        isA<BytecodeCompileException>().having(
          (e) => e.message,
          'message',
          allOf(contains('get 3.0.0'), contains('built in')),
        ),
      ),
    );
  }, skip: skip);

  test('a project that is not resolved is told to run pub get', () async {
    final empty = await Directory.systemTemp.createTemp('zapbird_empty_');
    addTearDown(() => empty.delete(recursive: true));
    await expectLater(
      compiler.compile(project: empty, package: 'x', work: work, module: 'ma'),
      throwsA(
        isA<BytecodeCompileException>().having(
          (e) => e.message,
          'message',
          contains('flutter pub get'),
        ),
      ),
    );
  }, skip: skip);
}
