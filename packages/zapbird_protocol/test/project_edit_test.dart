import 'dart:convert';

import 'package:test/test.dart';
import 'package:zapbird_protocol/zapbird_protocol.dart';

const digest =
    'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';

List<int> bytes(Object? value) => utf8.encode(jsonEncode(value));

void main() {
  connectTests();
  group('paths', () {
    test('only Dart files under lib are editable', () {
      expect(EditPaths.valid('lib/main.dart'), isTrue);
      expect(EditPaths.valid('lib/ui/pages/sign_in_page.dart'), isTrue);
      for (final bad in [
        'main.dart',
        'lib/../pubspec.yaml',
        'lib/../../etc/passwd.dart',
        '/lib/main.dart',
        'lib//main.dart',
        'lib/main.dart/',
        'lib/.hidden/a.dart',
        'lib/main.txt',
        'pubspec.yaml',
        'test/a_test.dart',
        'lib/a b.dart',
        'lib/${'a' * 300}.dart',
      ]) {
        expect(EditPaths.valid(bad), isFalse, reason: bad);
      }
    });
  });

  group('listing', () {
    test('survives the wire', () {
      final listing = FileListing([EditableFile('lib/main.dart', 12, digest)]);
      final back = FileListing.decode(bytes(listing.toJson()));
      expect(back.files.single.path, 'lib/main.dart');
      expect(back.files.single.size, 12);
    });

    test('refuses a path outside lib and too many files', () {
      expect(
        () => FileListing.decode(
          bytes({
            'schemaVersion': 1,
            'files': [
              {'path': '../x.dart', 'size': 1, 'digest': digest},
            ],
          }),
        ),
        throwsA(isA<ContractException>()),
      );
      expect(
        () => FileListing.decode(
          bytes({
            'schemaVersion': 1,
            'files': List.filled(EditLimits.maxFiles + 1, {
              'path': 'lib/a.dart',
              'size': 1,
              'digest': digest,
            }),
          }),
        ),
        throwsA(isA<ContractException>()),
      );
    });
  });

  group('content and writes', () {
    test('a file survives the wire', () {
      const file = FileContent('lib/main.dart', 'void main() {}', digest);
      final back = FileContent.decode(bytes(file.toJson()));
      expect(back.content, 'void main() {}');
      expect(back.digest, digest);
    });

    test('a write names its path, text and the digest it started from', () {
      final write = FileWrite('lib/main.dart', 'x', digest);
      final back = FileWrite.decode(bytes(write.toJson()));
      expect(back.base, digest);
      expect(FileWrite('lib/new.dart', 'x', '').toJson()['base'], '');
      expect(
        FileWrite.decode(
          bytes(FileWrite('lib/new.dart', 'x', '').toJson()),
        ).base,
        '',
      );
    });

    test('a write that is too big, has a NUL or a bad path is refused', () {
      expect(
        () => FileWrite.decode(
          bytes({
            'schemaVersion': 1,
            'path': 'lib/a.dart',
            'content': 'x' * (EditLimits.maxFileBytes + 1),
            'base': '',
          }),
        ),
        throwsA(isA<ContractException>()),
      );
      expect(
        () => FileWrite.decode(
          bytes({
            'schemaVersion': 1,
            'path': 'lib/a.dart',
            'content': 'a\x00b',
            'base': '',
          }),
        ),
        throwsA(isA<ContractException>()),
      );
      expect(
        () => FileWrite.decode(
          bytes({
            'schemaVersion': 1,
            'path': 'pubspec.yaml',
            'content': 'x',
            'base': '',
          }),
        ),
        throwsA(isA<ContractException>()),
      );
      expect(
        () => FileWrite.decode(
          bytes({
            'schemaVersion': 1,
            'path': 'lib/a.dart',
            'content': 'x',
            'base': 'not a digest',
          }),
        ),
        throwsA(isA<ContractException>()),
      );
      expect(
        () => FileWrite.decode(
          bytes({'schemaVersion': 1, 'path': 'lib/a.dart', 'content': 'x'}),
        ),
        throwsA(isA<ContractException>()),
      );
    });
  });

  group('restart and diagnostics', () {
    test('a restart names its mode', () {
      expect(
        RestartRequest.decode(
          bytes(const RestartRequest(RestartMode.full).toJson()),
        ).mode,
        RestartMode.full,
      );
      expect(
        () => RestartRequest.decode(
          bytes({'schemaVersion': 1, 'mode': 'reboot'}),
        ),
        throwsA(isA<ContractException>()),
      );
    });

    test('diagnostics are bounded and lose control characters', () {
      final text = DiagnosticsText('a\x1b[2Jb${'x' * 40000}');
      expect(text.text.length, EditLimits.maxDiagnosticsChars);
      expect(text.text, startsWith('a [2Jb'));
      expect(DiagnosticsText.decode(bytes(text.toJson())).text, text.text);
    });
  });

  group('pairing link', () {
    PairingTicket ticket() => PairingTicket.fromJson({
      'schemaVersion': 1,
      'endpoint': 'https://192.168.0.65:8443',
      'project': 'demoapp',
      'runtime': {'id': bytecodeRuntimeId, 'version': '0.1.0'},
      'secret': 'a' * 43,
      'expiresAt': DateTime.now()
          .toUtc()
          .add(const Duration(minutes: 5))
          .millisecondsSinceEpoch,
      'certificate': base64Encode(List.filled(300, 7)),
    });

    test('a link carries a ticket and back', () {
      final original = ticket();
      final back = PairingLink.decode(PairingLink.encode(original));
      expect(back.project, 'demoapp');
      expect(back.endpoint, original.endpoint);
      expect(back.secret, original.secret);
    });

    test('pasted text with spaces and lines around it is accepted', () {
      final link = PairingLink.encode(ticket());
      expect(PairingLink.decode('  $link\n').project, 'demoapp');
    });

    test('the plain JSON of a QR code is accepted too', () {
      expect(
        PairingLink.decode(jsonEncode(ticket().toJson())).project,
        'demoapp',
      );
    });

    test('anything else is refused', () {
      for (final bad in [
        '',
        'hello',
        'https://example.com',
        '${PairingLink.prefix}!!!',
        '${PairingLink.prefix}${base64Url.encode(utf8.encode('{}'))}',
        'x' * (PairingLink.maxLength + 1),
      ]) {
        expect(
          () => PairingLink.decode(bad),
          throwsA(isA<ContractException>()),
          reason: bad.length > 40 ? bad.substring(0, 40) : bad,
        );
      }
    });
  });
}

