@TestOn('vm')
@Timeout(Duration(minutes: 5))
library;

import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';
import 'package:zapbird_server/zapbird_server.dart';

/// The compiler that stays running must give the same bytecode as the one that
/// starts afresh every time, for the same sources. This runs both on real
/// projects and compares the bytes. It needs a prepared runner host, so it only
/// runs when ZAPBIRD_TEST_HOST names that folder.
void main() {
  final hostPath = Platform.environment['ZAPBIRD_TEST_HOST'];
  final skip = hostPath == null
      ? 'Set ZAPBIRD_TEST_HOST to a prepared runner host folder'
      : false;
  late BytecodeHost host;
  late PinnedBytecodeCompiler pinned;
  late ResidentBytecodeCompiler resident;
  late Directory work;
  late Directory root;
  late Directory project;

  /// A project outside the repository that resolves the workspace's packages.
  Future<Directory> scratchProject(
    String name,
    Map<String, String> files,
  ) async {
    final project = await Directory.systemTemp.createTemp('zapbird_app_');
    addTearDown(() => project.delete(recursive: true));
    await File('${project.path}/pubspec.yaml').writeAsString(
      'name: $name\ndependencies:\n  flutter:\n    sdk: flutter\n',
    );
    await Directory('${project.path}/lib').create();
    for (final entry in files.entries) {
      await File('${project.path}/lib/${entry.key}').writeAsString(entry.value);
    }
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

  setUpAll(() async {
    if (hostPath == null) return;
    host = await BytecodeHost.open(Directory(hostPath));
    var directory = Directory.current.absolute;
    while (!File('${directory.path}/pubspec.lock').existsSync()) {
      directory = directory.parent;
    }
    root = directory;
  });
  setUp(() async {
    if (hostPath == null) return;
    pinned = PinnedBytecodeCompiler(host);
    resident = ResidentBytecodeCompiler(host);
    work = await Directory.systemTemp.createTemp('zapbird_resident_');
    project = await scratchProject('eq_app', {
      'main.dart': """
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'model.dart';

void main() => runApp(
  ChangeNotifierProvider(
    create: (_) => Counter(),
    child: MaterialApp(home: Text('one')),
  ),
);
""",
      'model.dart': """
import 'package:flutter/foundation.dart';

class Counter extends ChangeNotifier {
  int value = 0;
  void increment() {
    value++;
    notifyListeners();
  }
}
""",
    });
  });
  tearDown(() async {
    if (hostPath == null) return;
    await resident.close();
    await work.delete(recursive: true);
  });

  Future<void> write(String name, String? content) async {
    final file = File('${project.path}/lib/$name');
    if (content == null) {
      await file.delete();
      return;
    }
    await file.writeAsString(content);
    // Two writes can share a modification time on some file systems.
    await file.setLastModified(DateTime.now().add(Duration(seconds: _tick++)));
  }

  Future<List<int>> fresh(String module) => pinned.compile(
    project: project,
    package: 'eq_app',
    work: work,
    module: module,
  );

  Future<List<int>> kept(String module, [List<String> changed = const []]) =>
      resident.compile(
        project: project,
        package: 'eq_app',
        work: work,
        module: module,
        changed: changed,
      );

  Future<void> same(String module, [List<String> changed = const []]) async {
    final a = await kept(module, changed);
    final b = await fresh(module);
    expect(a.length, b.length, reason: 'size of $module');
    expect(a, b, reason: 'bytes of $module');
  }

  String uri(String name) => Uri.file('${project.path}/lib/$name').toString();

  test('the first compile matches', () async {
    await same('m1');
  }, skip: skip);

  test('an edit that is told about matches', () async {
    await same('m1');
    await write(
      'main.dart',
      File(
        '${project.path}/lib/main.dart',
      ).readAsStringSync().replaceAll('one', 'two'),
    );
    await same('m2', [uri('main.dart')]);
    await write(
      'model.dart',
      File(
        '${project.path}/lib/model.dart',
      ).readAsStringSync().replaceAll('value++', 'value += 2'),
    );
    await same('m3', [uri('model.dart')]);
  }, skip: skip);

  test('an edit that is not told about is found and matches', () async {
    await same('m1');
    await write(
      'model.dart',
      File(
        '${project.path}/lib/model.dart',
      ).readAsStringSync().replaceAll('value++', 'value += 3'),
    );
    await same('m2');
  }, skip: skip);

  test(
    'an edit to the file that uses the project\'s other classes is accepted',
    () async {
      // The validator must know the other libraries belong to the project.
      await same('m1');
      await write(
        'main.dart',
        File('${project.path}/lib/main.dart').readAsStringSync().replaceAll(
          "Text('one')",
          "Text('\${Counter().value}')",
        ),
      );
      await same('m2', [uri('main.dart')]);
    },
    skip: skip,
  );

  test('an error is reported and the fix compiles and matches', () async {
    await same('m1');
    final good = File('${project.path}/lib/model.dart').readAsStringSync();
    await write('model.dart', '$good\nint broken = "text";\n');
    await expectLater(
      kept('m2', [uri('model.dart')]),
      throwsA(
        isA<BytecodeCompileException>().having(
          (e) => e.message,
          'message',
          contains('Error:'),
        ),
      ),
    );
    await write('model.dart', good);
    await same('m3', [uri('model.dart')]);
  }, skip: skip);

  test('what the validator refuses is refused the same way', () async {
    await same('m1');
    await write('model.dart', """
import 'package:flutter/foundation.dart';
class Counter extends ChangeNotifier {
  int value = 0;
  void poke() {
    dynamic thing = value;
    thing.anything();
  }
}
""");
    Future<String> message(Future<Object?> compile) async {
      try {
        await compile;
      } on BytecodeCompileException catch (error) {
        return error.message;
      }
      fail('The compile was accepted');
    }

    final a = await message(kept('m2', [uri('model.dart')]));
    final b = await message(fresh('m2'));
    expect(a, contains('Dynamic calls are not allowed'));
    expect(
      a.split('\n').first.split(':').last.trim(),
      b.split('\n').first.split(':').last.trim(),
    );
  }, skip: skip);

  test('a new file and a removed file match', () async {
    await same('m1');
    await write('extra.dart', 'int extra() => 7;\n');
    await write(
      'main.dart',
      "import 'extra.dart';\n${File('${project.path}/lib/main.dart').readAsStringSync()}\nfinal e = extra();\n",
    );
    await same('m2', [uri('extra.dart'), uri('main.dart')]);
    await write(
      'main.dart',
      File('${project.path}/lib/main.dart')
          .readAsStringSync()
          .replaceAll("import 'extra.dart';\n", '')
          .replaceAll('final e = extra();', ''),
    );
    await write('extra.dart', null);
    await same('m3', [uri('extra.dart'), uri('main.dart')]);
  }, skip: skip);

  test('a save is much faster than starting a compiler', () async {
    await kept('m1');
    final warm = Stopwatch()..start();
    await write(
      'main.dart',
      File(
        '${project.path}/lib/main.dart',
      ).readAsStringSync().replaceAll('one', 'three'),
    );
    await kept('m2', [uri('main.dart')]);
    warm.stop();
    final cold = Stopwatch()..start();
    await fresh('m2');
    // Both include writing the file and the project checks the server does not do
    // here; a kept compiler needs a fraction of a fresh one.
    expect(warm.elapsedMilliseconds * 3, lessThan(cold.elapsedMilliseconds));
    expect(resident.starts, 1);
  }, skip: skip);
}

var _tick = 10;
