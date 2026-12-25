import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';
import 'package:zapbird_protocol/zapbird_protocol.dart';
import 'package:zapbird_runtime/zapbird_runtime.dart';
import 'package:zapbird_server/zapbird_server.dart';
import 'package:zapbird_transport/zapbird_transport.dart';

final nonceA = base64Url.encode(List.filled(16, 1)).replaceAll('=', '');
final nonceB = base64Url.encode(List.filled(16, 2)).replaceAll('=', '');

void main() {
  group('the code', () {
    test('is six digits, whatever the certificate and number', () {
      for (var i = 0; i < 50; i++) {
        final code = pairingCode(List.filled(40, i), '$nonceA$i');
        expect(code, matches(RegExp(r'^\d{6}$')));
      }
    });

    test('is the same for the same certificate and number', () {
      expect(pairingCode([1, 2, 3], nonceA), pairingCode([1, 2, 3], nonceA));
    });

    test(
      'changes with the certificate: this is what exposes a man in the middle',
      () {
        expect(
          pairingCode([1, 2, 3], nonceA),
          isNot(pairingCode([1, 2, 4], nonceA)),
        );
      },
    );

    test('changes with the number', () {
      expect(
        pairingCode([1, 2, 3], nonceA),
        isNot(pairingCode([1, 2, 3], nonceB)),
      );
    });

    test('is shown in two groups', () {
      expect(showPairingCode('482913'), '482 913');
    });
  });

  group('waiting for the person', () {
    late ConnectRequests requests;
    final announced = <PendingConnect>[];

    setUp(() {
      announced.clear();
      requests = ConnectRequests(
        certificate: [9, 9, 9],
        timeout: const Duration(milliseconds: 300),
        onRequest: announced.add,
      );
    });

    Future<ConnectOutcome> ask(String address, {String nonce = ''}) {
      return requests.submit(
        nonce: nonce.isEmpty ? nonceA : nonce,
        device: 'iPhone',
        address: address,
      );
    }

    test('the person is told the code the phone will show', () async {
      final answer = ask('10.0.0.2');
      expect(announced.single.code, pairingCode([9, 9, 9], nonceA));
      expect(announced.single.address, '10.0.0.2');
      requests.approve();
      expect(await answer, ConnectOutcome.approved);
    });

    test('allowing and refusing answer the phone', () async {
      final first = ask('10.0.0.2');
      expect(requests.refuse(), isTrue);
      expect(await first, ConnectOutcome.refused);
      final second = ask('10.0.0.3');
      expect(requests.approve(), isTrue);
      expect(await second, ConnectOutcome.approved);
      expect(requests.pending, isEmpty);
    });

    test('only the code that the phone shows allows it', () async {
      final answer = ask('10.0.0.2');
      final code = announced.single.code;
      final wrong = code == '000000' ? '111111' : '000000';
      expect(requests.approveCode(wrong), isFalse);
      expect(requests.approveCode('y'), isFalse);
      expect(requests.approveCode(code.substring(0, 5)), isFalse);
      expect(requests.pending, hasLength(1));
      expect(
        requests.approveCode('${code.substring(0, 3)} ${code.substring(3)}'),
        isTrue,
      );
      expect(await answer, ConnectOutcome.approved);
    });

    test('with two waiting, the code picks which one is allowed', () async {
      final first = ask('10.0.0.2');
      final second = ask('10.0.0.3', nonce: nonceB);
      expect(requests.approveCode(announced.last.code), isTrue);
      expect(await second, ConnectOutcome.approved);
      requests.refuse();
      expect(await first, ConnectOutcome.refused);
    });

    test('deciding with nothing waiting does nothing', () {
      expect(requests.approve(), isFalse);
      expect(requests.refuse(), isFalse);
    });

    test('a request nobody answers expires', () async {
      expect(await ask('10.0.0.2'), ConnectOutcome.expired);
      expect(requests.pending, isEmpty);
    });

    test('the oldest is answered first, or the one named', () async {
      final first = ask('10.0.0.2');
      final second = ask('10.0.0.3', nonce: nonceB);
      requests.approve(announced.last.id);
      expect(await second, ConnectOutcome.approved);
      requests.refuse();
      expect(await first, ConnectOutcome.refused);
    });

    test('a second request from the same address replaces the first', () async {
      final first = ask('10.0.0.2');
      final second = ask('10.0.0.2', nonce: nonceB);
      expect(await first, ConnectOutcome.refused);
      expect(requests.pending, hasLength(1));
      requests.approve();
      expect(await second, ConnectOutcome.approved);
    });

    test('only a few can wait at once', () async {
      final waiting = [ask('10.0.0.2'), ask('10.0.0.3'), ask('10.0.0.4')];
      expect(requests.hasRoom, isFalse);
      requests.refuse();
      expect(requests.hasRoom, isTrue);
      await Future.wait(
        waiting.map((w) => w.catchError((_) => ConnectOutcome.expired)),
      );
    });
  });

  group('over the connection', () {
    late TlsIdentity identity;
    late SecureDevServer server;
    late ConnectRequests requests;
    late PairingStore store;
    var normal = 0;

    setUpAll(() async {
      identity = await TlsIdentity.generate('127.0.0.1');
    });

    setUp(() async {
      normal = 0;
      store = PairingStore(runtime: bytecodeProfile);
      requests = ConnectRequests(
        certificate: identity.certificate,
        timeout: const Duration(seconds: 2),
      );
      server = await SecureDevServer.bind(
        context: identity.context,
        pairing: store,
        previewStatus: () {
          normal++;
          return PreviewStatus.fromJson({
            'schemaVersion': 1,
            'digest': null,
            'error': null,
          });
        },
        connect: ({required nonce, required device, required address}) async {
          if (!requests.hasRoom) throw const ServerException(429);
          final outcome = await requests.submit(
            nonce: nonce,
            device: device,
            address: address,
          );
          switch (outcome) {
            case ConnectOutcome.approved:
              store.rotate();
              return PairingTicket.fromJson({
                'schemaVersion': 1,
                'endpoint': 'https://127.0.0.1:${server.port}',
                'project': 'demo',
                'runtime': bytecodeProfile.toJson(),
                'secret': store.secret,
                'expiresAt': store.pairingExpiresAt.millisecondsSinceEpoch,
                'certificate': base64Encode(identity.certificate),
              });
            case ConnectOutcome.refused:
              throw const ServerException(403);
            case ConnectOutcome.expired:
              throw const ServerException(408);
          }
        },
      );
    });

    tearDown(() => server.close());

    /// What a phone does: it accepts any certificate and keeps what it saw.
    Future<({int status, String body, List<int> seen})> post(
      Object body, {
      String path = '/v1/connect',
      void Function()? whileWaiting,
    }) async {
      List<int> seen = [];
      final client = HttpClient()
        ..badCertificateCallback = (certificate, host, port) {
          seen = certificate.der;
          return true;
        };
      try {
        final request = await client.postUrl(
          Uri.parse('https://127.0.0.1:${server.port}$path'),
        );
        final bytes = utf8.encode(body is String ? body : jsonEncode(body));
        request.headers.contentType = ContentType.json;
        request.contentLength = bytes.length;
        request.add(bytes);
        final pending = request.close();
        whileWaiting?.call();
        final response = await pending;
        return (
          status: response.statusCode,
          body: await utf8.decodeStream(response),
          seen: seen,
        );
      } finally {
        client.close(force: true);
      }
    }

    Map<String, Object?> ask([String nonce = '']) =>
        ConnectRequest(nonce.isEmpty ? nonceA : nonce, 'iPhone').toJson();

    test('an allowed phone gets a ticket for the certificate it saw', () async {
      final result = await post(
        ask(),
        whileWaiting: () =>
            Timer(const Duration(milliseconds: 150), requests.approve),
      );
      expect(result.status, 200);
      final ticket = PairingTicket.decode(utf8.encode(result.body));
      expect(ticket.project, 'demo');
      expect(ticket.certificate, result.seen);
    });

    test('the phone can work out the code the person is shown', () async {
      String? shown;
      final result = await post(
        ask(),
        whileWaiting: () => Timer(const Duration(milliseconds: 150), () {
          shown = requests.pending.single.code;
          requests.approve();
        }),
      );
      expect(shown, pairingCode(result.seen, nonceA));
    });

    test('a refused phone gets nothing', () async {
      final result = await post(
        ask(),
        whileWaiting: () =>
            Timer(const Duration(milliseconds: 100), requests.refuse),
      );
      expect(result.status, 403);
      expect(result.body, isNot(contains('secret')));
    });

    test('a phone nobody answers is told so', () async {
      requests = ConnectRequests(
        certificate: identity.certificate,
        timeout: const Duration(milliseconds: 200),
      );
      final result = await post(ask());
      expect(result.status, 408);
    });

    test('nonsense and big bodies are refused without waiting', () async {
      expect((await post('not json')).status, 400);
      expect((await post({'schemaVersion': 1})).status, 400);
      expect(
        (await post({
          'schemaVersion': 1,
          'nonce': 'short',
          'device': 'iPhone',
        })).status,
        400,
      );
      expect((await post('{"x":"${'a' * 600}"}')).status, 413);
      expect(requests.pending, isEmpty);
    });

    test('too many waiting is turned away', () async {
      final waiting = <Future<Object?>>[];
      for (var i = 0; i < 3; i++) {
        final nonce = base64Url
            .encode(List.filled(16, 10 + i))
            .replaceAll('=', '');
        final other = ConnectRequests(certificate: const [1]);
        expect(other, isNotNull);
        waiting.add(
          requests
              .submit(nonce: nonce, device: 'x', address: '10.0.0.$i')
              .catchError((_) => ConnectOutcome.expired),
        );
      }
      expect((await post(ask())).status, 429);
      while (requests.pending.isNotEmpty) {
        requests.refuse();
      }
      await Future.wait(waiting);
    });

    test('phones waiting do not stop ordinary requests', () async {
      for (var i = 0; i < 3; i++) {
        final nonce = base64Url
            .encode(List.filled(16, 20 + i))
            .replaceAll('=', '');
        unawaited(
          requests
              .submit(nonce: nonce, device: 'x', address: '10.0.0.$i')
              .catchError((_) => ConnectOutcome.expired),
        );
      }
      final client = RunnerConnection(
        PairingTicket.fromJson({
          'schemaVersion': 1,
          'endpoint': 'https://127.0.0.1:${server.port}',
          'project': 'demo',
          'runtime': bytecodeProfile.toJson(),
          'secret': store.secret,
          'expiresAt': store.pairingExpiresAt.millisecondsSinceEpoch,
          'certificate': base64Encode(identity.certificate),
        }),
        bytecodeProfile,
      );
      try {
        await client.pair();
        expect((await client.previewStatus()).digest, isNull);
      } finally {
        client.close();
        while (requests.pending.isNotEmpty) {
          requests.refuse();
        }
      }
    });

    test('a server that does not offer it answers not found', () async {
      await server.close();
      server = await SecureDevServer.bind(
        context: identity.context,
        pairing: store,
      );
      expect((await post(ask())).status, 404);
    });

    test('a request needs the right method', () async {
      final client = HttpClient()..badCertificateCallback = (_, _, _) => true;
      try {
        final request = await client.getUrl(
          Uri.parse('https://127.0.0.1:${server.port}/v1/connect'),
        );
        final response = await request.close();
        expect(response.statusCode, isNot(200));
        await response.drain<void>();
      } finally {
        client.close(force: true);
      }
      expect(normal, 0);
    });
  });
}
