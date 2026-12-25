import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';
import 'package:zapbird_protocol/zapbird_protocol.dart';
import 'package:zapbird_server/zapbird_server.dart';

void main() {
  late Directory project;
  late PhoneEditor editor;

  setUp(() async {
    project = await Directory.systemTemp.createTemp('zapbird_edit_');
    project = Directory(await project.resolveSymbolicLinks());
    await Directory('${project.path}/lib/ui').create(recursive: true);
    await File('${project.path}/lib/main.dart').writeAsString('void main() {}');
    await File('${project.path}/lib/ui/page.dart').writeAsString('// page');
    await File('${project.path}/pubspec.yaml').writeAsString('name: x');
    await File('${project.path}/lib/readme.md').writeAsString('notes');
    editor = PhoneEditor(project);
  });

  tearDown(() => project.delete(recursive: true));

  Matcher status(int code) =>
      throwsA(isA<ServerException>().having((e) => e.status, 'status', code));

  test('lists only the Dart files under lib, with their digests', () async {
    final listing = await editor.list();
    expect(listing.files.map((f) => f.path), [
      'lib/main.dart',
      'lib/ui/page.dart',
    ]);
    expect(listing.files.first.size, 14);
  });

  test('a file is read with the digest that a write must start from', () async {
    final file = await editor.read('lib/main.dart');
    expect(file.content, 'void main() {}');
    final listed = (await editor.list()).files.first;
    expect(file.digest, listed.digest);
  });

  test('a write replaces the file and returns the new digest', () async {
    final before = await editor.read('lib/main.dart');
    final result = await editor.write(
      FileWrite('lib/main.dart', 'void main() { print(1); }', before.digest),
    );
    final after = await editor.read('lib/main.dart');
    expect(after.content, 'void main() { print(1); }');
    expect(after.digest, result.digest);
    expect(
      Directory(
        '${project.path}/lib',
      ).listSync().whereType<File>().any((f) => f.path.contains('.tmp')),
      isFalse,
    );
  });

  test('a write from a stale version is refused and changes nothing', () async {
    final before = await editor.read('lib/main.dart');
    await File(
      '${project.path}/lib/main.dart',
    ).writeAsString('// changed here');
    await expectLater(
      editor.write(FileWrite('lib/main.dart', 'x', before.digest)),
      status(409),
    );
    expect(
      await File('${project.path}/lib/main.dart').readAsString(),
      '// changed here',
    );
  });

  test('a new file can be created, but only from an empty base', () async {
    await editor.write(FileWrite('lib/ui/new_page.dart', 'class A {}', ''));
    expect((await editor.read('lib/ui/new_page.dart')).content, 'class A {}');
    await expectLater(
      editor.write(FileWrite('lib/ui/other.dart', 'x', 'a' * 64)),
      status(409),
    );
    await expectLater(
      editor.write(FileWrite('lib/ui/new_page.dart', 'y', '')),
      status(409),
    );
  });

  test('a new file in a new folder is created under lib', () async {
    await editor.write(FileWrite('lib/deep/er/x.dart', 'int x = 1;', ''));
    expect(File('${project.path}/lib/deep/er/x.dart').existsSync(), isTrue);
  });

  test('anything but a Dart file under lib is refused', () async {
    for (final path in [
      'pubspec.yaml',
      'lib/readme.md',
      '../outside.dart',
      'lib/../pubspec.yaml',
      'test/a_test.dart',
      '/etc/passwd',
    ]) {
      await expectLater(editor.read(path), status(400), reason: path);
      await expectLater(
        editor.write(FileWrite(path, 'x', '')),
        status(400),
        reason: path,
      );
    }
    expect(
      await File('${project.path}/pubspec.yaml').readAsString(),
      'name: x',
    );
  });

  test('a link inside lib cannot lead out of the project', () async {
    final outside = await Directory.systemTemp.createTemp('zapbird_out_');
    addTearDown(() => outside.delete(recursive: true));
    await File('${outside.path}/secret.dart').writeAsString('secret');
    await Link('${project.path}/lib/escape').create(outside.path);
    await Link(
      '${project.path}/lib/file_link.dart',
    ).create('${outside.path}/secret.dart');
    await expectLater(editor.read('lib/escape/secret.dart'), status(400));
    await expectLater(
      editor.write(FileWrite('lib/escape/new.dart', 'x', '')),
      status(400),
    );
    await expectLater(editor.read('lib/file_link.dart'), status(400));
    await expectLater(
      editor.write(FileWrite('lib/file_link.dart', 'x', 'a' * 64)),
      status(400),
    );
    expect(File('${outside.path}/new.dart').existsSync(), isFalse);
    expect(await File('${outside.path}/secret.dart').readAsString(), 'secret');
  });

  test('lib itself cannot be a link outside the project', () async {
    final outside = await Directory.systemTemp.createTemp('zapbird_out_');
    addTearDown(() => outside.delete(recursive: true));
    await File('${outside.path}/secret.dart').writeAsString('secret');
    await Directory(
      '${project.path}/lib',
    ).rename('${project.path}/original_lib');
    await Link('${project.path}/lib').create(outside.path);
    await expectLater(editor.list(), status(400));
    await expectLater(editor.read('lib/secret.dart'), status(400));
    await expectLater(
      editor.write(FileWrite('lib/new.dart', 'x', '')),
      status(400),
    );
    expect(File('${outside.path}/new.dart').existsSync(), isFalse);
  });

  test('a file that is not text or too big is refused', () async {
    await File('${project.path}/lib/bin.dart').writeAsBytes([0xff, 0xfe, 0xfd]);
    await expectLater(editor.read('lib/bin.dart'), status(415));
    await File(
      '${project.path}/lib/big.dart',
    ).writeAsString('x' * (EditLimits.maxFileBytes + 1));
    await expectLater(editor.read('lib/big.dart'), status(413));
    expect(
      (await editor.list()).files.map((f) => f.path),
      isNot(contains('lib/big.dart')),
    );
  });

  test('a missing file is not found', () async {
    await expectLater(editor.read('lib/nope.dart'), status(404));
  });

  test('text with accents and symbols round trips as UTF-8', () async {
    const text = "const hello = 'héllo ✓ — 日本';";
    await editor.write(FileWrite('lib/text.dart', text, ''));
    expect(
      utf8.decode(await File('${project.path}/lib/text.dart').readAsBytes()),
      text,
    );
    expect((await editor.read('lib/text.dart')).content, text);
  });

  test('two writes from the same version cannot both win', () async {
    final base = (await editor.read('lib/main.dart')).digest;
    final results = await Future.wait([
      editor
          .write(FileWrite('lib/main.dart', '// one', base))
          .then<Object>((r) => r, onError: (Object e) => e),
      editor
          .write(FileWrite('lib/main.dart', '// two', base))
          .then<Object>((r) => r, onError: (Object e) => e),
    ]);
    expect(results.whereType<WriteResult>(), hasLength(1));
    expect(results.whereType<ServerException>().single.status, 409);
    expect(
      await File('${project.path}/lib/main.dart').readAsString(),
      '// one',
    );
  });

  test('a refused write leaves no temporary file in the project', () async {
    await expectLater(
      editor.write(FileWrite('lib/main.dart', '// x', 'wrongdigest')),
      throwsA(isA<ServerException>()),
    );
    final leftovers = await project
        .list(recursive: true)
        .where((e) => e.path.endsWith('.tmp'))
        .toList();
    expect(leftovers, isEmpty);
  });
}
