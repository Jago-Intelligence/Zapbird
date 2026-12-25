import 'dart:io';
import 'dart:typed_data';

import 'package:test/test.dart';
import 'package:zapbird_protocol/zapbird_protocol.dart';
import 'package:zapbird_server/zapbird_server.dart';

import 'support/bytecode_fixture.dart';
import 'support/fake_toolchain.dart';

/// The test helpers are shell scripts. Windows has Git's sh, when Git is there.
final _sh = Platform.isWindows ? findOnPath('sh') ?? 'sh' : '/bin/sh';
final _noShell = Platform.isWindows && findOnPath('sh') == null
    ? 'no sh: install Git for Windows'
    : null;

ProcessModuleValidator shell(String script, {Duration? timeout}) =>
    ProcessModuleValidator(
      executable: _sh,
      arguments: (paths) => ['-c', script, 'sh', ...paths],
      timeout: timeout ?? const Duration(seconds: 5),
    );

final class _Counting implements PatchModuleValidator {
  _Counting(this.answer);
  final bool answer;
  final seen = <List<Uint8List>>[];
  @override
  Future<bool> accepts(List<Uint8List> modules) async {
    seen.add(modules);
    return answer;
  }

  @override
  Future<void> close() async {}
}

void main() {
  final bytes = [
    Uint8List.fromList([1, 2, 3]),
    Uint8List.fromList([4, 5]),
  ];

  group('process validator', () {
    test('accepts a helper that loads every module and says so', () async {
      expect(
        await shell(
          'test -s "\$1" && test -s "\$2" && echo LOADED',
        ).accepts(bytes),
        isTrue,
      );
    });
    test('hands the modules over in order', () async {
      expect(
        await shell(
          'test "\$(wc -c < "\$1")" -eq 3 && test "\$(wc -c < "\$2")" -eq 2 && echo LOADED',
        ).accepts(bytes),
        isTrue,
      );
    });
    test('rejects a crash, a signal, an error exit and silence', () async {
      for (final script in [
        'kill -ABRT \$\$',
        'echo LOADED; exit 1',
        'exit 0',
        'echo oops >&2; exit 3',
      ]) {
        expect(await shell(script).accepts(bytes), isFalse, reason: script);
      }
    });
    test('rejects a helper that hangs, and stops it', () async {
      final clock = Stopwatch()..start();
      final accepted = await shell(
        'sleep 30',
        timeout: const Duration(milliseconds: 300),
      ).accepts(bytes);
      expect(accepted, isFalse);
      expect(clock.elapsed, lessThan(const Duration(seconds: 5)));
    });
    test('rejects when the helper cannot be started', () async {
      final missing = ProcessModuleValidator(
        executable: '/nonexistent/helper',
        arguments: (paths) => paths,
      );
      expect(await missing.accepts(bytes), isFalse);
    });
    test('leaves no module file behind', () async {
      List<String>? seen;
      final validator = ProcessModuleValidator(
        executable: _sh,
        arguments: (paths) {
          seen = paths;
          return ['-c', 'echo LOADED'];
        },
      );
      await validator.accepts(bytes);
      expect(seen!.map((p) => File(p).existsSync()), everyElement(isFalse));
    });
  }, skip: _noShell);

  group('resident validator', () {
    late Directory directory;
    late File starts;
    setUp(() async {
      directory = await Directory.systemTemp.createTemp('fgo_resident_');
      starts = File('${directory.path}/starts');
    });
    tearDown(() => directory.delete(recursive: true));

    int started() => starts.existsSync() ? starts.readAsLinesSync().length : 0;

    ResidentModuleValidator helper(
      String body, {
      Duration? timeout,
      int maxLoads = 40,
    }) => ResidentModuleValidator(
      executable: _sh,
      arguments: (path) => [
        '-c',
        'echo start >> "${starts.path}"; test -s "\$1" || exit 1; echo LOADED; $body',
        'sh',
        path,
      ],
      timeout: timeout ?? const Duration(seconds: 5),
      maxLoads: maxLoads,
    );

    const serve =
        'while read -r p; do test -s "\$p" || exit 1; echo LOADED; done';
    final root = Uint8List.fromList([1, 2, 3]);
    final patch = Uint8List.fromList([4, 5]);

    test(
      'one helper serves many patches for the same running module',
      () async {
        final validator = helper(serve);
        addTearDown(validator.close);
        for (var i = 0; i < 5; i++) {
          expect(await validator.accepts([root, patch]), isTrue);
        }
        expect(started(), 1);
      },
    );

    test('a new running module starts a new helper', () async {
      final validator = helper(serve);
      addTearDown(validator.close);
      await validator.accepts([root, patch]);
      expect(
        await validator.accepts([
          Uint8List.fromList([9, 9]),
          patch,
        ]),
        isTrue,
      );
      expect(started(), 2);
    });

    test(
      'a patch that takes the helper down is refused, and the next one works',
      () async {
        final validator = helper(
          'while read -r p; do if test "\$(wc -c < "\$p")" -eq 1; then kill -ABRT \$\$; fi; echo LOADED; done',
        );
        addTearDown(validator.close);
        expect(
          await validator.accepts([
            root,
            Uint8List.fromList([7]),
          ]),
          isFalse,
        );
        expect(await validator.accepts([root, patch]), isTrue);
        expect(started(), 2);
      },
    );

    test('a helper that stops answering is refused and stopped', () async {
      final validator = helper(
        'while read -r p; do sleep 30; done',
        timeout: const Duration(milliseconds: 400),
      );
      addTearDown(validator.close);
      final clock = Stopwatch()..start();
      expect(await validator.accepts([root, patch]), isFalse);
      expect(clock.elapsed, lessThan(const Duration(seconds: 5)));
    });

    test('a helper that cannot load the running module is refused', () async {
      final validator = ResidentModuleValidator(
        executable: _sh,
        arguments: (path) => ['-c', 'exit 1', 'sh', path],
        timeout: const Duration(seconds: 2),
      );
      addTearDown(validator.close);
      expect(await validator.accepts([root, patch]), isFalse);
    });

    test('it starts again after as many modules as it is allowed', () async {
      final validator = helper(serve, maxLoads: 3);
      addTearDown(validator.close);
      for (var n = 0; n < 7; n++) {
        expect(
          await validator.accepts([
            root,
            Uint8List.fromList([4, n]),
          ]),
          isTrue,
        );
      }
      expect(started(), 3);
    });

    test('a patch the helper already took is not loaded again', () async {
      // The helper fails on a path it is sent twice, as the VM does for a module.
      final validator = helper(
        'seen=""; while read -r p; do case "\$seen" in *"\$p"*) exit 1;; esac; seen="\$seen \$p"; echo LOADED; done',
      );
      addTearDown(validator.close);
      expect(await validator.accepts([root, patch]), isTrue);
      expect(await validator.accepts([root, patch]), isTrue);
      expect(started(), 1);
    });

    test('checks one at a time', () async {
      final validator = helper(serve);
      addTearDown(validator.close);
      final results = await Future.wait([
        for (var i = 0; i < 6; i++) validator.accepts([root, patch]),
      ]);
      expect(results, everyElement(isTrue));
      expect(started(), 1);
    });
  }, skip: _noShell);

  group('patch verdict', () {
    late Directory project;
    late Directory hostDirectory;
    late FakeBytecodeCompiler compiler;
    var tick = 10;
    const base = "void main() {}\nclass H { String t() => 'one'; }\n";
    final said = <String>[];

    Future<BytecodeProjectSource> open(
      PatchModuleValidator? validator, {
      String? mode,
      Directory? refused,
    }) async {
      said.clear();
      project = await flutterProject(name: 'demo');
      hostDirectory = await hostFixture();
      compiler = FakeBytecodeCompiler();
      return BytecodeProjectSource.open(
        project,
        host: await BytecodeHost.open(hostDirectory),
        compiler: compiler,
        patchValidator: validator,
        patchMode: mode,
        onPatch: said.add,
        refused: refused,
      );
    }

    Future<String> build(
      BytecodeProjectSource source,
      String text,
      int n,
    ) async {
      final file = File('${project.path}/lib/main.dart');
      await file.writeAsString(text);
      await file.setLastModified(
        DateTime.now().add(Duration(seconds: tick += 3)),
      );
      compiler.output = Uint8List.fromList([n, 2, 3]);
      return (await source.currentManifest())!.digest;
    }

    tearDown(() async {
      await project.delete(recursive: true);
      await hostDirectory.delete(recursive: true);
    });

    final edited = base.replaceFirst("'one'", "'two'");

    /// The save was held back: the phone keeps what it runs. Gives the reason.
    Future<String> held(BytecodeProjectSource source, String phone) async {
      said.clear();
      expect(
        await source.patchVerdict(phone, phone, PatchFeature.all),
        isA<PatchUnchanged>(),
      );
      return said.firstWhere((line) => line.startsWith('Not applied yet:'));
    }

    test(
      'a patch is compiled against the running module and offered',
      () async {
        final validator = _Counting(true);
        final source = await open(validator);
        final first = await build(source, base, 1);
        await build(source, edited, 2);
        final verdict = await source.patchVerdict(
          first,
          first,
          PatchFeature.all,
        );
        expect(verdict, isA<PatchAvailable>());
        final patch = (verdict as PatchAvailable).patch;
        expect(patch.module, isNotNull);
        expect(patch.size, compiler.patchOutput.length);
        expect(patch.targetModule, compiler.patches.single.module);
        expect(
          patch.baseModule,
          compiler.modules.first,
          reason: 'the module the phone loaded',
        );
        expect(compiler.patches.single.root, compiler.modules.first);
        expect(compiler.patches.single.members.single, {
          'library': 'package:demo/main.dart',
          'owner': 'H',
          'kind': 'method',
          'name': 't',
        });
        expect(
          patch.members.single.features,
          contains(PatchFeature.generalBody),
        );
        // The helper saw the running module, then the patch.
        expect(validator.seen.single.map((m) => m.length), [3, 3]);
        expect(
          await source.readPatch(patch.module!).expand((c) => c).toList(),
          compiler.patchOutput,
        );
        await source.close();
      },
    );

    test(
      'a save after a phone asked is patched in the same pass as its build',
      () async {
        final source = await open(_Counting(true));
        final first = await build(source, base, 1);
        expect(
          await source.patchVerdict(first, first, PatchFeature.all),
          isA<PatchUnchanged>(),
        );
        await build(source, edited, 2);
        expect(compiler.withBuild, hasLength(1));
        expect(compiler.withBuild.single.root, compiler.modules.first);
        final verdict = await source.patchVerdict(
          first,
          first,
          PatchFeature.all,
        );
        expect(verdict, isA<PatchAvailable>());
        expect(compiler.patches, isEmpty, reason: 'no second compile');
        expect(
          (verdict as PatchAvailable).patch.targetModule,
          compiler.withBuild.single.patchModule,
        );
        await source.close();
      },
    );

    test('a phone on another build gets a patch of its own', () async {
      final source = await open(_Counting(true));
      final first = await build(source, base, 1);
      await source.patchVerdict(first, first, PatchFeature.all);
      await build(source, edited, 2);
      await build(source, base.replaceFirst("'one'", "'three'"), 3);
      // The patch made with the third build was for a phone on the second.
      final verdict = await source.patchVerdict(first, first, PatchFeature.all);
      expect(verdict, isA<PatchAvailable>());
      expect(compiler.patches, hasLength(1));
      await source.close();
    });

    test(
      'a patch made with the build that failed falls back to compiling one',
      () async {
        final source = await open(_Counting(true));
        final first = await build(source, base, 1);
        await source.patchVerdict(first, first, PatchFeature.all);
        compiler.patchWithBuild = false;
        await build(source, edited, 2);
        final verdict = await source.patchVerdict(
          first,
          first,
          PatchFeature.all,
        );
        expect(verdict, isA<PatchAvailable>());
        expect(compiler.patches, hasLength(1));
        await source.close();
      },
    );

    test('patches can be turned off', () async {
      final source = await open(_Counting(true), mode: 'off');
      final first = await build(source, base, 1);
      await build(source, edited, 2);
      final verdict = await source.patchVerdict(first, first, PatchFeature.all);
      expect(verdict, isA<RestartRequired>());
      expect(compiler.patches, isEmpty);
      await source.close();
    });

    test('on-request mode compiles a patch only when asked', () async {
      final source = await open(_Counting(true), mode: 'on-request');
      final first = await build(source, base, 1);
      await source.patchVerdict(first, first, PatchFeature.all);
      await build(source, edited, 2);
      expect(compiler.withBuild, isEmpty);
      expect(
        await source.patchVerdict(first, first, PatchFeature.all),
        isA<PatchAvailable>(),
      );
      expect(compiler.patches, hasLength(1));
      await source.close();
    });

    test('a module the helper rejects is never offered', () async {
      final source = await open(_Counting(false));
      final first = await build(source, base, 1);
      await build(source, edited, 2);
      expect(await held(source, first), contains('runtimeRejected'));
      await source.close();
    });

    test('without a module check nothing is offered', () async {
      final source = await open(null);
      final first = await build(source, base, 1);
      await build(source, edited, 2);
      expect(
        await source.patchVerdict(first, first, PatchFeature.all),
        isA<RestartRequired>(),
      );
      expect(compiler.patches, isEmpty);
      await source.close();
    });

    test(
      'a body the patch compiler cannot take is held, with its reason',
      () async {
        final source = await open(_Counting(true));
        final first = await build(source, base, 1);
        await build(source, edited, 2);
        compiler.patchFailure = const BytecodePatchUnsupported(
          'Unsupported: super call in H.t',
        );
        expect(await held(source, first), contains('super call'));
        await source.close();
      },
    );

    test('a compile failure of the patch is held', () async {
      final source = await open(_Counting(true));
      final first = await build(source, base, 1);
      await build(source, edited, 2);
      compiler.patchFailure = const BytecodeCompileException('boom');
      expect(await held(source, first), contains('boom'));
      await source.close();
    });

    test(
      'a runner without general bodies gets a restart, and no compile',
      () async {
        final source = await open(_Counting(true));
        final first = await build(source, base, 1);
        await build(source, edited, 2);
        final verdict = await source.patchVerdict(first, first, {
          PatchFeature.literalReturn,
        });
        expect(verdict, isA<RestartRequired>());
        expect(compiler.patches, isEmpty);
        await source.close();
      },
    );

    test('an unknown root is stale', () async {
      final source = await open(_Counting(true));
      final first = await build(source, base, 1);
      await build(source, edited, 2);
      final verdict = await source.patchVerdict(
        first,
        'f' * 64,
        PatchFeature.all,
      );
      expect(
        (verdict as RestartRequired).causes.single.reason,
        RestartReason.staleBase,
      );
      await source.close();
    });

    test('the root is kept however many saves follow', () async {
      final source = await open(_Counting(true));
      final first = await build(source, base, 1);
      await build(source, edited, 2);
      await source.patchVerdict(first, first, PatchFeature.all);
      for (var i = 0; i < 12; i++) {
        await build(source, base.replaceFirst("'one'", "'v$i'"), 10 + i);
      }
      final verdict = await source.patchVerdict(first, first, PatchFeature.all);
      expect(verdict, isA<PatchAvailable>());
      await source.close();
    });

    // A new supertype changes what objects are made of: it cannot be patched.
    final reshaped = base.replaceFirst(
      'class H {',
      'class H implements Comparable<H> {',
    );

    test('a held save does not compile or start the helper', () async {
      final validator = _Counting(true);
      final source = await open(validator);
      final first = await build(source, base, 1);
      await build(source, reshaped, 2);
      expect(await held(source, first), contains('declarations'));
      expect(validator.seen, isEmpty);
      expect(compiler.patches, isEmpty);
      await source.close();
    });

    test('after a restart is asked for, the phone loads the project', () async {
      final source = await open(_Counting(true));
      final first = await build(source, base, 1);
      await build(source, reshaped, 2);
      await held(source, first);
      compiler.output = Uint8List.fromList([3, 2, 3]);
      final fresh = (await source.restart(full: false))!.digest;
      expect(
        await source.patchVerdict(first, first, PatchFeature.all),
        isA<RestartRequired>(),
      );
      expect(said.last, 'Restarting the app on the phone, as asked');
      // What it loads is patched from then on.
      await build(source, reshaped.replaceFirst("'one'", "'two'"), 4);
      expect(
        await source.patchVerdict(fresh, fresh, PatchFeature.all),
        isA<PatchAvailable>(),
      );
      await source.close();
    });

    test('a restart reloads even when no code changed', () async {
      final source = await open(_Counting(true));
      final first = await build(source, base, 1);
      compiler.output = Uint8List.fromList([2, 2, 3]);
      await source.restart(full: false);
      expect(
        await source.patchVerdict(first, first, PatchFeature.all),
        isA<RestartRequired>(),
      );
      await source.close();
    });

    test('the build the phone runs is kept through many held saves', () async {
      final source = await open(_Counting(true));
      final first = await build(source, base, 1);
      await source.patchVerdict(first, first, PatchFeature.all);
      await build(source, edited, 2);
      await source.patchVerdict(first, first, PatchFeature.all);
      // The phone has applied one patch: it now runs a build that is not its root.
      final second = (await source.currentManifest())!.digest;
      await build(source, reshaped, 3);
      for (var i = 0; i < 12; i++) {
        await source.patchVerdict(second, first, PatchFeature.all);
        await build(source, reshaped.replaceFirst("'one'", "'v$i'"), 10 + i);
      }
      await held(source, second);
      // The edit is undone: the phone is patched from where it stayed.
      await build(source, base.replaceFirst("'one'", "'back'"), 40);
      expect(
        await source.patchVerdict(second, first, PatchFeature.all),
        isA<PatchAvailable>(),
      );
      await source.close();
    });

    test('a refused patch is kept for a look, a few at most', () async {
      final folder = await Directory.systemTemp.createTemp('zapbird_refused_');
      addTearDown(() => folder.delete(recursive: true));
      final source = await open(_Counting(false), refused: folder);
      final first = await build(source, base, 1);
      for (var i = 0; i < 7; i++) {
        await build(source, base.replaceFirst("'one'", "'r$i'"), 10 + i);
        await held(source, first);
      }
      final records = folder.listSync().whereType<Directory>().toList()
        ..sort((a, b) => a.path.compareTo(b.path));
      expect(records, hasLength(5));
      final last = records.last.path;
      expect(File('$last/patch.bytecode').existsSync(), isTrue);
      expect(File('$last/root.bytecode').existsSync(), isTrue);
      expect(
        File('$last/saved/main.dart').readAsStringSync(),
        contains("'r6'"),
      );
      expect(
        File('$last/root/main.dart').readAsStringSync(),
        contains("'one'"),
      );
      await source.close();
    });
  });
}
