import 'dart:io';
import 'dart:typed_data';

import 'package:test/test.dart';
import 'package:zapbird_protocol/zapbird_protocol.dart';
import 'package:zapbird_server/src/kernel/project_files.dart';
import 'package:zapbird_server/zapbird_server.dart';

import 'support/bytecode_fixture.dart';
import 'support/fake_toolchain.dart';

const app = "import 'package:dep/dep.dart';\nvoid main() { print(f()); }\n";

void main() {
  late Directory project;
  late Directory dep;
  late Directory hostDirectory;
  late FakeBytecodeCompiler compiler;
  late BytecodeProjectSource source;
  var tick = 10;

  Future<void> put(File file, String text) async {
    await file.parent.create(recursive: true);
    await file.writeAsString(text);
    // Whole seconds apart, so a write is never mistaken for the one before.
    await file.setLastModified(
      DateTime.now().add(Duration(seconds: tick += 3)),
    );
  }

  Future<void> configure({bool withDep = true}) async {
    final entries = [
      '{"name":"demo","rootUri":"../","packageUri":"lib/"}',
      if (withDep) '{"name":"dep","rootUri":"${dep.uri}","packageUri":"lib/"}',
    ];
    await put(
      File('${project.path}/.dart_tool/package_config.json'),
      '{"configVersion":2,"packages":[${entries.join(',')}]}',
    );
  }

  setUp(() async {
    project = await flutterProject(name: 'demo');
    dep = await Directory.systemTemp.createTemp('zapbird_dep_');
    await put(File('${dep.path}/pubspec.yaml'), 'name: dep\n');
    await put(File('${dep.path}/lib/dep.dart'), 'String f() => "a";');
    await put(File('${dep.path}/test/dep_test.dart'), 'void main() {}');
    await put(File('${dep.path}/README.md'), 'hello');
    await put(File('${project.path}/lib/main.dart'), app);
    await configure();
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
    await dep.delete(recursive: true);
    await hostDirectory.delete(recursive: true);
  });

  var output = 1;
  Future<String> build() async {
    compiler.output = Uint8List.fromList([output++, 2, 3]);
    return (await source.currentManifest())!.digest;
  }

  test(
    'the local package sources are in the summary, in a stable order',
    () async {
      final a = await ProjectFiles.read(project);
      final b = await ProjectFiles.read(project);
      expect(a.fingerprint, b.fingerprint);
      final paths = a.dartPaths.toList();
      expect(paths.where((p) => p.endsWith('/lib/dep.dart')), hasLength(1));
      expect(paths.any((p) => p.endsWith('dep_test.dart')), isFalse);
      final libraries = await localPackageLibraries(project);
      expect(libraries, hasLength(1));
      expect(libraries.single, endsWith('${dep.path.split('/').last}/lib'));
    },
  );

  test(
    'an edit in a path dependency triggers a build and needs a restart',
    () async {
      final first = await build();
      final builds = compiler.compiles;
      await put(File('${dep.path}/lib/dep.dart'), 'String f() => "b";');
      final second = await build();
      expect(compiler.compiles, builds + 1);
      expect(second, isNot(first));
      expect(
        source.patchSince(first, supported: PatchFeature.all),
        isA<RestartRequired>(),
      );
    },
  );

  test('files that are not source do not trigger a build', () async {
    await build();
    final builds = compiler.compiles;
    await put(File('${dep.path}/README.md'), 'changed');
    await put(File('${dep.path}/test/dep_test.dart'), 'void main() { 1; }');
    await put(File('${dep.path}/build/out.dart'), 'x');
    final stray = File('${dep.parent.path}/zapbird_unrelated.dart');
    await put(stray, 'x');
    addTearDown(stray.delete);
    await build();
    expect(compiler.compiles, builds);
  });

  test(
    'a dependency edit with a comment edit in the app is not "unchanged"',
    () async {
      final first = await build();
      await put(File('${dep.path}/lib/dep.dart'), 'String f() => "a"; // x');
      await put(File('${project.path}/lib/main.dart'), '// y\n$app');
      await build();
      final verdict = source.patchSince(first, supported: PatchFeature.all);
      expect(verdict, isA<RestartRequired>());
    },
  );

  test(
    'removing the dependency from the configuration rebuilds and restarts',
    () async {
      final first = await build();
      final builds = compiler.compiles;
      await configure(withDep: false);
      await put(
        File('${project.path}/lib/main.dart'),
        "void main() { print(1); }\n",
      );
      await build();
      expect(compiler.compiles, builds + 1);
      expect(
        source.patchSince(first, supported: PatchFeature.all),
        isA<RestartRequired>(),
      );
    },
  );

  test('a path dependency that is deleted cannot be patched over', () async {
    final first = await build();
    await dep.delete(recursive: true);
    await dep.create();
    await put(File('${project.path}/lib/main.dart'), "$app// x\n");
    await build();
    expect(
      source.patchSince(first, supported: PatchFeature.all),
      isA<RestartRequired>(),
    );
  });

  test(
    'a compile error leaves the last good build and its patch verdict',
    () async {
      final first = await build();
      await put(File('${dep.path}/lib/dep.dart'), 'String f() => "b";');
      final good = await build();
      compiler.failure = const BytecodeCompileException('broken dep');
      await put(File('${dep.path}/lib/dep.dart'), 'String f( => ;');
      await source.currentManifest();
      expect(source.status.error, 'compile_failed');
      expect(source.status.digest, good);
      expect(
        source.patchSince(first, supported: PatchFeature.all),
        isA<RestartRequired>(),
      );
      expect(
        source.patchSince(good, supported: PatchFeature.all),
        isA<PatchUnchanged>(),
      );
    },
  );
}
