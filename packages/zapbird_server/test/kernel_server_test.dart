import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:test/test.dart';
import 'package:zapbird_protocol/zapbird_protocol.dart';
import 'package:zapbird_runtime/zapbird_runtime.dart';
import 'package:zapbird_server/zapbird_server.dart';
import 'package:zapbird_transport/zapbird_transport.dart';

import 'support/fake_vm_service.dart';

final class _Source implements KernelBundleSource {
  _Source(Map<String, List<int>> files)
    : _bytes = {
        for (final e in files.entries) e.key: Uint8List.fromList(e.value),
      } {
    final entries = [
      for (final e in _bytes.entries)
        {
          'path': e.key,
          'digest': sha256.convert(e.value).toString(),
          'size': e.value.length,
        },
    ];
    manifest = KernelBundleManifest.fromJson({
      'schemaVersion': 1,
      'digest': kernelBundleDigest([
        for (final e in entries) BundleFile.fromJson(e),
      ]),
      'runtime': kernelProfile.toJson(),
      'flutter': {'version': '3.41.7', 'engine': 'd' * 40, 'dart': '3.11.5'},
      'files': entries,
    });
  }
  final Map<String, Uint8List> _bytes;
  late KernelBundleManifest manifest;
  bool truncate = false;
  int rebased = 0;
  final updateBytes = <String, Uint8List>{};
  final updateList = <KernelUpdate>[];

  void addUpdate(List<int> bytes) {
    final data = Uint8List.fromList(bytes);
    final digest = sha256.convert(data).toString();
    updateBytes[digest] = data;
    updateList.add(
      KernelUpdate.fromJson({
        'sequence': updateList.length + 1,
        'digest': digest,
        'size': data.length,
      }),
    );
  }

  @override
  Future<KernelUpdateList?> updates() async => KernelUpdateList.fromJson({
    'schemaVersion': 1,
    'base': manifest.digest,
    'error': null,
    'errorMessage': null,
    'epoch': 0,
    'updates': [for (final u in updateList) u.toJson()],
  });

  @override
  Stream<List<int>> openUpdate(String digest) =>
      Stream.value(updateBytes[digest]!);

  @override
  Future<void> rebase() async => rebased++;

  Completer<void> changed = Completer<void>();

  @override
  Future<KernelUpdateList?> waitForUpdates({
    required String base,
    required int after,
    required bool failed,
    required int epoch,
    required Duration timeout,
  }) async {
    final elapsed = Stopwatch()..start();
    while (true) {
      final list = (await updates())!;
      final latest = list.updates.isEmpty ? 0 : list.updates.last.sequence;
      if (list.base != base || latest != after) return list;
      final remaining = timeout - elapsed.elapsed;
      if (remaining <= Duration.zero) return list;
      await changed.future.timeout(remaining, onTimeout: () {});
    }
  }

  @override
  Future<KernelBundleManifest?> currentManifest() async => manifest;

  @override
  Stream<List<int>> openFile(String digest) {
    final path = manifest.file(digest)!.path;
    final bytes = _bytes[path]!;
    final end = truncate ? bytes.length ~/ 2 : bytes.length;
    return Stream.fromIterable([
      for (var i = 0; i < end; i += 65536)
        bytes.sublist(i, i + 65536 > end ? end : i + 65536),
    ]);
  }

  @override
  PreviewStatus get status => PreviewStatus.fromJson({
    'schemaVersion': 1,
    'digest': manifest.digest,
    'error': null,
  });
}

