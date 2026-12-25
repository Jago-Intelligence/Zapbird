import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:test/test.dart';
import 'package:zapbird_protocol/zapbird_protocol.dart';
import 'package:zapbird_runtime/zapbird_runtime.dart';
import 'package:zapbird_server/zapbird_server.dart';
import 'package:zapbird_transport/zapbird_transport.dart';

void main() {
  late TlsIdentity identity;
  late SecureDevServer server;
  late PairingStore store;
  late PairingTicket ticket;
  var ticks = 0;
  setUpAll(() async {
    identity = await TlsIdentity.generate('127.0.0.1');
  });
  setUp(() async {
    ticks = 0;
    store = PairingStore(
      runtime: widgetProfile,
      ticks: () => ticks,
      singleUse: true,
    );
    final manifest = ArtifactManifest.fromJson({
      'schemaVersion': 1,
      'digest':
          'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad',
      'size': 3,
      'runtime': widgetProfile.toJson(),
      'capabilities': <String>[],
      'entrypoint': {
        'library': 'package:demo/main.dart',
        'function': 'createPreview',
      },
    });
    server = await SecureDevServer.bind(
      context: identity.context,
      pairing: store,
      source: MemoryArtifactSource(manifest, Uint8List.fromList([97, 98, 99])),
    );
    ticket = PairingTicket.fromJson({
      'schemaVersion': 1,
      'endpoint': 'https://127.0.0.1:${server.port}',
      'project': 'demo',
      'runtime': widgetProfile.toJson(),
      'secret': store.secret,
      'expiresAt': store.pairingExpiresAt.millisecondsSinceEpoch,
      'certificate': base64Encode(identity.certificate),
    });
  });
  tearDown(() => server.close());

  Future<int> raw(String method, String path, [String? body]) async {
    final client = HttpClient(context: trustCertificate(identity.certificate));
    try {
      final request = await client.openUrl(
        method,
        ticket.endpoint.resolve(path),
      );
      if (body != null) {
        final bytes = utf8.encode(body);
        request.headers.contentType = ContentType.json;
        request.contentLength = bytes.length;
        request.add(bytes);
      }
      final response = await request.close();
      final status = response.statusCode;
      await response.drain<void>();
      return status;
    } finally {
      client.close(force: true);
    }
  }

  test('real pinned TLS client pairs and downloads verified bytes', () async {
    final client = RunnerConnection(ticket, widgetProfile);
    try {
      await client.pair();
      final download = await client.fetch();
      expect(
        ArtifactVerifier(
          runtime: widgetProfile,
        ).verify(download.manifest, download.bytes).bytes,
        [97, 98, 99],
      );
      await client.disconnect();
    } finally {
      client.close();
    }
  });
  test('manifest and artifact are unavailable without authorization', () async {
    expect(await raw('GET', '/v1/manifest'), 401);
    expect(await raw('GET', '/v1/preview'), 401);
    expect(await raw('GET', '/v1/artifacts/${'a' * 64}'), 401);
  });
  test('a single use QR cannot establish another session', () async {
    final first = RunnerConnection(ticket, widgetProfile);
    final replay = RunnerConnection(ticket, widgetProfile);
    try {
      await first.pair();
      await expectLater(
        replay.pair(),
        throwsA(
          isA<TransportException>().having((e) => e.code, 'code', 'http_401'),
        ),
      );
      expect((await first.fetch()).bytes, [97, 98, 99]);
    } finally {
      first.close();
      replay.close();
    }
  });
  test('wrong certificate fails before pairing', () async {
    final other = await TlsIdentity.generate('127.0.0.1');
    final bad = PairingTicket.fromJson({
      ...ticket.toJson(),
      'certificate': base64Encode(other.certificate),
    });
    final client = RunnerConnection(bad, widgetProfile);
    try {
      await expectLater(client.pair(), throwsA(isA<HandshakeException>()));
    } finally {
      client.close();
    }
    expect(store.secret, isNotEmpty);
  });
  test('server expiry uses its own monotonic clock', () async {
    ticks = 24 * 60 * 60 * 1000;
    final client = RunnerConnection(ticket, widgetProfile);
    try {
      await expectLater(client.pair(), throwsA(isA<TransportException>()));
    } finally {
      client.close();
    }
  });
  test('session expiry prevents later downloads', () async {
    final client = RunnerConnection(ticket, widgetProfile);
    try {
      await client.pair();
      ticks = 900000;
      await expectLater(client.fetch(), throwsA(isA<TransportException>()));
    } finally {
      client.close();
    }
  });
  test('client expiry closes the connection before another download', () async {
    var now = DateTime.now().toUtc();
    final client = RunnerConnection(ticket, widgetProfile, now: () => now);
    try {
      await client.pair();
      now = now.add(const Duration(minutes: 16));
      await expectLater(
        client.fetch(),
        throwsA(
          isA<TransportException>().having(
            (error) => error.code,
            'code',
            'session_expired',
          ),
        ),
      );
      expect(client.isClosed, isTrue);
    } finally {
      client.close();
    }
  });
  test('rotation rejects the old session and permits fresh pairing', () async {
    final old = RunnerConnection(ticket, widgetProfile);
    RunnerConnection? fresh;
    try {
      await old.pair();
      store.rotate();
      await expectLater(
        old.fetch(),
        throwsA(
          isA<TransportException>().having(
            (error) => error.code,
            'code',
            'http_401',
          ),
        ),
      );
      expect(old.isClosed, isTrue);
      fresh = RunnerConnection(
        PairingTicket.fromJson({
          ...ticket.toJson(),
          'secret': store.secret,
          'expiresAt': store.pairingExpiresAt.millisecondsSinceEpoch,
        }),
        widgetProfile,
      );
      await fresh.pair();
      expect((await fresh.fetch()).bytes, [97, 98, 99]);
    } finally {
      old.close();
      fresh?.close();
    }
  });
  test('a server that goes away leaves the session to retry', () async {
    final old = RunnerConnection(ticket, widgetProfile);
    try {
      await old.pair();
      await server.close();
      await expectLater(old.fetch(), throwsA(anything));
      // An unreachable computer is not a refusal; the runner tries again.
      expect(old.isClosed, isFalse);
    } finally {
      old.close();
    }
  });
  test('a revoked session closes the client', () async {
    final old = RunnerConnection(ticket, widgetProfile);
    try {
      await old.pair();
      store.clear();
      await expectLater(old.previewStatus(), throwsA(anything));
      expect(old.isClosed, isTrue);
    } finally {
      old.close();
    }
  });
  test('revocation invalidates the bearer token', () async {
    final response = store.redeem(
      PairRequest.fromJson({
        'schemaVersion': 1,
        'secret': ticket.secret,
        'runtime': widgetProfile.toJson(),
      }),
    );
    final header = 'Bearer ${response.token}';
    store.authorize(header);
    store.revoke(header);
    expect(() => store.authorize(header), throwsA(isA<ServerException>()));
  });
  test('pairing attempt budget rejects brute force', () async {
    final wrong = jsonEncode({
      'schemaVersion': 1,
      'secret': 'a' * 43,
      'runtime': widgetProfile.toJson(),
    });
    for (var i = 0; i < 5; i++) {
      expect(await raw('POST', '/v1/pair', wrong), 401);
    }
    expect(await raw('POST', '/v1/pair', wrong), 429);
  });
  test('unknown schemas and oversized pairing bodies are rejected', () async {
    expect(await raw('POST', '/v1/pair', '{}'), 400);
    expect(await raw('POST', '/v1/pair', 'x' * 1025), 413);
  });
  test('profile mismatch is rejected before authority is issued', () async {
    final wrong = RuntimeDescriptor.fromJson({
      'id': 'other',
      'version': '0.1.0',
    });
    expect(
      () => RunnerConnection(ticket, wrong),
      throwsA(isA<TransportException>()),
    );
    expect(store.secret, isNotEmpty);
  });

  test(
    'slow pairing requests cannot fill the places of a paired phone',
    () async {
      // Three requests that never finish their body take all that one address gets.
      final sockets = <SecureSocket>[];
      for (var i = 0; i < 3; i++) {
        final socket = await SecureSocket.connect(
          '127.0.0.1',
          server.port,
          context: trustCertificate(identity.certificate),
        );
        socket.write(
          'POST /v1/pair HTTP/1.1\r\nHost: x\r\n'
          'Content-Type: application/json\r\nContent-Length: 200\r\n\r\n{',
        );
        await socket.flush();
        sockets.add(socket);
      }
      await Future<void>.delayed(const Duration(milliseconds: 200));
      // A fourth from the same address is turned away at once ...
      expect(await raw('POST', '/v1/pair', '{"schemaVersion":1}'), 503);
      // ... and requests that need a token still get their own places.
      expect(await raw('GET', '/v1/preview'), 401);
      for (final socket in sockets) {
        socket.destroy();
      }
    },
  );

  test(
    'a phone moves to another address of the computer when one stops answering',
    () async {
      // A free port that nobody listens on stands for the Wi-Fi address after
      // the phone left; the server's real address stands for Tailscale.
      final spare = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      final dead = spare.port;
      await spare.close();
      final json = ticket.toJson()
        ..['endpoint'] = 'https://127.0.0.1:$dead'
        ..['alternates'] = ['https://127.0.0.1:${server.port}'];
      final phone = RunnerConnection(
        PairingTicket.fromJson(json),
        widgetProfile,
      );
      try {
        await expectLater(phone.pair(), throwsA(anything));
        expect(phone.isClosed, isFalse);
        expect(phone.endpoint.port, server.port);
        await phone.pair();
        expect((await phone.fetch()).bytes, [97, 98, 99]);
      } finally {
        phone.close();
      }
    },
  );

  test('a certificate is good for each address it is made for', () async {
    // Made for another address first; 127.0.0.1 is only its second name.
    final both = await TlsIdentity.generate('10.9.8.7', also: ['127.0.0.1']);
    final store = PairingStore(runtime: widgetProfile);
    final other = await SecureDevServer.bind(
      context: both.context,
      pairing: store,
    );
    addTearDown(other.close);
    final phone = RunnerConnection(
      PairingTicket.fromJson({
        'schemaVersion': 1,
        'endpoint': 'https://127.0.0.1:${other.port}',
        'project': 'demo',
        'runtime': widgetProfile.toJson(),
        'secret': store.secret,
        'expiresAt': store.pairingExpiresAt.millisecondsSinceEpoch,
        'certificate': base64Encode(both.certificate),
      }),
      widgetProfile,
    );
    try {
      await phone.pair();
    } finally {
      phone.close();
    }
  });
}
