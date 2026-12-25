import 'dart:io';

import 'package:test/test.dart';
import 'package:zapbird_server/zapbird_server.dart';

void main() {
  late Directory project;
  setUp(() async {
    project = await Directory.systemTemp.createTemp('zapbird_firebase_');
    await Directory('${project.path}/lib').create();
  });
  tearDown(() => project.delete(recursive: true));

  Future<void> write(String path, String text) async {
    final file = File('${project.path}/lib/$path');
    await file.parent.create(recursive: true);
    await file.writeAsString(text);
  }

  String options(String key) =>
      '''
const options = FirebaseOptions(
  apiKey: '$key',
  appId: '1:1234:ios:abcd',
  messagingSenderId: '1234',
  projectId: 'demo',
);
''';

  test('a real-shaped key passes', () async {
    await write('a.dart', options('AIza${'B' * 35}'));
    expect(await badFirebaseKeys(project), isEmpty);
  });

  test('the placeholders people paste are found, with their line', () async {
    await write('a.dart', '// start\n${options('demo-api-key')}');
    expect(await badFirebaseKeys(project), ['lib/a.dart:2']);
    await write('a.dart', options('AIza${'B' * 30}'));
    expect(await badFirebaseKeys(project), hasLength(1));
    await write('a.dart', options('aIza${'B' * 35}'));
    expect(await badFirebaseKeys(project), hasLength(1));
    await write('a.dart', options('AIza${'B' * 34}!'));
    expect(await badFirebaseKeys(project), hasLength(1));
  });

  test('other apiKey arguments are left alone', () async {
    await write(
      'a.dart',
      "final stripe = Config(apiKey: 'x');\nfinal maps = Maps(apiKey: 'short');",
    );
    expect(await badFirebaseKeys(project), isEmpty);
  });

  test(
    'a key that is not written out cannot be checked and is not refused',
    () async {
      await write(
        'a.dart',
        'final o = FirebaseOptions(apiKey: key, appId: a);',
      );
      expect(await badFirebaseKeys(project), isEmpty);
    },
  );

  test('each bad options is reported separately', () async {
    await write('a.dart', options('bad1'));
    await write('b/c.dart', options('bad2'));
    expect(await badFirebaseKeys(project), hasLength(2));
  });

  test('the report names the shape and not the key', () async {
    await write('a.dart', options('placeholder-key'));
    final error = UnsafeFirebaseOptions(await badFirebaseKeys(project));
    expect(error.message, contains('39 characters'));
    expect(error.message, isNot(contains('placeholder-key')));
  });

  test('a project with no lib folder is fine', () async {
    await Directory('${project.path}/lib').delete();
    expect(await badFirebaseKeys(project), isEmpty);
  });

  test(
    'the example that starts Firebase from options is not refused',
    () async {
      var root = Directory.current.absolute;
      while (!File('${root.path}/pubspec.lock').existsSync()) {
        root = root.parent;
      }
      expect(
        await badFirebaseKeys(Directory('${root.path}/examples/demoapp')),
        isEmpty,
      );
    },
  );
}