void connectTests() {
  group('connect request', () {
    final nonce = base64Url.encode(List.filled(16, 5)).replaceAll('=', '');

    test('survives the wire', () {
      final back = ConnectRequest.decode(
        bytes(ConnectRequest(nonce, 'Zapbird phone').toJson()),
      );
      expect(back.nonce, nonce);
      expect(back.device, 'Zapbird phone');
    });

    test('a number that is too short or not URL-safe is refused', () {
      for (final bad in [
        '',
        'short',
        'a' * 100,
        'has spaces in it here!!!!',
        '!' * 22,
      ]) {
        expect(
          () => ConnectRequest.decode(
            bytes({'schemaVersion': 1, 'nonce': bad, 'device': 'phone'}),
          ),
          throwsA(isA<ContractException>()),
          reason: bad,
        );
      }
    });

    test('a device name with control characters or too long is refused', () {
      for (final bad in ['', 'a' * 41, 'phone\n', 'phone\x1b[2J', '<script>']) {
        expect(
          () => ConnectRequest.decode(
            bytes({'schemaVersion': 1, 'nonce': nonce, 'device': bad}),
          ),
          throwsA(isA<ContractException>()),
          reason: bad,
        );
      }
    });

    test('extra fields, missing fields and big bodies are refused', () {
      expect(
        () => ConnectRequest.decode(
          bytes({'schemaVersion': 1, 'nonce': nonce, 'device': 'p', 'x': 1}),
        ),
        throwsA(isA<ContractException>()),
      );
      expect(
        () =>
            ConnectRequest.decode(bytes({'schemaVersion': 1, 'nonce': nonce})),
        throwsA(isA<ContractException>()),
      );
      expect(
        () => ConnectRequest.decode(utf8.encode('x' * 600)),
        throwsA(isA<ContractException>()),
      );
      expect(
        () => ConnectRequest.decode(utf8.encode('not json')),
        throwsA(isA<ContractException>()),
      );
    });
  });
}
