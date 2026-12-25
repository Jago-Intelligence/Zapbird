import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:test/test.dart';
import 'package:zapbird_protocol/zapbird_protocol.dart';
import 'package:zapbird_runtime/zapbird_runtime.dart';
import 'package:zapbird_server/zapbird_server.dart';
import 'package:zapbird_transport/zapbird_transport.dart';

final class _Source implements PatchSource {
  _Source(this.inner);
  final MemoryArtifactSource inner;
  final asked = <(String, Set<String>)>[];
  PatchVerdict verdict = const PatchUnchanged();
  @override
  Future<ArtifactManifest?> currentManifest() => inner.currentManifest();
  @override
  Stream<List<int>> read(String digest) => inner.read(digest);
  @override
  Future<PatchVerdict> patchVerdict(
    String base,
    String root,
    Set<String> supported,
  ) async {
    asked.add((base, supported));
    roots.add(root);
    return verdict;
  }

  final roots = <String>[];
  final modules = <String, List<int>>{};
  @override
  Stream<List<int>> readPatch(String digest) {
    final bytes = modules[digest];
    if (bytes == null) throw StateError('none');
    return Stream.value(bytes);
  }
}

void main() {
  late TlsIdentity identity;
  late SecureDevServer server;
  late PairingTicket ticket;
  late _Source source;
  setUpAll(() async => identity = await TlsIdentity.generate('127.0.0.1'));
  setUp(() async {
    final store = PairingStore(
      runtime: widgetProfile,
      ticks: () => 0,
      singleUse: true,
    );
    source = _Source(
      MemoryArtifactSource(
        ArtifactManifest.fromJson({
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
        }),
        Uint8List.fromList([97, 98, 99]),
      ),
    );
    server = await SecureDevServer.bind(
      context: identity.context,
      pairing: store,
      source: source,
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

  test('needs a session', () async {
    final client = HttpClient(context: trustCertificate(identity.certificate));
    try {
      final request = await client.postUrl(
        ticket.endpoint.resolve('/v1/patch'),
      );
      request.headers.contentType = ContentType.json;
      final body = utf8.encode('{"base":"${'a' * 64}","features":[]}');
      request.contentLength = body.length;
      request.add(body);
      final response = await request.close();
      await response.drain<void>();
      expect(response.statusCode, 401);
    } finally {
      client.close(force: true);
    }
    expect(source.asked, isEmpty);
  });

  test(
    'the phone gets the verdict, asked with only the features it knows',
    () async {
      final client = RunnerConnection(ticket, widgetProfile);
      try {
        await client.pair();
        source.verdict = RestartRequired([
          const RestartCause(RestartReason.members, 'Home'),
        ]);
        final verdict = await client.patchVerdict('a' * 64, 'c' * 64, {
          PatchFeature.generalBody,
        });
        expect(verdict, isA<RestartRequired>());
        expect((verdict as RestartRequired).causes.single.where, 'Home');
        expect(source.asked.single.$1, 'a' * 64);
        expect(source.roots.single, 'c' * 64);
        expect(source.asked.single.$2, {PatchFeature.generalBody});
        source.verdict = const PatchUnchanged();
        expect(
          await client.patchVerdict('b' * 64, 'c' * 64, {}),
          isA<PatchUnchanged>(),
        );
      } finally {
        client.close();
      }
    },
  );

  test('a base that is not a digest is refused', () async {
    final client = RunnerConnection(ticket, widgetProfile);
    try {
      await client.pair();
      await expectLater(
        client.patchVerdict('nope', 'c' * 64, {}),
        throwsA(isA<TransportException>()),
      );
    } finally {
      client.close();
    }
  });

  test('a patch module is served by digest, and only a real one', () async {
    final client = RunnerConnection(ticket, widgetProfile);
    try {
      await client.pair();
      final digest = 'd' * 64;
      source.modules[digest] = [1, 2, 3, 4];
      expect(await client.fetchPatchModule(digest, 16), [1, 2, 3, 4]);
      await expectLater(
        client.fetchPatchModule('e' * 64, 16),
        throwsA(isA<TransportException>()),
      );
      await expectLater(
        client.fetchPatchModule('nothex', 16),
        throwsA(isA<TransportException>()),
      );
    } finally {
      client.close();
    }
  });
}
