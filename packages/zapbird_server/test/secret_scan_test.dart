import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';
import 'package:zapbird_server/zapbird_server.dart';

String jwt(Map<String, Object?> claims) {
  String part(Object value) =>
      base64Url.encode(utf8.encode(jsonEncode(value))).replaceAll('=', '');
  return '${part({'alg': 'HS256'})}.${part(claims)}.c2lnbmF0dXJlc2ln';
}

void main() {
  late Directory project;
  setUp(() async {
    project = await Directory.systemTemp.createTemp('zapbird_secrets_');
    await Directory('${project.path}/lib').create();
  });
  tearDown(() => project.delete(recursive: true));

  Future<void> write(String path, String text) async {
    final file = File('${project.path}/$path');
    await file.parent.create(recursive: true);
    await file.writeAsString(text);
  }

  Future<List<String>> kinds([DartDefines defines = DartDefines.none]) async =>
      [
        for (final f in await scanForSecrets(project, defines: defines))
          f.toString(),
      ];

  test('keys meant for apps are not secrets', () async {
    await write('lib/main.dart', '''
const stripe = 'pk_live_${'a' * 24}';
const maps = 'AIza${'B' * 35}';
const sentry = 'https://abc123@o1.ingest.sentry.io/2';
const firebase = '1:123:ios:abc';
''');
    expect(await kinds(), isEmpty);
  });

  test(
    'server keys are found with their place and kind, not their value',
    () async {
      final secret = 'sk_live_${'a1b2c3d4' * 4}';
      await write('lib/pay.dart', "void a() {}\nconst key = '$secret';\n");
      final found = await scanForSecrets(project);
      expect(found.single.where, 'lib/pay.dart:2');
      expect(found.single.kind, 'a Stripe secret or restricted key');
      expect(found.single.toString(), isNot(contains(secret)));
      expect(SecretsInProject(found).message, isNot(contains(secret)));
    },
  );

  test('each kind is recognised', () async {
    await write('lib/a.dart', '''
const a = 'sk_test_${'x' * 20}';
const b = 'AKIA${'A' * 16}';
const c = 'ghp_${'a' * 36}';
const d = 'xoxb-1234567890-abcdef';
const e = 'SG.${'a' * 20}.${'b' * 20}';
const f = 'sk-ant-${'a' * 40}';
const g = '-----BEGIN PRIVATE KEY-----';
const h = '{"type": "service_account"}';
''');
    final found = await kinds();
    expect(found, hasLength(8));
  });

  test('a Supabase service_role key is found, the anon key is not', () async {
    await write('lib/db.dart', "const anon = '${jwt({'role': 'anon'})}';\n");
    expect(await kinds(), isEmpty);
    await write(
      'lib/db.dart',
      "const admin = '${jwt({'role': 'service_role'})}';\n",
    );
    expect((await kinds()).single, contains('service_role'));
  });

  test('assets and a root .env file are searched too', () async {
    await write('assets/config.json', '{"key": "sk_live_${'z' * 24}"}');
    await write('.env', 'STRIPE=sk_live_${'y' * 24}');
    final found = await kinds();
    expect(found.any((f) => f.startsWith('assets/config.json:1')), isTrue);
    expect(found.any((f) => f.startsWith('.env:1')), isTrue);
  });

  test('values given as defines are checked', () async {
    final defines = await DartDefines.read(
      pairs: ['STRIPE=sk_live_${'q' * 24}'],
    );
    expect(await kinds(defines), [
      'define STRIPE: a Stripe secret or restricted key',
    ]);
  });

  test('build output, tests and big or binary files are skipped', () async {
    final secret = "const k = 'sk_live_${'w' * 24}';";
    await write('build/x.dart', secret);
    await write('test/x_test.dart', secret);
    await write('ios/Runner/x.json', secret);
    await write('lib/photo.png', secret);
    await write('lib/big.dart', 'x' * (1024 * 1024 + 1));
    expect(await kinds(), isEmpty);
  });

  test('a project with no lib folder is fine', () async {
    await Directory('${project.path}/lib').delete();
    expect(await kinds(), isEmpty);
  });
}
