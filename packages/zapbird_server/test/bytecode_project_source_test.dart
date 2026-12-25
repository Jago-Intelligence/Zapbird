import 'dart:io';
import 'dart:typed_data';

import 'package:test/test.dart';
import 'package:zapbird_runtime/zapbird_runtime.dart';
import 'package:zapbird_server/zapbird_server.dart';

import 'support/bytecode_fixture.dart';
import 'support/fake_toolchain.dart';

void main() {
  late Directory project;
  late Directory hostDirectory;
  late BytecodeHost host;
  late FakeBytecodeCompiler compiler;
  late BytecodeProjectSource source;
  late FakeAssetBuilder assets;
  final diagnostics = <String>[];
  var compileErrors = 0;

  setUp(() async {
    project = await flutterProject(name: 'demo');
    hostDirectory = await hostFixture();
    host = await BytecodeHost.open(hostDirectory);
    compiler = FakeBytecodeCompiler();
    assets = FakeAssetBuilder();
    diagnostics.clear();
    compileErrors = 0;
    source = await BytecodeProjectSource.open(
      project,
      host: host,
      compiler: compiler,
      assets: assets,
      onDiagnostic: diagnostics.add,
      onCompileError: () => compileErrors++,
    );
  });
  tearDown(() async {
    await source.close();
    await project.delete(recursive: true);
    await hostDirectory.delete(recursive: true);
  });

  Future<void> edit(String text) async {
    final file = File('${project.path}/lib/main.dart');
    await file.writeAsString(text);
    // Modification times can share a tick on some file systems.
    await file.setLastModified(DateTime.now().add(const Duration(seconds: 5)));
  }

  var tick = 10;
  Future<void> write(String text) async {
    final file = File('${project.path}/lib/main.dart');
    await file.writeAsString(text);
    // Each write gets a time of its own, whole seconds apart.
    await file.setLastModified(
      DateTime.now().add(Duration(seconds: tick += 3)),
    );
  }

  test(
    'published downloads do not scan and compile another saved edit',
    () async {
      final first = (await source.currentManifest())!;
      final builds = compiler.compiles;
      await write('void main() { print(999); }');
      expect((await source.publishedManifest())!.digest, first.digest);
      await source.currentAssets();
      expect(compiler.compiles, builds);
      compiler.output = Uint8List.fromList([4, 5, 6]);
      final updated = (await source.currentManifest())!;
      expect(compiler.compiles, builds + 1);
      expect(updated.digest, isNot(first.digest));
      expect((await source.publishedManifest())!.digest, updated.digest);
    },
  );

  group('a save that changes nothing', () {
    test('is not built again, and a real change is', () async {
      await write('void main() { print(1); }');
      await source.currentManifest();
      final first = compiler.compiles;
      final digest = (await source.currentManifest())!.digest;
      await write('void main() { print(1); }');
      await source.currentManifest();
      expect(compiler.compiles, first, reason: 'same content, new time');
      await write('void main() { print(1); }');
      await source.currentManifest();
      expect(compiler.compiles, first);
      expect((await source.currentManifest())!.digest, digest);
      await write('void main() { print(2); }');
      await source.currentManifest();
      expect(compiler.compiles, first + 1);
    });

    test('is compiled when the content differs from what was built', () async {
      await write('void main() { print(1); }');
      await source.currentManifest();
      await write('void main() { print(2); }');
      await source.currentManifest();
      final built = compiler.compiles;
      await write('void main() { print(1); }');
      await source.currentManifest();
      expect(
        compiler.compiles,
        built + 1,
        reason: 'back to the first text is still an edit',
      );
    });

    test(
      'a failed build is tried again even if the text is the same',
      () async {
        await write('void main() { print(1); }');
        await source.currentManifest();
        compiler.failure = StateError('syntax');
        await write('void main() { oops }');
        await source.currentManifest();
        compiler.failure = null;
        final before = compiler.compiles;
        await write('void main() { oops }');
        await source.currentManifest();
        expect(compiler.compiles, before + 1);
      },
    );
  });

  group('native packages are checked again when the dependencies change', () {
    Future<void> addPlugin() async {
      final plugin = Directory('${project.path}/maps_ios')
        ..createSync(recursive: true);
      File('${plugin.path}/pubspec.yaml').writeAsStringSync(
        'name: maps_ios\nflutter:\n  plugin:\n    platforms:\n      ios:\n        pluginClass: MapsPlugin\n',
      );
      final config = File('${project.path}/.dart_tool/package_config.json');
      config.writeAsStringSync(
        '{"configVersion":2,"packages":[{"name":"maps_ios","rootUri":"../maps_ios/"}]}',
      );
      File('${project.path}/pubspec.yaml').writeAsStringSync(
        'name: demo\ndependencies:\n  flutter:\n    sdk: flutter\n  maps_ios: any\n',
      );
    }

    test('a plugin added after a good save is still refused', () async {
      await source.currentManifest();
      expect(source.status.error, isNull);
      await addPlugin();
      await edit('void main() { print(1); }');
      await source.currentManifest();
      expect(source.status.error, 'compile_failed');
      expect(diagnostics.last, contains('maps_ios'));
    });

    test('a code-only save does not repeat the check', () async {
      await source.currentManifest();
      final before = compiler.compiles;
      await edit('void main() { print(2); }');
      await source.currentManifest();
      expect(compiler.compiles, before + 1);
      expect(source.status.error, isNull);
    });
  });

  test(
    'the compiler is told which Dart files changed since it last ran',
    () async {
      await source.currentManifest();
      expect(compiler.changed.single, isEmpty);
      await edit('void main() { print(7); }');
      await source.currentManifest();
      expect(compiler.changed.last, [
        Uri.file(
          '${(await project.resolveSymbolicLinks())}/lib/main.dart',
        ).toString(),
      ]);
    },
  );

  group('restart', () {
    test(
      'a hot restart compiles again with a new module although nothing changed',
      () async {
        await source.currentManifest();
        final before = compiler.compiles;
        final modules = compiler.modules.length;
        await source.restart(full: false);
        expect(compiler.compiles, before + 1);
        expect(compiler.modules.last, isNot(compiler.modules[modules - 1]));
        expect(compiler.restarts, 0);
        expect(assets.builds, 1);
      },
    );

    test(
      'a full restart forgets the compiler and builds the assets again',
      () async {
        await source.currentManifest();
        await source.restart(full: true);
        expect(compiler.restarts, 1);
        expect(assets.builds, 2);
      },
    );

    test('nothing is rebuilt between restarts when nothing changed', () async {
      await source.currentManifest();
      await source.restart(full: false);
      final compiles = compiler.compiles;
      await source.currentManifest();
      expect(compiler.compiles, compiles);
    });

    test(
      'a restart of a project that does not build keeps the last good one and says why',
      () async {
        await source.currentManifest();
        final good = source.status.digest;
        compiler.failure = const BytecodeCompileException(
          'lib/main.dart:1:1: Error: nope',
        );
        await source.restart(full: false);
        expect(source.status.error, 'compile_failed');
        expect(source.status.digest, good);
        expect(source.diagnostics, contains('Error: nope'));
        compiler.failure = null;
        await source.restart(full: false);
        expect(source.status.error, isNull);
        expect(source.diagnostics, isNull);
      },
    );
  });

  group('keys and secrets', () {
    Future<void> opened({
      Future<DartDefines> Function()? defines,
      bool allowSecrets = false,
    }) async {
      await source.close();
      source = await BytecodeProjectSource.open(
        project,
        host: host,
        compiler: compiler,
        defines: defines,
        allowSecrets: allowSecrets,
        onDiagnostic: diagnostics.add,
      );
    }

    test(
      'defines reach the compiler, which is the only place they go',
      () async {
        await opened(defines: () => DartDefines.read(pairs: ['API=value-1']));
        await source.currentManifest();
        expect(compiler.defines.single, {'API': 'value-1'});
        expect(diagnostics, isEmpty);
      },
    );

    test('a changed define is a change to the project', () async {
      var value = 'one';
      await opened(defines: () async => DartDefines({'API': value}));
      await source.currentManifest();
      await source.currentManifest();
      expect(compiler.compiles, 1);
      value = 'two';
      await source.currentManifest();
      expect(compiler.compiles, 2);
      expect(compiler.defines.last, {'API': 'two'});
    });

    test('a broken defines file keeps the running project', () async {
      var broken = false;
      await opened(
        defines: () async => broken
            ? throw const DefinesException(
                'The defines file is not valid JSON.',
              )
            : DartDefines.none,
      );
      final good = (await source.currentManifest())!;
      broken = true;
      final kept = (await source.currentManifest())!;
      expect(kept.digest, good.digest);
      expect(source.status.error, 'compile_failed');
      expect(diagnostics.single, contains('not valid JSON'));
    });

    test('a broken defines file before the first build is an error', () async {
      await opened(
        defines: () async => throw const DefinesException('missing file'),
      );
      await expectLater(
        source.currentManifest(),
        throwsA(isA<BytecodeCompileException>()),
      );
    });

    test('a Firebase key iOS would crash on is not compiled', () async {
      await File('${project.path}/lib/main.dart').writeAsString(
        "const o = FirebaseOptions(apiKey: 'demo-api-key', appId: 'a');",
      );
      await opened();
      await expectLater(
        source.currentManifest(),
        throwsA(isA<UnsafeFirebaseOptions>()),
      );
      expect(compiler.compiles, 0);
    });

    test('a project holding a server key is not compiled', () async {
      final file = File('${project.path}/lib/main.dart');
      await file.writeAsString("const k = 'sk_live_${'a1b2c3d4' * 4}';");
      await opened();
      await expectLater(
        source.currentManifest(),
        throwsA(isA<SecretsInProject>()),
      );
      expect(compiler.compiles, 0);
      expect(source.status.error, 'compile_failed');
    });

    test('--allow-secrets sends it anyway', () async {
      final file = File('${project.path}/lib/main.dart');
      await file.writeAsString("const k = 'sk_live_${'a1b2c3d4' * 4}';");
      await opened(allowSecrets: true);
      await source.currentManifest();
      expect(compiler.compiles, 1);
    });

    test('a define holding a server key is not compiled', () async {
      await opened(
        defines: () => DartDefines.read(pairs: ['STRIPE=sk_live_${'q' * 24}']),
      );
      await expectLater(
        source.currentManifest(),
        throwsA(isA<SecretsInProject>()),
      );
      expect(compiler.defines, isEmpty);
    });

    test('removing the key lets the project through', () async {
      final file = File('${project.path}/lib/main.dart');
      await file.writeAsString("const k = 'sk_live_${'a1b2c3d4' * 4}';");
      await opened();
      await expectLater(
        source.currentManifest(),
        throwsA(isA<SecretsInProject>()),
      );
      await edit('const k = String.fromEnvironment("STRIPE");');
      await source.currentManifest();
      expect(compiler.compiles, 1);
      expect(source.status.error, isNull);
    });
  });

  group('assets', () {
    Future<void> touchAsset(String text) async {
      final file = File('${project.path}/assets/data.json');
      await file.parent.create(recursive: true);
      await file.writeAsString(text);
      await file.setLastModified(
        DateTime.now().add(const Duration(seconds: 5)),
      );
    }

    test('the artifact names the asset bundle and serves its files', () async {
      final manifest = (await source.currentManifest())!;
      final bundle = (await source.currentAssets())!;
      expect(manifest.assets, bundle.digest);
      expect(bundle.files.map((f) => f.path), ['assets/backend.json']);
      final bytes = <int>[];
      await source.openAsset(bundle.files.single.digest).forEach(bytes.addAll);
      expect(String.fromCharCodes(bytes), '{"mode":"demo"}');
      expect(() => source.openAsset('0' * 64), throwsStateError);
    });

    test('what the build writes into .dart_tool is not an edit', () async {
      assets.onBuild = (project) async {
        final file = File('${project.path}/.dart_tool/package_config.json');
        await file.writeAsString('{"configVersion":2,"packages":[],"x":1}');
        await file.setLastModified(
          DateTime.now().add(const Duration(seconds: 9)),
        );
      };
      await source.currentManifest();
      await source.currentManifest();
      await source.currentManifest();
      expect(assets.builds, 1);
      expect(compiler.compiles, 1);
    });

    test('a Dart edit does not rebuild the assets', () async {
      await source.currentManifest();
      await edit('void main() { print(1); }');
      await source.currentManifest();
      expect(assets.builds, 1);
      expect(compiler.compiles, 2);
    });

    test('an asset edit rebuilds them and gives a new artifact', () async {
      final first = (await source.currentManifest())!;
      assets.files = {'assets/backend.json': '{"mode":"other"}'};
      await touchAsset('{}');
      final second = (await source.currentManifest())!;
      expect(assets.builds, 2);
      expect(second.assets, isNot(first.assets));
      expect(second.digest, isNotNull);
      final bundle = (await source.currentAssets())!;
      expect(bundle.digest, second.assets);
    });

    test('assets that fail to build keep the last good project', () async {
      final good = (await source.currentManifest())!;
      assets.failure = StateError('bad asset path');
      await touchAsset('{}');
      final kept = (await source.currentManifest())!;
      expect(kept.digest, good.digest);
      expect(kept.assets, good.assets);
      expect(source.status.error, 'compile_failed');
      expect(diagnostics.single, contains('bad asset path'));
      expect((await source.currentAssets())!.digest, good.assets);
    });

    test('a failed compile does not leave built assets behind', () async {
      await source.currentManifest();
      compiler.failure = const BytecodeCompileException('broken');
      await touchAsset('{}');
      await source.currentManifest();
      expect(assets.builds, 2);
      // The good bundle is kept and the one built for the failed compile is gone.
      expect(assets.created.first.existsSync(), isTrue);
      expect(assets.created.last.existsSync(), isFalse);
    });

    test('without a builder there are no assets', () async {
      final plain = await BytecodeProjectSource.open(
        project,
        host: host,
        compiler: compiler,
      );
      addTearDown(plain.close);
      final manifest = (await plain.currentManifest())!;
      expect(manifest.assets, isNull);
      expect(await plain.currentAssets(), isNull);
    });
  });

  test('the first read compiles and describes the artifact', () async {
    final manifest = (await source.currentManifest())!;
    expect(compiler.projects, ['demo']);
    expect(manifest.runtime.matches(bytecodeProfile), isTrue);
    expect(manifest.host, host.digest);
    expect(manifest.entrypoint.library, 'package:demo/main.dart');
    expect(manifest.entrypoint.function, bytecodeEntryFunction);
    expect(manifest.size, 3);
    expect(manifest.digest, hashOf([1, 2, 3]));
    expect(manifest.capabilities, isEmpty);
    final bytes = <int>[];
    await source.read(manifest.digest).forEach(bytes.addAll);
    expect(bytes, [1, 2, 3]);
    expect(source.status.digest, manifest.digest);
    expect(source.status.error, isNull);
  });

  test('every compile gets a module name of its own', () async {
    await source.currentManifest();
    await edit('void main() { print(1); }');
    await source.currentManifest();
    await edit('void main() { print(22222); }');
    await source.currentManifest();
    expect(compiler.modules, hasLength(3));
    expect(compiler.modules.toSet(), hasLength(3));
    for (final module in compiler.modules) {
      expect(module, matches(RegExp(r'^[A-Za-z0-9_-]{1,40}$')));
    }
  });

  test('an unchanged project is not compiled again', () async {
    await source.currentManifest();
    await source.currentManifest();
    await source.currentManifest();
    expect(compiler.compiles, 1);
  });

  test('overlapping reads share one compile', () async {
    await Future.wait([
      source.currentManifest(),
      source.currentManifest(),
      source.currentManifest(),
    ]);
    expect(compiler.compiles, 1);
  });

  test('a save compiles again and the digest follows the bytecode', () async {
    final first = (await source.currentManifest())!;
    compiler.output = Uint8List.fromList([9, 9, 9, 9]);
    await edit('void main() { print(1); }');
    final second = (await source.currentManifest())!;
    expect(compiler.compiles, 2);
    expect(second.digest, isNot(first.digest));
    expect(second.size, 4);
    expect(source.status.digest, second.digest);
  });

  test('a failed compile keeps the last good artifact and says so', () async {
    final good = (await source.currentManifest())!;
    compiler.failure = const BytecodeCompileException(
      'lib/main.dart: Error: x',
    );
    await edit('void main() { oops');
    final kept = (await source.currentManifest())!;
    expect(kept.digest, good.digest);
    expect(source.status.error, 'compile_failed');
    expect(source.status.digest, good.digest);
    expect(diagnostics.single, contains('Error: x'));
    expect(compileErrors, 1);
  });

  test('the same failing files are not compiled over and over', () async {
    await source.currentManifest();
    compiler.failure = const BytecodeCompileException('broken');
    await edit('void main() { oops');
    await source.currentManifest();
    await source.currentManifest();
    await source.currentManifest();
    expect(compiler.compiles, 2);
    expect(diagnostics, hasLength(1));
  });

  test('fixing the error clears the failure', () async {
    await source.currentManifest();
    compiler.failure = const BytecodeCompileException('broken');
    await edit('void main() { oops');
    await source.currentManifest();
    compiler.failure = null;
    compiler.output = Uint8List.fromList([7]);
    await edit('void main() { print(2); }');
    final fixed = (await source.currentManifest())!;
    expect(fixed.digest, hashOf([7]));
    expect(source.status.error, isNull);
  });

  test(
    'a first compile that fails is an error, with nothing to keep',
    () async {
      compiler.failure = const BytecodeCompileException('broken');
      await expectLater(
        source.currentManifest(),
        throwsA(isA<BytecodeCompileException>()),
      );
      expect(source.status.digest, isNull);
      expect(source.status.error, 'compile_failed');
    },
  );

  test('control characters in a diagnostic are not passed on', () async {
    await source.currentManifest();
    compiler.failure = const BytecodeCompileException('a\x1b[31mb\x07c');
    await edit('void main() { oops');
    await source.currentManifest();
    expect(diagnostics.single, isNot(contains('\x1b')));
    expect(diagnostics.single, isNot(contains('\x07')));
  });

  test('only a Flutter project can be opened', () async {
    final plain = await Directory.systemTemp.createTemp('zapbird_plain_');
    addTearDown(() => plain.delete(recursive: true));
    await File('${plain.path}/pubspec.yaml').writeAsString('name: plain\n');
    expect(
      BytecodeProjectSource.open(plain, host: host, compiler: compiler),
      throwsStateError,
    );
    final empty = await Directory.systemTemp.createTemp('zapbird_empty_');
    addTearDown(() => empty.delete(recursive: true));
    expect(
      BytecodeProjectSource.open(empty, host: host, compiler: compiler),
      throwsStateError,
    );
  });

  test('closing removes the scratch folder', () async {
    await source.close();
    await source.close();
  });
}
