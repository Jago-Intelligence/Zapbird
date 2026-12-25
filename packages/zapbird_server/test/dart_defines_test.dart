import 'dart:io';

import 'package:test/test.dart';
import 'package:zapbird_server/zapbird_server.dart';

void main() {
  late Directory directory;
  setUp(() async {
    directory = await Directory.systemTemp.createTemp('zapbird_defines_');
  });
  tearDown(() => directory.delete(recursive: true));

  Future<String> write(String name, String text) async {
    final file = File('${directory.path}/$name');
    await file.writeAsString(text);
    return file.path;
  }

  Matcher rejects(String text) => throwsA(
    isA<DefinesException>().having((e) => e.message, 'message', contains(text)),
  );

  test('pairs are read like --dart-define', () async {
    final defines = await DartDefines.read(pairs: ['A=1', 'KEY=a=b']);
    expect(defines.values, {'A': '1', 'KEY': 'a=b'});
  });

  test('a JSON file takes strings, numbers and booleans', () async {
    final path = await write('d.json', '{"A": "x", "N": 3, "B": true}');
    expect((await DartDefines.read(file: path)).values, {
      'A': 'x',
      'N': '3',
      'B': 'true',
    });
  });

  test('an env file takes comments, quotes and blank lines', () async {
    final path = await write(
      '.env',
      '# keys\n\nA=1\nB="two words"\nC=\'three\'\n',
    );
    expect((await DartDefines.read(file: path)).values, {
      'A': '1',
      'B': 'two words',
      'C': 'three',
    });
  });

  test('a pair on the command line wins over the file', () async {
    final path = await write('d.json', '{"A": "file"}');
    final defines = await DartDefines.read(pairs: ['A=line'], file: path);
    expect(defines.values['A'], 'line');
  });

  test('bad input is refused without echoing a value', () async {
    expect(DartDefines.read(pairs: ['nokey']), rejects('--dart-define'));
    expect(DartDefines.read(pairs: ['1BAD=x']), rejects('valid define name'));
    expect(DartDefines.read(pairs: ['A.B=x']), rejects('valid define name'));
    expect(DartDefines.read(pairs: ['A=bell\u0007']), rejects('not allowed'));
    expect(
      DartDefines.read(file: '${directory.path}/missing.json'),
      rejects('does not exist'),
    );
    final broken = await write('broken.json', '{not json');
    expect(DartDefines.read(file: broken), rejects('not valid JSON'));
    final list = await write('list.json', '[1]');
    expect(DartDefines.read(file: list), rejects('one JSON object'));
    final nested = await write('nested.json', '{"A": {"b": 1}}');
    expect(
      DartDefines.read(file: nested),
      rejects('string, number or boolean'),
    );
  });

  test('limits on how many and how long', () async {
    expect(
      DartDefines.read(pairs: [for (var i = 0; i < 300; i++) 'K$i=1']),
      rejects('Too many'),
    );
    expect(
      DartDefines.read(pairs: ['A=${'x' * 5000}']),
      rejects('not allowed'),
    );
  });

  test('the digest changes with a value and not with order', () async {
    final a = await DartDefines.read(pairs: ['A=1', 'B=2']);
    final same = await DartDefines.read(pairs: ['B=2', 'A=1']);
    final other = await DartDefines.read(pairs: ['A=1', 'B=3']);
    expect(same.digest, a.digest);
    expect(other.digest, isNot(a.digest));
    expect(DartDefines.none.digest, isNot(a.digest));
    expect(DartDefines.none.isEmpty, isTrue);
  });

  test(
    'a file inside a git project that git would commit gets a warning',
    () async {
      await Process.run('git', [
        'init',
        '-q',
      ], workingDirectory: directory.path);
      final path = await write('keys.json', '{}');
      final warning = await DartDefines.commitWarning(path, directory);
      expect(warning, contains('.gitignore'));
      await write('.gitignore', 'keys.json\n');
      expect(await DartDefines.commitWarning(path, directory), isNull);
    },
  );

  test('a file outside the project has nothing to warn about', () async {
    final other = await Directory.systemTemp.createTemp('zapbird_other_');
    addTearDown(() => other.delete(recursive: true));
    final file = File('${other.path}/keys.json')..writeAsStringSync('{}');
    expect(await DartDefines.commitWarning(file.path, directory), isNull);
  });
}
