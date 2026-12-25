import 'dart:convert';

import 'package:test/test.dart';
import 'package:zapbird_protocol/zapbird_protocol.dart';

void main() {
  batchTests();
  String hide(String text) => SecretRedactor.redact(text);

  test('known key shapes are hidden', () {
    for (final secret in [
      'sk-1234567890abcdef1234567890abcdef',
      'sk_live_abcdefghijklmnop1234',
      'AKIAABCDEFGHIJKLMNOP',
      'ghp_abcdefghijklmnopqrstuvwxyz0123456789',
      'AIzaSyA-abcdefghijklmnopqrstuvwxyz01234',
      'eyJhbGciOiJIUzI1NiJ9.eyJyb2xlIjoiYW5vbiJ9.abcdefghijk_lmnop',
    ]) {
      final out = hide('failed with $secret while sending');
      expect(out, isNot(contains(secret)), reason: secret);
      expect(out, contains('[hidden'));
      expect(out, startsWith('failed with'));
    }
  });

  test('headers and assignments lose their values and keep their names', () {
    expect(
      hide('Authorization: Bearer abcdef1234567890abcdef'),
      allOf(contains('Authorization'), isNot(contains('abcdef1234567890'))),
    );
    expect(hide('apiKey=hunter2hunter2'), 'apiKey=[hidden]');
    expect(hide('{"password": "correct-horse"}'), '{"password": "[hidden]"}');
    expect(
      hide('GET https://x.test/a?access_token=abc123xyz789&page=2'),
      'GET https://x.test/a?access_token=[hidden]&page=2',
    );
    expect(
      hide("DEEPSEEK_API_KEY: 'zzzzzzzzzz'"),
      "DEEPSEEK_API_KEY: '[hidden]'",
    );
  });

  test('private key blocks are removed whole', () {
    final out = hide(
      'x\n-----BEGIN PRIVATE KEY-----\nMIIabc\ndef\n-----END PRIVATE KEY-----\ny',
    );
    expect(out, 'x\n[hidden private key]\ny');
  });

  test('ordinary text and short values are left alone', () {
    const text = 'Null check operator used on a null value at main.dart:42';
    expect(hide(text), text);
    expect(hide('token: 12'), 'token: 12');
    expect(hide('The task keys are done'), 'The task keys are done');
  });

  test('hiding twice changes nothing more', () {
    final once = hide(
      'password=supersecret99 sk-1234567890abcdef1234567890abcdef',
    );
    expect(hide(once), once);
  });
}

void batchTests() {
  test('a log batch never carries a key, on the way out or in', () {
    final batch = ProjectLogBatch.of([
      const ProjectLogEntry(
        ProjectLogLevel.error,
        'request failed: Authorization: Bearer abcdef1234567890abcdef',
      ),
      const ProjectLogEntry(
        ProjectLogLevel.log,
        'key sk-1234567890abcdef1234567890abcdef',
      ),
    ]);
    for (final entry in batch.entries) {
      expect(entry.text, isNot(contains('abcdef1234567890')));
    }
    final decoded = ProjectLogBatch.decode(
      utf8.encode(jsonEncode(batch.toJson())),
    );
    expect(decoded.entries.last.text, contains('[hidden'));
  });
}
