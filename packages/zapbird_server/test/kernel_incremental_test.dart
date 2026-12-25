import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';
import 'package:zapbird_protocol/zapbird_protocol.dart';
import 'package:zapbird_server/zapbird_server.dart';

import 'support/fake_compiler.dart';
import 'support/fake_toolchain.dart';

void main() {
  late Directory project;
  late Directory scratch;
  late FakeToolchain toolchain;
  late FakeCompiler compiler;
  late KernelProjectSource source;
  final diagnostics = <String>[];

  setUp(() async {
    project = await flutterProject();
    scratch = await Directory.systemTemp.createTemp('zapbird_fake_fes_');
    toolchain = FakeToolchain({
      'kernel_blob.bin': 'toolchain kernel',
      'assets/logo.png': 'png',
    });
    compiler = FakeCompiler(scratch);
    diagnostics.clear();
    source = await KernelProjectSource.open(
      project,
      toolchain: toolchain,
      compiler:
          ({
            required project,
            required flutter,
            required packages,
            required workspace,
          }) async => compiler,
      onDiagnostic: diagnostics.add,
    );
  });
  tearDown(() async {
    await source.close();
    await project.delete(recursive: true);
    await scratch.delete(recursive: true);
  });

  Future<void> touch(String relative, String text) async {
    final file = File('${project.path}/$relative');
    await file.parent.create(recursive: true);
    await file.writeAsString(text);
    // Modification times can share a tick on some file systems.
    await file.setLastModified(DateTime.now().add(const Duration(seconds: 5)));
  }

  var _edit = 0;

  /// Writes a Dart file whose size differs from every earlier edit, so the
  /// change is seen even where modification times are coarse.
  Future<void> edit(String relative) =>
      touch(relative, 'void main() {} // ${'x' * ++_edit}');

  Future<String> text(Stream<List<int>> stream) async =>
      utf8.decode(await stream.expand((chunk) => chunk).toList());

  Future<String> kernelText() async {
    final manifest = (await source.currentManifest())!;
    final kernel = manifest.files.firstWhere(
      (f) => f.path == 'kernel_blob.bin',
    );
    return text(source.openFile(kernel.digest));
  }

  test('the first bundle holds the incremental compiler\'s program', () async {
    await source.refresh();
    expect(await kernelText(), 'full kernel 1');
    expect(compiler.calls, ['reset', 'compile', 'accept']);
    final list = (await source.updates())!;
    expect(list.base, (await source.currentManifest())!.digest);
    expect(list.updates, isEmpty);
  });

  test('a Dart edit becomes a small update on the same bundle', () async {
    await source.refresh();
    final base = (await source.currentManifest())!.digest;
    await edit('lib/main.dart');
    await source.refresh();
    expect(toolchain.builds, 1);
    expect(compiler.calls.last, 'accept');
    expect(
      portablePath(compiler.recompiled.single.single),
      endsWith('lib/main.dart'),
    );
    final list = (await source.updates())!;
    expect(list.base, base);
    expect((await source.currentManifest())!.digest, base);
    final update = list.updates.single;
    expect(update.sequence, 1);
    expect(await text(source.openUpdate(update.digest)), 'delta 1 for 1 files');
    expect(update.size, 'delta 1 for 1 files'.length);
    await edit('lib/more.dart');
    await source.refresh();
    expect((await source.updates())!.updates.map((u) => u.sequence), [1, 2]);
  });

  test(
    'a compile error rejects the update and keeps the last good state',
    () async {
      await source.refresh();
      await edit('lib/main.dart');
      await source.refresh();
      compiler.errorsOnNextRecompile = ['lib/main.dart:1:1: Error: nope'];
      await edit('lib/main.dart');
      await source.refresh();
      expect(source.status.error, 'compile_failed');
      expect(compiler.calls.last, 'reject');
      expect((await source.updates())!.updates, hasLength(1));
      expect((await source.updates())!.error, 'compile_failed');
      expect(diagnostics.single, contains('Error: nope'));
      await edit('lib/main.dart');
      await source.refresh();
      expect(source.status.error, isNull);
      expect((await source.updates())!.updates, hasLength(2));
      // The retry compiled the file again, since the failed edit was rejected.
      expect(
        portablePath(compiler.recompiled.last.single),
        endsWith('lib/main.dart'),
      );
    },
  );

  test('a failed edit is not retried until a file changes', () async {
    await source.refresh();
    compiler.errorsOnNextRecompile = ['bad'];
    await edit('lib/main.dart');
    await source.refresh();
    final calls = compiler.calls.length;
    await source.refresh();
    expect(compiler.calls.length, calls);
  });

  test('a changed pubspec or asset builds a new bundle', () async {
    await source.refresh();
    final base = (await source.currentManifest())!.digest;
    await edit('lib/main.dart');
    await source.refresh();
    expect((await source.updates())!.updates, hasLength(1));
    toolchain.files = {'kernel_blob.bin': 'x', 'assets/logo.png': 'new png'};
    await touch('assets/logo.png', 'new png');
    await source.refresh();
    expect(toolchain.builds, 2);
    final list = (await source.updates())!;
    expect(list.base, isNot(base));
    expect(list.updates, isEmpty);
    expect(await kernelText(), 'full kernel 2');
  });

  test('files that never change the program are ignored', () async {
    await source.refresh();
    final calls = compiler.calls.length;
    await touch('README.md', 'notes');
    await source.refresh();
    expect(compiler.calls.length, calls);
    expect(toolchain.builds, 1);
  });

  test('rebase compiles everything again onto a new bundle', () async {
    await source.refresh();
    final base = (await source.currentManifest())!.digest;
    await edit('lib/main.dart');
    await source.refresh();
    await source.rebase();
    final list = (await source.updates())!;
    expect(list.base, isNot(base));
    expect(list.updates, isEmpty);
    expect(await kernelText(), 'full kernel 2');
    expect(toolchain.builds, 1, reason: 'assets are reused');
    final manifest = (await source.currentManifest())!;
    expect(manifest.files.map((f) => f.path), contains('assets/logo.png'));
    await edit('lib/main.dart');
    await source.refresh();
    expect((await source.updates())!.updates.single.sequence, 1);
  });

  test('a long history is folded into a new bundle', () async {
    await source.refresh();
    final base = (await source.currentManifest())!.digest;
    for (var i = 0; i < 64; i++) {
      await edit('lib/main.dart');
      await source.refresh();
    }
    final list = (await source.updates())!;
    expect(list.base, isNot(base));
    expect(list.updates, isEmpty);
  });

  test('without the compiler every change builds the project again', () async {
    final plain = await KernelProjectSource.open(
      project,
      toolchain: toolchain,
      compiler:
          ({
            required project,
            required flutter,
            required packages,
            required workspace,
          }) async => throw StateError('no snapshot'),
      onDiagnostic: diagnostics.add,
    );
    addTearDown(plain.close);
    await plain.refresh();
    expect(diagnostics.single, contains('Hot reload is unavailable'));
    await edit('lib/main.dart');
    await plain.refresh();
    expect(toolchain.builds, 2);
    expect((await plain.updates())!.updates, isEmpty);
  });

  test('an unknown update cannot be read', () async {
    await source.refresh();
    expect(() => source.openUpdate('a' * 64), throwsStateError);
  });

  test(
    'the compiler\'s message reaches the update list and clears with the error',
    () async {
      await source.refresh();
      compiler.errorsOnNextRecompile = ['lib/main.dart:1:1: Error: nope'];
      await edit('lib/main.dart');
      await source.refresh();
      final failed = (await source.updates())!;
      expect(failed.error, 'compile_failed');
      expect(failed.errorMessage, contains('Error: nope'));
      await edit('lib/main.dart');
      await source.refresh();
      final fixed = (await source.updates())!;
      expect(fixed.error, isNull);
      expect(fixed.errorMessage, isNull);
    },
  );

  test('a restart is counted and wakes runners that are waiting', () async {
    await source.refresh();
    final current = (await source.updates())!;
    expect(current.epoch, 0);
    final waiting = source.waitForUpdates(
      base: current.base,
      after: 0,
      failed: false,
      epoch: 0,
      timeout: const Duration(seconds: 5),
    );
    source.restart();
    final list = (await waiting)!;
    expect(list.epoch, 1);
    expect(list.base, current.base, reason: 'the bundle itself is unchanged');
    source.restart();
    expect((await source.updates())!.epoch, 2);
  });

  group('waiting for updates', () {
    Future<KernelUpdateList> wait(
      KernelUpdateList have, {
      Duration timeout = const Duration(seconds: 5),
      bool failed = false,
    }) async => (await source.waitForUpdates(
      base: have.base,
      after: have.updates.isEmpty ? 0 : have.updates.last.sequence,
      failed: failed,
      epoch: have.epoch,
      timeout: timeout,
    ))!;

    test('it returns at once when the caller is behind', () async {
      await source.refresh();
      final first = (await source.updates())!;
      await edit('lib/main.dart');
      await source.refresh();
      final timer = Stopwatch()..start();
      final list = await source.waitForUpdates(
        base: first.base,
        after: 0,
        failed: false,
        epoch: 0,
        timeout: const Duration(seconds: 5),
      );
      expect(list!.updates, hasLength(1));
      expect(timer.elapsedMilliseconds, lessThan(500));
    });

    test('it returns the moment a save has been compiled', () async {
      await source.refresh();
      final current = (await source.updates())!;
      final waiting = wait(current);
      await Future<void>.delayed(const Duration(milliseconds: 100));
      final timer = Stopwatch()..start();
      await edit('lib/main.dart');
      await source.refresh();
      final list = await waiting;
      expect(list.updates, hasLength(1));
      expect(timer.elapsedMilliseconds, lessThan(1000));
    });

    test('it returns a build error as news, and its end', () async {
      await source.refresh();
      final current = (await source.updates())!;
      final failing = wait(current);
      compiler.errorsOnNextRecompile = ['nope'];
      await edit('lib/main.dart');
      await source.refresh();
      expect((await failing).error, 'compile_failed');
      final recovered = wait(current, failed: true);
      await edit('lib/main.dart');
      await source.refresh();
      expect((await recovered).error, isNull);
    });

    test('it returns a new bundle', () async {
      await source.refresh();
      final current = (await source.updates())!;
      final waiting = wait(current);
      await source.rebase();
      expect((await waiting).base, isNot(current.base));
    });

    test('it gives the unchanged state when nothing happens', () async {
      await source.refresh();
      final current = (await source.updates())!;
      final list = await wait(
        current,
        timeout: const Duration(milliseconds: 150),
      );
      expect(list.base, current.base);
      expect(list.updates, isEmpty);
    });
  });
}