void main() {
  late TlsIdentity identity;
  late SecureDevServer server;
  late PairingStore store;
  late PairingTicket ticket;
  late _Source source;
  late Uint8List large;
  setUpAll(() async {
    identity = await TlsIdentity.generate('127.0.0.1');
    large = Uint8List.fromList([
      for (var i = 0; i < 3 * 1024 * 1024 + 17; i++) i % 251,
    ]);
  });
  setUp(() async {
    source = _Source({
      'kernel_blob.bin': large,
      'assets/a.txt': utf8.encode('hello'),
      'assets/empty': const [],
    });
    store = PairingStore(runtime: kernelProfile);
    server = await SecureDevServer.bind(
      context: identity.context,
      pairing: store,
      kernel: source,
      reload: VmSession().reload,
      previewStatus: () => source.status,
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

  Future<int> raw(String path) async {
    final client = HttpClient(context: trustCertificate(identity.certificate));
    try {
      final request = await client.getUrl(ticket.endpoint.resolve(path));
      final response = await request.close();
      await response.drain<void>();
      return response.statusCode;
    } finally {
      client.close(force: true);
    }
  }

  Future<String> download(RunnerConnection client, BundleFile file) async {
    final digest = StreamingDigest();
    var length = 0;
    await for (final chunk in client.bundleFile(file)) {
      digest.add(chunk);
      length += chunk.length;
    }
    expect(length, file.size);
    return digest.close();
  }

  test(
    'a paired runner downloads every file and each matches its digest',
    () async {
      final client = RunnerConnection(ticket, kernelProfile);
      try {
        await client.pair();
        final manifest = await client.bundleManifest();
        expect(manifest.digest, source.manifest.digest);
        expect(kernelBundleDigestMatches(manifest), isTrue);
        expect((await client.previewStatus()).digest, manifest.digest);
        for (final file in manifest.files) {
          expect(await download(client, file), file.digest, reason: file.path);
        }
      } finally {
        client.close();
      }
    },
  );

  test('bundle routes need a session', () async {
    expect(await raw('/v1/bundle'), 401);
    expect(await raw('/v1/bundle/files/${'a' * 64}'), 401);
  });

  test('unknown or malformed digests are refused', () async {
    final client = RunnerConnection(ticket, kernelProfile);
    await client.pair();
    final bogus = BundleFile.fromJson({
      'path': 'x',
      'digest': 'a' * 64,
      'size': 1,
    });
    await expectLater(
      client.bundleFile(bogus).drain<void>(),
      throwsA(isA<TransportException>()),
    );
    client.close();
  });

  test('a file that ends early fails instead of being accepted', () async {
    final client = RunnerConnection(ticket, kernelProfile);
    await client.pair();
    source.truncate = true;
    final kernel = source.manifest.files.firstWhere(
      (f) => f.path == 'kernel_blob.bin',
    );
    await expectLater(download(client, kernel), throwsA(anything));
    client.close();
  });

  test('a manifest of another runtime is not offered', () async {
    final other = PairingStore(runtime: widgetProfile);
    final strict = await SecureDevServer.bind(
      context: identity.context,
      pairing: other,
      kernel: source,
    );
    addTearDown(strict.close);
    final widgetTicket = PairingTicket.fromJson({
      'schemaVersion': 1,
      'endpoint': 'https://127.0.0.1:${strict.port}',
      'project': 'demo',
      'runtime': widgetProfile.toJson(),
      'secret': other.secret,
      'expiresAt': other.pairingExpiresAt.millisecondsSinceEpoch,
      'certificate': base64Encode(identity.certificate),
    });
    final client = RunnerConnection(widgetTicket, widgetProfile);
    await client.pair();
    await expectLater(
      client.bundleManifest(),
      throwsA(isA<TransportException>()),
    );
    client.close();
  });

  test('a server without a bundle has no bundle routes', () async {
    final plain = await SecureDevServer.bind(
      context: identity.context,
      pairing: PairingStore(runtime: kernelProfile),
    );
    addTearDown(plain.close);
    final client = RunnerConnection(
      PairingTicket.fromJson({
        'schemaVersion': 1,
        'endpoint': 'https://127.0.0.1:${plain.port}',
        'project': 'demo',
        'runtime': kernelProfile.toJson(),
        'secret': plain.pairing.secret,
        'expiresAt': plain.pairing.pairingExpiresAt.millisecondsSinceEpoch,
        'certificate': base64Encode(identity.certificate),
      }),
      kernelProfile,
    );
    await client.pair();
    await expectLater(
      client.bundleManifest(),
      throwsA(isA<TransportException>()),
    );
    client.close();
  });

  test('updates are listed and streamed in order', () async {
    source.addUpdate(utf8.encode('first'));
    source.addUpdate(List.filled(200000, 7));
    final client = RunnerConnection(ticket, kernelProfile);
    await client.pair();
    final list = await client.updateList();
    expect(list.base, source.manifest.digest);
    expect(list.updates.map((u) => u.sequence), [1, 2]);
    for (final update in list.updates) {
      final digest = StreamingDigest();
      await for (final chunk in client.updateFile(update)) {
        digest.add(chunk);
      }
      expect(digest.close(), update.digest);
    }
    client.close();
  });

  test('update routes need a session and known digests', () async {
    source.addUpdate(utf8.encode('first'));
    expect(await raw('/v1/updates'), 401);
    expect(await raw('/v1/updates/${source.updateList.first.digest}'), 401);
    final client = RunnerConnection(ticket, kernelProfile);
    await client.pair();
    final unknown = KernelUpdate.fromJson({
      'sequence': 9,
      'digest': 'a' * 64,
      'size': 1,
    });
    await expectLater(
      client.updateFile(unknown).drain<void>(),
      throwsA(isA<TransportException>()),
    );
    client.close();
  });

  test('a runner can ask for a new bundle', () async {
    final client = RunnerConnection(ticket, kernelProfile);
    await client.pair();
    await client.requestRebase();
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(source.rebased, 1);
    client.close();
    final anonymous = HttpClient(
      context: trustCertificate(identity.certificate),
    );
    final request = await anonymous.postUrl(
      ticket.endpoint.resolve('/v1/rebase'),
    );
    final response = await request.close();
    await response.drain<void>();
    expect(response.statusCode, 401);
    anonymous.close(force: true);
    expect(source.rebased, 1);
  });

  group('reload through the computer', () {
    late FakeVmService vm;
    setUp(() async => vm = await FakeVmService.start());
    tearDown(() => vm.close());

    KernelReloadRequest request({
      String? address,
      String update = 'file:///phone/u.dill',
    }) => KernelReloadRequest.fromJson({
      'schemaVersion': 1,
      'vmService': address ?? vm.address,
      'update': update,
      'runnerIsolate': 'isolates/1',
    });

    test('the server reloads the project isolate and reassembles', () async {
      final client = RunnerConnection(ticket, kernelProfile);
      await client.pair();
      final result = await client.reloadOnServer(request());
      expect(result.ok, isTrue, reason: result.reason);
      final reload = vm.calls.firstWhere((c) => c['method'] == 'reloadSources');
      expect(reload['isolateId'], 'isolates/2');
      expect(reload['rootLibUri'], 'file:///phone/u.dill');
      expect(vm.calls.last['method'], 'ext.flutter.reassemble');
      client.close();
    });

    test('a refused reload comes back with the reason', () async {
      vm.reloadSucceeds = false;
      final client = RunnerConnection(ticket, kernelProfile);
      await client.pair();
      final result = await client.reloadOnServer(request());
      expect(result.ok, isFalse);
      expect(result.reason, 'the VM refused the change');
      client.close();
    });

    test('a service the computer cannot reach is reported', () async {
      final client = RunnerConnection(ticket, kernelProfile);
      await client.pair();
      final result = await client.reloadOnServer(
        request(address: 'http://127.0.0.1:9/x=/'),
      );
      expect(result.ok, isFalse);
      expect(result.reason, contains('could not reach the VM service'));
      client.close();
    });

    test('it needs a session and refuses other machines', () async {
      expect(await raw('/v1/reload'), 401);
      final anonymous = HttpClient(
        context: trustCertificate(identity.certificate),
      );
      final unauthenticated = await anonymous.postUrl(
        ticket.endpoint.resolve('/v1/reload'),
      );
      unauthenticated.headers.contentType = ContentType.json;
      unauthenticated.add(utf8.encode(jsonEncode(request().toJson())));
      expect((await unauthenticated.close()).statusCode, 401);
      anonymous.close(force: true);

      final client = RunnerConnection(ticket, kernelProfile);
      await client.pair();
      expect(
        () => KernelReloadRequest.fromJson({
          ...request().toJson(),
          'vmService': 'http://192.168.0.9:1/x/',
        }),
        throwsA(isA<ContractException>()),
      );
      expect(vm.calls, isEmpty);
      client.close();
    });
  });

  group('waiting for updates', () {
    test('the runner is told of an update as soon as it exists', () async {
      final client = RunnerConnection(ticket, kernelProfile);
      await client.pair();
      final waiting = client.waitForUpdates(
        base: source.manifest.digest,
        after: 0,
        failed: false,
        epoch: 0,
      );
      await Future<void>.delayed(const Duration(milliseconds: 100));
      final timer = Stopwatch()..start();
      source.addUpdate(utf8.encode('first'));
      source.changed.complete();
      source.changed = Completer<void>();
      final list = await waiting;
      expect(list.updates.single.sequence, 1);
      expect(timer.elapsedMilliseconds, lessThan(1000));
      client.close();
    });

    test('a runner that is behind is answered at once', () async {
      source.addUpdate(utf8.encode('first'));
      final client = RunnerConnection(ticket, kernelProfile);
      await client.pair();
      final timer = Stopwatch()..start();
      final list = await client.waitForUpdates(
        base: source.manifest.digest,
        after: 0,
        failed: false,
        epoch: 0,
      );
      expect(list.updates, hasLength(1));
      expect(timer.elapsedMilliseconds, lessThan(500));
      client.close();
    });

    test('malformed waits and missing sessions are refused', () async {
      final base = source.manifest.digest;
      expect(await raw('/v1/updates/wait/$base/0/0/0'), 401);
      final token = store
          .redeem(
            PairRequest.fromJson({
              'schemaVersion': 1,
              'secret': store.secret,
              'runtime': kernelProfile.toJson(),
            }),
          )
          .token;
      Future<int> authorized(String path) async {
        final client = HttpClient(
          context: trustCertificate(identity.certificate),
        );
        try {
          final request = await client.getUrl(ticket.endpoint.resolve(path));
          request.headers.set('Authorization', 'Bearer $token');
          final response = await request.close();
          await response.drain<void>();
          return response.statusCode;
        } finally {
          client.close(force: true);
        }
      }

      for (final bad in [
        '/v1/updates/wait/short/0/0/0',
        '/v1/updates/wait/$base/x/0/0',
        '/v1/updates/wait/$base/-1/0/0',
        '/v1/updates/wait/$base/0/2/0',
        '/v1/updates/wait/$base/0/0/-1',
        '/v1/updates/wait/$base/0/0',
        '/v1/updates/wait/$base/0/0/0/extra',
      ]) {
        expect(await authorized(bad), 400, reason: bad);
      }
    });
  });
}
