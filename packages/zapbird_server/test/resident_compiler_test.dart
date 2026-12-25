import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';
import 'package:zapbird_server/zapbird_server.dart';

import 'support/bytecode_fixture.dart';
import 'support/fake_toolchain.dart';

void main() {
  late Directory project;
  late Directory work;
  late Directory hostDirectory;
  late BytecodeHost host;
  late String marker;
  final compilers = <ResidentBytecodeCompiler>[];

  setUp(() async {
    project = await flutterProject(name: 'demo');
    work = await Directory.systemTemp.createTemp('zapbird_resident_');
    hostDirectory = await hostFixture();
    host = await BytecodeHost.open(hostDirectory);
    marker = '${work.path}/marker';
  });
  tearDown(() async {
    for (final compiler in compilers) {
      await compiler.close();
    }
    compilers.clear();
    await project.delete(recursive: true);
    await work.delete(recursive: true);
    await hostDirectory.delete(recursive: true);
  });

  ResidentBytecodeCompiler compiler(
    String mode, {
    Duration timeout = const Duration(seconds: 30),
  }) {
    final script =
        '${Directory.current.path}/test/support/fake_resident_worker.dart';
    final made = ResidentBytecodeCompiler(
      host,
      timeout: timeout,
      launcher: (host, arguments) => Process.start(
        Platform.resolvedExecutable,
        [script],
        environment: {'FAKE_MODE': mode, 'FAKE_MARKER': marker},
      ),
    );
    compilers.add(made);
    return made;
  }

  Future<String> compile(
    ResidentBytecodeCompiler c, {
    String module = 'm1',
    Map<String, String> defines = const {},
    List<String> changed = const [],
  }) async => utf8.decode(
    await c.compile(
      project: project,
      package: 'demo',
      work: work,
      module: module,
      defines: defines,
      changed: changed,
    ),
  );

  test('one compiler serves many saves', () async {
    final c = compiler('ok');
    expect(await compile(c, module: 'a'), contains('module=a served=1'));
    expect(
      await compile(c, module: 'b', changed: ['file:///p/lib/main.dart']),
      allOf(contains('module=b served=2'), contains('file:///p/lib/main.dart')),
    );
    expect(c.starts, 1);
  });

  test(
    'what the compiler reports is shown as the project compiler would',
    () async {
      final c = compiler('error');
      await expectLater(
        compile(c),
        throwsA(
          isA<BytecodeCompileException>().having(
            (e) => e.message,
            'message',
            contains('Error: boom'),
          ),
        ),
      );
      // A project's error is not the compiler's: it is kept for the next save.
      expect(c.starts, 1);
      await expectLater(compile(c), throwsA(isA<BytecodeCompileException>()));
      expect(c.starts, 1);
    },
  );

  test('a new compiler starts when the defines change', () async {
    final c = compiler('ok');
    await compile(c);
    await compile(c, defines: {'KEY': 'one'});
    expect(c.starts, 2);
    await compile(c, defines: {'KEY': 'one'});
    expect(c.starts, 2);
    await compile(c, defines: {'KEY': 'two'});
    expect(c.starts, 3);
    expect(File('${work.path}/defines.json').existsSync(), isFalse);
  });

  test(
    'a compiler that loses its state is replaced and the save still compiles',
    () async {
      final c = compiler('fatal-once');
      expect(await compile(c), contains('served=1'));
      expect(c.starts, 2);
    },
  );

  test('a compiler that keeps failing is reported', () async {
    final c = compiler('fatal-always');
    await expectLater(
      compile(c),
      throwsA(
        isA<BytecodeCompileException>().having(
          (e) => e.message,
          'message',
          contains('stopped unexpectedly'),
        ),
      ),
    );
    expect(c.starts, 2);
  });

  test('a compiler that has exited is started again', () async {
    final c = compiler('die-after-first');
    await compile(c);
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(await compile(c, module: 'b'), contains('module=b'));
    expect(c.starts, 2);
  });

  test('a compiler that stops answering is given up on', () async {
    final c = compiler('hang', timeout: const Duration(milliseconds: 600));
    await expectLater(
      compile(c),
      throwsA(
        isA<BytecodeCompileException>().having(
          (e) => e.message,
          'message',
          contains('too long'),
        ),
      ),
    );
  });

  test('a compiler that never says it is ready is given up on', () async {
    final c = compiler(
      'silent-start',
      timeout: const Duration(milliseconds: 600),
    );
    await expectLater(compile(c), throwsA(isA<BytecodeCompileException>()));
  });

  test('a restart starts a fresh compiler for the next compile', () async {
    final c = compiler('ok');
    expect(await compile(c, module: 'a'), contains('served=1'));
    await c.restart();
    expect(await compile(c, module: 'b'), contains('served=1'));
    expect(c.starts, 2);
  });

  test('compiles do not overlap', () async {
    final c = compiler('ok');
    final results = await Future.wait([
      compile(c, module: 'a'),
      compile(c, module: 'b'),
      compile(c, module: 'c'),
    ]);
    expect(results.map((r) => r.split(' ')[1]), [
      'served=1',
      'served=2',
      'served=3',
    ]);
  });

  test('a closed compiler refuses work and leaves nothing running', () async {
    final c = compiler('ok');
    await compile(c);
    await c.close();
    await expectLater(compile(c), throwsA(isA<BytecodeCompileException>()));
  });

  test('the package configuration and entry are written once', () async {
    final c = compiler('ok');
    await compile(c);
    final entry = File('${work.path}/entry.dart');
    final first = entry.lastModifiedSync();
    await Future<void>.delayed(const Duration(milliseconds: 1100));
    await compile(c, module: 'b');
    expect(entry.lastModifiedSync(), first);
  });
}
