import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';
import 'package:zapbird_protocol/zapbird_protocol.dart';
import 'package:zapbird_runtime/zapbird_runtime.dart';
import 'package:zapbird_server/zapbird_server.dart';
import 'package:zapbird_transport/zapbird_transport.dart';

void main() {
  group('the pairing store', () {
    var ticks = 0;
    late PairingStore store;
    late String token;
    String header() => 'Bearer $token';

    setUp(() {
      ticks = 0;
      store = PairingStore(
        runtime: kernelProfile,
        ticks: () => ticks,
        sessionLifetime: const Duration(minutes: 15),
      );
      token = store
          .redeem(
            PairRequest.fromJson({
              'schemaVersion': 1,
              'secret': store.secret,
              'runtime': kernelProfile.toJson(),
            }),
          )
          .token;
    });

    ResumeRequest resumeWith(String credential) => ResumeRequest.fromJson({
      'schemaVersion': 1,
      'resume': credential,
      'runtime': kernelProfile.toJson(),
    });

    test('renewing extends the session and keeps its token', () {
      ticks = 10 * 60 * 1000;
      final response = store.renew(header());
      expect(response.token, token);
      ticks = 20 * 60 * 1000;
      store.authorize(header());
      ticks = 25 * 60 * 1000 + 1;
      expect(() => store.authorize(header()), throwsA(isA<ServerException>()));
    });

    test('a session cannot be renewed past twelve hours', () {
      for (var minutes = 10; minutes < 12 * 60; minutes += 10) {
        ticks = minutes * 60 * 1000;
        store.renew(header());
      }
      ticks = 12 * 60 * 60 * 1000 + 1;
      expect(() => store.authorize(header()), throwsA(isA<ServerException>()));
    });

    test('an ended session cannot be renewed', () {
      ticks = 16 * 60 * 1000;
      expect(() => store.renew(header()), throwsA(isA<ServerException>()));
      expect(() => store.renew(null), throwsA(isA<ServerException>()));
    });

    test('a runner resumes with its credential and gets a fresh session', () {
      final grant = store.grantResume(header());
      ticks = 30 * 60 * 1000;
      expect(() => store.authorize(header()), throwsA(isA<ServerException>()));
      final fresh = store.redeemResume(resumeWith(grant.resume));
      expect(fresh.token, isNot(token));
      store.authorize('Bearer ${fresh.token}');
      expect(() => store.authorize(header()), throwsA(isA<ServerException>()));
      // The credential works again for the next loss.
      ticks = 60 * 60 * 1000;
      store.redeemResume(resumeWith(grant.resume));
    });

    test('a wrong or missing credential is refused', () {
      expect(
        () => store.redeemResume(resumeWith('A' * 43)),
        throwsA(isA<ServerException>()),
        reason: 'nothing was granted',
      );
      store.grantResume(header());
      expect(
        () => store.redeemResume(resumeWith('B' * 43)),
        throwsA(isA<ServerException>()),
      );
    });

    test('resuming stops at the session age limit', () {
      final grant = store.grantResume(header());
      ticks = 12 * 60 * 60 * 1000 + 1;
      expect(
        () => store.redeemResume(resumeWith(grant.resume)),
        throwsA(isA<ServerException>()),
      );
    });

    test('revoking, rotating and clearing end resuming', () {
      var grant = store.grantResume(header());
      store.revoke(header());
      expect(
        () => store.redeemResume(resumeWith(grant.resume)),
        throwsA(isA<ServerException>()),
      );
      store.rotate();
      token = store
          .redeem(
            PairRequest.fromJson({
              'schemaVersion': 1,
              'secret': store.secret,
              'runtime': kernelProfile.toJson(),
            }),
          )
          .token;
      grant = store.grantResume(header());
      store.rotate();
      expect(
        () => store.redeemResume(resumeWith(grant.resume)),
        throwsA(isA<ServerException>()),
      );
    });

    test('guessing is limited', () {
      store.grantResume(header());
      var refused = 0;
      for (var i = 0; i < 40; i++) {
        try {
          store.redeemResume(resumeWith('C' * 43));
        } on ServerException catch (error) {
          if (error.status == 429) refused++;
        }
      }
      expect(refused, greaterThan(0));
    });

    test('another runtime cannot resume', () {
      final grant = store.grantResume(header());
      expect(
        () => store.redeemResume(
          ResumeRequest.fromJson({
            'schemaVersion': 1,
            'resume': grant.resume,
            'runtime': widgetProfile.toJson(),
          }),
        ),
        throwsA(isA<ServerException>()),
      );
    });
  });

  group('over the network', () {
    late TlsIdentity identity;
    late SecureDevServer server;
    late PairingStore store;
    late PairingTicket ticket;
    final attached = <KernelAttachRequest>[];
    var ticks = 0;

    setUpAll(() async => identity = await TlsIdentity.generate('127.0.0.1'));
    setUp(() async {
      ticks = 0;
      attached.clear();
      final start = DateTime.now().toUtc();
      store = PairingStore(
        runtime: kernelProfile,
        ticks: () => ticks,
        now: () => start.add(Duration(milliseconds: ticks)),
      );
      server = await SecureDevServer.bind(
        context: identity.context,
        pairing: store,
        kernel: _EmptySource(),
        attach: (request) async => attached.add(request),
      );
      ticket = PairingTicket.fromJson({
        'schemaVersion': 1,
        'endpoint': 'https://127.0.0.1:${server.port}',
        'project': 'demo',
        'runtime': kernelProfile.toJson(),
        'secret': store.secret,
        'expiresAt': store.pairingExpiresAt.millisecondsSinceEpoch,
        'certificate': base64Encode(identity.certificate),
      });
    });
    tearDown(() => server.close());

    test('a runner renews its session', () async {
      final client = RunnerConnection(ticket, kernelProfile);
      await client.pair();
      final before = client.expiresAt!;
      ticks = 5 * 60 * 1000;
      await client.renew();
      expect(client.expiresAt!.isAfter(before), isTrue);
      client.close();
    });

    test('a runner that lost its session rejoins without a new QR', () async {
      final client = RunnerConnection(ticket, kernelProfile);
      await client.pair();
      await client.enableResume();
      expect(client.canResume, isTrue);
      ticks = 20 * 60 * 1000;
      await expectLater(client.updateList(), throwsA(anything));
      expect(client.isClosed, isTrue);
      await client.resume();
      expect(client.isClosed, isFalse);
      // The session works again.
      await client.renew();
      client.close();
    });

    test('a runner that never asked for resuming cannot rejoin', () async {
      final client = RunnerConnection(ticket, kernelProfile);
      await client.pair();
      expect(client.canResume, isFalse);
      await expectLater(client.resume(), throwsA(isA<TransportException>()));
      client.close();
    });

    test('a server that forgot the runner ends resuming for good', () async {
      final client = RunnerConnection(ticket, kernelProfile);
      await client.pair();
      await client.enableResume();
      store.rotate();
      await expectLater(client.resume(), throwsA(isA<TransportException>()));
      expect(client.canResume, isFalse);
      client.close();
    });

    test('disconnecting forgets the credential', () async {
      final client = RunnerConnection(ticket, kernelProfile);
      await client.pair();
      await client.enableResume();
      await client.disconnect();
      expect(client.canResume, isFalse);
      expect(client.isClosed, isTrue);
      await expectLater(
        client.resume(),
        throwsA(
          isA<TransportException>().having(
            (e) => e.code,
            'code',
            'cannot_resume',
          ),
        ),
      );
      await client.disconnect();
    });

    test('the VM service of the phone is reported to the server', () async {
      final client = RunnerConnection(ticket, kernelProfile);
      await client.pair();
      await client.attach(
        KernelAttachRequest.fromJson({
          'schemaVersion': 1,
          'vmService': 'http://127.0.0.1:50730/abc=/',
          'runnerIsolate': 'isolates/1',
        }),
      );
      expect(attached.single.vmService, 'http://127.0.0.1:50730/abc=/');
      client.close();
    });

    test('renewing and resuming need the right credentials', () async {
      Future<int> post(String path, [String? body, String? bearer]) async {
        final client = HttpClient(
          context: trustCertificate(identity.certificate),
        );
        try {
          final request = await client.postUrl(ticket.endpoint.resolve(path));
          if (bearer != null) {
            request.headers.set('Authorization', 'Bearer $bearer');
          }
          request.headers.contentType = ContentType.json;
          final bytes = utf8.encode(body ?? '{}');
          request.contentLength = bytes.length;
          request.add(bytes);
          final response = await request.close();
          await response.drain<void>();
          return response.statusCode;
        } finally {
          client.close(force: true);
        }
      }

      expect(await post('/v1/renew'), 401);
      expect(await post('/v1/resume-grant'), 401);
      expect(await post('/v1/attach'), 401);
      expect(
        await post(
          '/v1/resume',
          jsonEncode({
            'schemaVersion': 1,
            'resume': 'D' * 43,
            'runtime': kernelProfile.toJson(),
          }),
        ),
        401,
      );
      expect(await post('/v1/resume', '{"bad":true}'), 400);
    });
  });
}

final class _EmptySource implements KernelBundleSource {
  @override
  Future<KernelBundleManifest?> currentManifest() async => null;
  @override
  Stream<List<int>> openFile(String digest) => const Stream.empty();
  @override
  Future<KernelUpdateList?> updates() async => null;
  @override
  Future<KernelUpdateList?> waitForUpdates({
    required String base,
    required int after,
    required bool failed,
    required int epoch,
    required Duration timeout,
  }) async => null;
  @override
  Stream<List<int>> openUpdate(String digest) => const Stream.empty();
  @override
  Future<void> rebase() async {}
  @override
  PreviewStatus get status => PreviewStatus.fromJson({
    'schemaVersion': 1,
    'digest': null,
    'error': null,
  });
}
