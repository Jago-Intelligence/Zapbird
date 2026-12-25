import 'dart:io';

import 'package:test/test.dart';
import 'package:zapbird_server/zapbird_server.dart';

void main() {
  late Directory project;
  late List<List<String>> started;
  var clock = DateTime(2026);

  setUp(() async {
    project = await Directory.systemTemp.createTemp('fgo_open_');
    Directory('${project.path}/lib').createSync();
    File('${project.path}/lib/main.dart').writeAsStringSync('void main() {}');
    started = [];
  });
  tearDown(() => project.delete(recursive: true));

  EditorOpener opener({
    Map<String, String> environment = const {},
    Set<String> installed = const {},
  }) => EditorOpener(
    project,
    package: 'demo',
    environment: environment,
    start: (executable, arguments) async =>
        started.add([executable, ...arguments]),
    which: (name) => installed.contains(name) ? '/bin/$name' : null,
    now: () => clock = clock.add(const Duration(seconds: 1)),
  );

  String real(String relative) =>
      File('${project.path}/$relative').resolveSymbolicLinksSync();

  test('package, lib and file paths of the project open in VS Code', () async {
    final open = opener(installed: {'code'});
    expect(
      await open.open('package:demo/main.dart', line: 3, column: 5),
      'Opened lib/main.dart:3 in VS Code.',
    );
    expect(started.single, ['/bin/code', '-g', '${real('lib/main.dart')}:3:5']);
    await open.open('lib/main.dart', line: 1);
    await open.open(Uri.file(real('lib/main.dart')).toString());
    expect(started, hasLength(3));
  });

  test('a file outside the project is refused', () async {
    final open = opener(installed: {'code'});
    for (final file in [
      'package:other/main.dart',
      'lib/../../etc/passwd',
      'file:///etc/hosts',
      'lib/missing.dart',
    ]) {
      await expectLater(
        open.open(file),
        throwsA(
          isA<EditorOpenException>().having(
            (e) => e.problem,
            'problem',
            EditorOpenProblem.notInProject,
          ),
        ),
        reason: file,
      );
    }
    expect(started, isEmpty);
  });

  test('a link that leads out of the project is refused', () async {
    final outside = await Directory.systemTemp.createTemp('fgo_outside_');
    addTearDown(() => outside.delete(recursive: true));
    File('${outside.path}/secret.dart').writeAsStringSync('');
    Link(
      '${project.path}/lib/secret.dart',
    ).createSync('${outside.path}/secret.dart');
    await expectLater(
      opener(installed: {'code'}).open('lib/secret.dart'),
      throwsA(isA<EditorOpenException>()),
    );
  });

  test('ZAPBIRD_EDITOR chooses the command, without a shell', () async {
    await opener(
      environment: {'ZAPBIRD_EDITOR': 'nvim +{line} {file}'},
      installed: {'code'},
    ).open('lib/main.dart', line: 7);
    expect(started.single, ['nvim', '+7', real('lib/main.dart')]);
  });

  test('without an editor the default app opens the file', () async {
    final said = await opener().open('lib/main.dart', line: 2);
    expect(started.single, [
      Platform.isWindows
          ? 'explorer.exe'
          : Platform.isMacOS
          ? '/usr/bin/open'
          : 'xdg-open',
      real('lib/main.dart'),
    ]);
    expect(said, contains('lib/main.dart'));
  });

  test('taps in quick succession are held back', () async {
    final open = EditorOpener(
      project,
      package: 'demo',
      start: (executable, arguments) async =>
          started.add([executable, ...arguments]),
      which: (_) => null,
      now: () => DateTime(2026),
    );
    await open.open('lib/main.dart');
    await expectLater(
      open.open('lib/main.dart'),
      throwsA(
        isA<EditorOpenException>().having(
          (e) => e.problem,
          'problem',
          EditorOpenProblem.tooSoon,
        ),
      ),
    );
    expect(started, hasLength(1));
  });
}
