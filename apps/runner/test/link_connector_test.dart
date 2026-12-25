import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:zapbird_protocol/zapbird_protocol.dart';
import 'package:zapbird_runner/connection/link_connector.dart';
import 'package:zapbird_runtime/zapbird_runtime.dart';

/// A development server in miniature: HTTPS with a certificate of its own, and a
/// connect route that answers however the test says.
class _Server {
  _Server(this.server, this.der);

  final HttpServer server;
  final List<int> der;
  String? nonce;
  int status = 200;
  List<int>? ticketCertificate;
  String ticketHost = '127.0.0.1';
  Completer<void>? hold;

  Uri get endpoint => Uri.parse('https://127.0.0.1:${server.port}');

  static Future<_Server?> start() async {
    final directory = await Directory.systemTemp.createTemp('zapbird_tls_');
    try {
      final key = '${directory.path}/key.pem';
      final cert = '${directory.path}/cert.pem';
      final made = await Process.run('openssl', [
        'req',
        '-x509',
        '-newkey',
        'ec',
        '-pkeyopt',
        'ec_paramgen_curve:prime256v1',
        '-nodes',
        '-keyout',
        key,
        '-out',
        cert,
        '-days',
        '1',
        '-subj',
        '/CN=127.0.0.1',
      ]);
      if (made.exitCode != 0) return null;
      final context = SecurityContext()
        ..useCertificateChain(cert)
        ..usePrivateKey(key);
      final pem = await File(cert).readAsString();
      final body = pem
          .split('\n')
          .where((line) => !line.startsWith('-----') && line.trim().isNotEmpty)
          .join();
      final der = base64Decode(body);
      final server = await HttpServer.bindSecure(
        InternetAddress.loopbackIPv4,
        0,
        context,
      );
      final mini = _Server(server, der);
      server.listen(mini._handle);
      return mini;
    } on Object {
      return null;
    } finally {
      await directory.delete(recursive: true);
    }
  }

  Future<void> _handle(HttpRequest request) async {
    if (request.uri.path != '/v1/connect') {
      request.response.statusCode = 404;
      await request.response.close();
      return;
    }
    final bytes = await request.fold<List<int>>(
      [],
      (all, chunk) => all..addAll(chunk),
    );
    nonce = ConnectRequest.decode(bytes).nonce;
    await hold?.future;
    request.response.statusCode = status;
    if (status == 200) {
      final ticket = PairingTicket.fromJson({
        'schemaVersion': 1,
        'endpoint': 'https://$ticketHost:${server.port}',
        'project': 'demoapp',
        'runtime': {'id': bytecodeRuntimeId, 'version': '0.1.0'},
        'secret': 'a' * 43,
        'expiresAt': DateTime.now()
            .toUtc()
            .add(const Duration(minutes: 5))
            .millisecondsSinceEpoch,
        'certificate': base64Encode(ticketCertificate ?? der),
      });
      request.response.write(jsonEncode(ticket.toJson()));
    }
    await request.response.close();
  }

  Future<void> close() => server.close(force: true);
}

