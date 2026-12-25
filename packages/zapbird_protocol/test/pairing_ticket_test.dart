import 'dart:convert';

import 'package:test/test.dart';
import 'package:zapbird_protocol/zapbird_protocol.dart';

void main() {
  Map<String, Object?> ticket(String endpoint) => {
    'schemaVersion': 1,
    'endpoint': endpoint,
    'project': 'demo',
    'runtime': {'id': 'zapbird_widgets', 'version': '0.1.0'},
    'secret': 'a' * 43,
    'expiresAt': 1900000000000,
    'certificate': base64Encode([1, 2, 3]),
  };
  test(
    'bounded pairing JSON round-trips without exposing credentials in toString',
    () {
      final value = ticket('https://192.168.1.10:8443');
      final parsed = PairingTicket.decode(utf8.encode(jsonEncode(value)));
      expect(parsed.toJson(), value);
      expect(parsed.toString(), isNot(contains('a' * 43)));
      expect(() => parsed.certificate[0] = 0, throwsUnsupportedError);
    },
  );
  for (final endpoint in [
    'http://192.168.1.10:8443',
    'https://example.com:8443',
    'https://8.8.8.8:8443',
    'https://0.0.0.0:8443',
    'https://192.168.1.10:8443/path',
    'https://192.168.1.10:8443?query=1',
    'https://user@192.168.1.10:8443',
  ]) {
    test('QR rejects endpoint $endpoint', () {
      expect(
        () => PairingTicket.fromJson(ticket(endpoint)),
        throwsA(isA<ContractException>()),
      );
    });
  }
  test(
    'QR size, unsupported version and malformed credentials are rejected',
    () {
      expect(
        () => PairingTicket.decode(List.filled(4097, 32)),
        throwsA(isA<ContractException>()),
      );
      expect(
        () => PairingTicket.fromJson({
          ...ticket('https://127.0.0.1:8443'),
          'schemaVersion': 2,
        }),
        throwsA(isA<ContractException>()),
      );
      expect(
        () => PairingTicket.fromJson({
          ...ticket('https://127.0.0.1:8443'),
          'secret': 'short',
        }),
        throwsA(isA<ContractException>()),
      );
    },
  );

  group('Tailscale', () {
    test('its addresses are local, the rest of 100.x is not', () {
      expect(isTailscaleAddress('100.101.102.103'), isTrue);
      expect(isTailscaleAddress('100.64.0.1'), isTrue);
      expect(isTailscaleAddress('100.127.255.254'), isTrue);
      expect(isTailscaleAddress('100.63.0.1'), isFalse);
      expect(isTailscaleAddress('100.128.0.1'), isFalse);
      expect(
        isLocalEndpoint(Uri.parse('https://100.101.102.103:8443')),
        isTrue,
      );
      expect(isLocalEndpoint(Uri.parse('https://100.200.0.1:8443')), isFalse);
    });

    test('a ticket can name other addresses of the same computer', () {
      final value = {
        ...ticket('https://192.168.1.10:8443'),
        'alternates': ['https://100.101.102.103:8443'],
      };
      final parsed = PairingTicket.fromJson(value);
      expect(parsed.endpoints.map((u) => u.host), [
        '192.168.1.10',
        '100.101.102.103',
      ]);
      expect(parsed.toJson(), value);
    });

    test('a ticket without other addresses is written as before', () {
      final parsed = PairingTicket.fromJson(
        ticket('https://192.168.1.10:8443'),
      );
      expect(parsed.alternates, isEmpty);
      expect(parsed.toJson().containsKey('alternates'), isFalse);
    });

    for (final alternates in [
      ['https://8.8.8.8:8443'],
      ['https://192.168.1.10:8443'],
      ['http://100.101.102.103:8443'],
      List.filled(4, 'https://10.0.0.1:8443'),
      'https://100.101.102.103:8443',
    ]) {
      test('other addresses are refused: $alternates', () {
        expect(
          () => PairingTicket.fromJson({
            ...ticket('https://192.168.1.10:8443'),
            'alternates': alternates,
          }),
          throwsA(isA<ContractException>()),
        );
      });
    }
  });
}
