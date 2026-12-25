import 'dart:io';
import 'dart:typed_data';

import 'package:test/test.dart';
import 'package:zapbird_protocol/zapbird_protocol.dart';
import 'package:zapbird_server/zapbird_server.dart';

import 'support/bytecode_fixture.dart';
import 'support/fake_toolchain.dart';

const base = '''
import 'package:flutter/widgets.dart';
void main() { runApp(const Home()); }
class Home extends StatelessWidget {
  const Home({super.key});
  String title() => 'one';
  @override
  Widget build(BuildContext context) => Text(title());
}
''';

void main() {
  late Directory project;
  late Directory hostDirectory;
  late FakeBytecodeCompiler compiler;
  late BytecodeProjectSource source;
  var tick = 10;

  setUp(() async {
    project = await flutterProject(name: 'demo');
    hostDirectory = await hostFixture();
    compiler = FakeBytecodeCompiler();
    source = await BytecodeProjectSource.open(
      project,
      host: await BytecodeHost.open(hostDirectory),
      compiler: compiler,
    );
  });
  tearDown(() async {
    await source.close();
    await project.delete(recursive: true);
    await hostDirectory.delete(recursive: true);
  });

  Future<void> write(String text, {String file = 'lib/main.dart'}) async {
    final f = File('${project.path}/$file');
    await f.writeAsString(text);
    await f.setLastModified(DateTime.now().add(Duration(seconds: tick += 3)));
  }

  var output = 1;
  Future<String> build(String text, {String file = 'lib/main.dart'}) async {
    await write(text, file: file);
    compiler.output = Uint8List.fromList([output++, 2, 3]);
    return (await source.currentManifest())!.digest;
  }

  PatchVerdict since(String digest) =>
      source.patchSince(digest, supported: PatchFeature.all);

  test(
    'a phone that downloaded a build gets its first patch made with the next build',
    () async {
      final first = await build(base);
      // The phone loads the build; it has not asked about patches yet.
      await source.read(first).drain<void>();
      await build(base.replaceFirst("'one'", "'two'"));
      expect(compiler.withBuild, hasLength(1));
      expect(compiler.withBuild.single.members.single['name'], 'title');
    },
  );

  test('a build nobody downloaded makes no patch with the next one', () async {
    await build(base);
    await build(base.replaceFirst("'one'", "'two'"));
    expect(compiler.withBuild, isEmpty);
  });

  test('a body edit is a patch from the build the runner holds', () async {
    final first = await build(base);
    final second = await build(base.replaceFirst("'one'", "'two'"));
    final verdict = since(first);
    expect(verdict, isA<PatchAvailable>());
    final patch = (verdict as PatchAvailable).patch;
    expect(patch.base, first);
    expect(patch.target, second);
    expect(patch.members.single.name, 'title');
    expect(patch.baseModule, compiler.modules.first);
    expect(patch.targetModule, compiler.modules.last);
  });

  test('saves in between do not matter: the patch spans them', () async {
    final first = await build(base);
    await build(base.replaceFirst("'one'", "'two'"));
    final third = await build(base.replaceFirst("'one'", "'three'"));
    final patch = (since(first) as PatchAvailable).patch;
    expect(patch.target, third);
  });

  test('the build the runner already runs needs nothing', () async {
    final first = await build(base);
    expect(since(first), isA<PatchUnchanged>());
  });

  test('a comment-only save needs nothing applied', () async {
    final first = await build(base);
    await build('// hi\n$base');
    expect(since(first), isA<PatchUnchanged>());
  });

  test('a new field that nothing uses yet needs nothing applied', () async {
    final first = await build(base);
    await build(
      base.replaceFirst('  const Home({', '  final int x = 1;\n  const Home({'),
    );
    expect(since(first), isA<PatchUnchanged>());
  });

  test('later edits carry what was added since the running build', () async {
    final first = await build(base);
    await source.read(first).drain<void>();
    // Save 1 adds a helper; save 2 uses it. The phone only applies save 2, and
    // its patch still holds the helper, which its build does not have.
    await build(
      base.replaceFirst(
        "  String title() => 'one';",
        "  String title() => 'one';\n  String loud() => 'LOUD';",
      ),
    );
    await build(
      base
          .replaceFirst(
            "  String title() => 'one';",
            "  String title() => 'one';\n  String loud() => 'LOUD';",
          )
          .replaceFirst('Text(title())', 'Text(title() + loud())'),
    );
    final made = compiler.withBuild.last;
    expect(made.members.map((m) => '${m['kind']} ${m['name']}'), {
      'method build',
      'add-method loud',
    });
    final verdict = source.patchSince(
      first,
      supported: PatchFeature.all,
      root: first,
    );
    expect(verdict, isA<PatchAvailable>());
    expect((verdict as PatchAvailable).patch.members.map((m) => m.name), [
      'build',
    ]);
  });

  test('a build the server no longer remembers is stale', () async {
    await build(base);
    await build(base.replaceFirst("'one'", "'two'"));
    final verdict = since('f' * 64) as RestartRequired;
    expect(verdict.causes.single.reason, RestartReason.staleBase);
  });

  test('a new dependency or pubspec change requires a restart', () async {
    final first = await build(base);
    await write(
      'name: demo\ndependencies:\n  flutter:\n    sdk: flutter\n  # x\n',
      file: 'pubspec.yaml',
    );
    await build(base.replaceFirst("'one'", "'two'"));
    final verdict = since(first) as RestartRequired;
    expect(verdict.causes.single.reason, RestartReason.project);
  });

  test(
    'a save that does not compile keeps the verdict for the last good build',
    () async {
      final first = await build(base);
      final second = await build(base.replaceFirst("'one'", "'two'"));
      compiler.failure = const BytecodeCompileException('boom');
      await write(base.replaceFirst("'one'", "'bad'"));
      await source.currentManifest();
      expect(source.status.error, 'compile_failed');
      final patch = (since(first) as PatchAvailable).patch;
      expect(patch.target, second);
    },
  );

  test('only the last builds are kept', () async {
    final first = await build(base);
    for (var i = 0; i < 9; i++) {
      await build(base.replaceFirst("'one'", "'v$i'"));
    }
    final verdict = since(first) as RestartRequired;
    expect(verdict.causes.single.reason, RestartReason.staleBase);
  });

  group('safety', () {
    test('an edit to a part file requires a restart', () async {
      const main =
          "import 'package:flutter/widgets.dart';\npart 'p.dart';\nvoid main() {}\n";
      await write(
        'part of \'main.dart\';\nString f() => "a";\n',
        file: 'lib/p.dart',
      );
      final first = await build(main);
      await write(
        'part of \'main.dart\';\nString f() => "b";\n',
        file: 'lib/p.dart',
      );
      compiler.output = Uint8List.fromList([77, 2, 3]);
      await source.currentManifest();
      final verdict = since(first);
      expect(verdict, isA<RestartRequired>());
      expect(
        (verdict as RestartRequired).causes.single.where,
        contains('part'),
      );
    });

    test('a part directive added to the library requires a restart', () async {
      final first = await build(base);
      await write("part of 'main.dart';\n", file: 'lib/p.dart');
      await build("part 'p.dart';\n$base");
      expect(since(first), isA<RestartRequired>());
    });

    test('an edit to a path dependency requires a restart', () async {
      final dep = await Directory.systemTemp.createTemp('zapbird_dep_');
      addTearDown(() => dep.delete(recursive: true));
      await Directory('${dep.path}/lib').create();
      final file = File('${dep.path}/lib/dep.dart');
      await file.writeAsString('String f() => "a";');
      await write(
        'packages:\n  dep:\n    dependency: "direct main"\n    description:\n'
        '      path: "${dep.path}"\n      relative: false\n    source: path\n'
        '    version: "0.0.1"\nsdks:\n  dart: ">=3.0.0 <4.0.0"\n',
        file: 'pubspec.lock',
      );
      final first = await build(base);
      await file.writeAsString('String f() => "b";');
      await file.setLastModified(
        DateTime.now().add(const Duration(seconds: 90)),
      );
      await build('// touched\n$base');
      final verdict = since(first);
      expect(verdict, isA<RestartRequired>());
    });

    test(
      'a save that puts the phone\'s sources back needs nothing applied',
      () async {
        final first = await build(base);
        await build(base.replaceFirst("'one'", "'two'"));
        final third = await build(base);
        final verdict = since(first);
        expect(verdict, isA<PatchUnchanged>());
        expect((verdict as PatchUnchanged).target, third);
      },
    );

    test(
      'identical sources with other build inputs are not unchanged',
      () async {
        final first = await build(base);
        await write(
          'name: demo\ndependencies:\n  flutter:\n    sdk: flutter\n  # other\n',
          file: 'pubspec.yaml',
        );
        await build(base.replaceFirst("'one'", "'one' "));
        expect(since(first), isA<RestartRequired>());
      },
    );
  });
}