void main() {
  _Server? server;

  setUp(() async => server = await _Server.start());
  tearDown(() async => server?.close());

  Future<void> withServer(Future<void> Function(_Server server) body) async {
    final running = server;
    if (running == null) {
      markTestSkipped('openssl is not available');
      return;
    }
    await body(running);
  }

  test(
    'an allowed phone gets the ticket, and saw the code the computer shows',
    () async {
      await withServer((server) async {
        final codes = <String>[];
        final ticket = await LinkConnector().connect(
          server.endpoint,
          onCode: codes.add,
        );
        expect(ticket.project, 'demoapp');
        expect(ticket.certificate, server.der);
        expect(
          codes.single,
          showPairingCode(pairingCode(server.der, server.nonce!)),
        );
      });
    },
  );

  test('the code is shown before the answer comes', () async {
    await withServer((server) async {
      server.hold = Completer<void>();
      final codes = <String>[];
      final pending = LinkConnector().connect(
        server.endpoint,
        onCode: codes.add,
      );
      await Future<void>.delayed(const Duration(milliseconds: 500));
      expect(codes, hasLength(1));
      server.hold!.complete();
      expect((await pending).project, 'demoapp');
    });
  });

  test('each request uses a number of its own', () async {
    await withServer((server) async {
      await LinkConnector().connect(server.endpoint, onCode: (_) {});
      final first = server.nonce;
      await LinkConnector().connect(server.endpoint, onCode: (_) {});
      expect(server.nonce, isNot(first));
      expect(server.nonce, matches(RegExp(r'^[A-Za-z0-9_-]{22}$')));
    });
  });

  test('what the computer answers is put in words', () async {
    await withServer((server) async {
      for (final entry in {
        403: 'refused',
        408: 'expired',
        429: 'busy',
        404: 'unsupported',
        500: 'http_500',
      }.entries) {
        server.status = entry.key;
        await expectLater(
          LinkConnector().connect(server.endpoint, onCode: (_) {}),
          throwsA(
            isA<LinkException>().having((e) => e.code, 'code', entry.value),
          ),
        );
      }
    });
  });

  test('a ticket that names another certificate is not accepted', () async {
    await withServer((server) async {
      server.ticketCertificate = List.filled(server.der.length, 1);
      await expectLater(
        LinkConnector().connect(server.endpoint, onCode: (_) {}),
        throwsA(
          isA<LinkException>().having(
            (e) => e.code,
            'code',
            'certificate_changed',
          ),
        ),
      );
    });
  });

  test('a ticket for another address is not accepted', () async {
    await withServer((server) async {
      server.ticketHost = '10.1.2.3';
      await expectLater(
        LinkConnector().connect(server.endpoint, onCode: (_) {}),
        throwsA(
          isA<LinkException>().having((e) => e.code, 'code', 'wrong_server'),
        ),
      );
    });
  });

  test('a computer that is not there is reported as unreachable', () async {
    final closed = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final port = closed.port;
    await closed.close();
    await expectLater(
      LinkConnector().connect(
        Uri.parse('https://127.0.0.1:$port'),
        onCode: (_) {},
      ),
      throwsA(
        isA<LinkException>().having((e) => e.code, 'code', 'unreachable'),
      ),
    );
  });

  test('cancelling stops the wait', () async {
    await withServer((server) async {
      server.hold = Completer<void>();
      final connector = LinkConnector();
      final pending = connector.connect(server.endpoint, onCode: (_) {});
      final result = expectLater(
        pending,
        throwsA(
          isA<LinkException>().having((e) => e.code, 'code', 'cancelled'),
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 400));
      connector.cancel();
      await result;
      server.hold!.complete();
    });
  });

  test('verified checks the address and the certificate on their own', () {
    final ticket = PairingTicket.fromJson({
      'schemaVersion': 1,
      'endpoint': 'https://192.168.0.65:8443',
      'project': 'demoapp',
      'runtime': {'id': bytecodeRuntimeId, 'version': '0.1.0'},
      'secret': 'a' * 43,
      'expiresAt': DateTime.now()
          .toUtc()
          .add(const Duration(minutes: 5))
          .millisecondsSinceEpoch,
      'certificate': base64Encode([1, 2, 3, 4]),
    });
    final endpoint = Uri.parse('https://192.168.0.65:8443');
    expect(LinkConnector.verified(ticket, endpoint, [1, 2, 3, 4]), ticket);
    expect(
      () => LinkConnector.verified(ticket, endpoint, [1, 2, 3, 5]),
      throwsA(isA<LinkException>()),
    );
    expect(
      () => LinkConnector.verified(ticket, endpoint, []),
      throwsA(isA<LinkException>()),
    );
    expect(
      () => LinkConnector.verified(
        ticket,
        Uri.parse('https://192.168.0.65:9000'),
        [1, 2, 3, 4],
      ),
      throwsA(isA<LinkException>()),
    );
  });
}
