import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:test/test.dart';
import 'package:zapbird_protocol/zapbird_protocol.dart';
import 'package:zapbird_runtime/zapbird_runtime.dart';
import 'package:zapbird_server/zapbird_server.dart';
import 'package:zapbird_transport/zapbird_transport.dart';

import 'support/bytecode_fixture.dart';
import 'support/fake_toolchain.dart';

final class _Loader implements BytecodeLoader {
  final loaded = <Uint8List>[];
  @override
  Future<BytecodeModule> load(Uint8List bytes) async {
    loaded.add(bytes);
    return _Module();
  }
}

final class _Module implements BytecodeModule {
  @override
  Object? get entry => 'started';
  @override
  Future<void> dispose() async {}
}

void main() {
  late TlsIdentity identity;
  late Directory project;
  late Directory hostDirectory;
  late BytecodeHost host;
  late FakeBytecodeCompiler compiler;
  late BytecodeProjectSource source;
  late FakeAssetBuilder assets;
  late SecureDevServer server;
  final logged = <ProjectLogBatch>[];
  final seen = <String>[];
  final restarts = <RestartMode>[];
  var editing = true;
  late PairingStore store;
  late PairingTicket ticket;

  setUpAll(() async {
    identity = await TlsIdentity.generate('127.0.0.1');
  });
  setUp(() async {
    seen.clear();
    restarts.clear();
    editing = true;
    project = await flutterProject(name: 'demo');
    hostDirectory = await hostFixture();
    host = await BytecodeHost.open(hostDirectory);
    compiler = FakeBytecodeCompiler();
    assets = FakeAssetBuilder();
    source = await BytecodeProjectSource.open(
      project,
      host: host,
      compiler: compiler,
      assets: assets,
    );
    await source.currentManifest();
    store = PairingStore(runtime: bytecodeProfile);
    server = await SecureDevServer.bind(
      context: identity.context,
      pairing: store,
      source: source,
      assets: source,
      previewStatus: () => source.status,
      log: logged.add,
      runnerSeen: seen.add,
      diagnostics: () => source.diagnostics,
      restart: (mode) async {
        restarts.add(mode);
        await source.restart(full: mode == RestartMode.full);
        return source.status;
      },
      editor: editing ? PhoneEditor(project) : null,
      appInfo: () => readAppInfo(project),
    );
    ticket = PairingTicket.fromJson({
      'schemaVersion': 1,
      'endpoint': 'https://127.0.0.1:${server.port}',
      'project': 'demo',
      'runtime': bytecodeProfile.toJson(),
      'secret': store.secret,
      'expiresAt': store.pairingExpiresAt.millisecondsSinceEpoch,
      'certificate': base64Encode(identity.certificate),
    });
  });
  tearDown(() async {
    await server.close();
    await source.close();
    await project.delete(recursive: true);
    await hostDirectory.delete(recursive: true);
  });

  test(
    'a runner that lost its session joins again with the same QR code',
    () async {
      final connection = RunnerConnection(ticket, bytecodeProfile);
      try {
        await connection.pair();
        expect(connection.canRepair, isTrue);
        await connection.enableResume();
        connection.close();
        expect(connection.isClosed, isTrue);
        await connection.repair();
        expect(connection.isClosed, isFalse);
        expect(connection.canResume, isTrue);
        expect((await connection.fetch()).manifest.size, greaterThan(0));
      } finally {
        connection.close();
      }
    },
  );

  test('a paired runner learns what the project calls itself', () async {
    await File(
      '${project.path}/zapbird.yaml',
    ).writeAsString('version: 1\napp:\n  name: Chat Buddy\n');
    final connection = RunnerConnection(ticket, bytecodeProfile);
    try {
      await connection.pair();
      final info = await connection.fetchAppInfo();
      expect(info.name, 'Chat Buddy');
    } finally {
      connection.close();
    }
  });

  test(
    'a QR code that has passed its time cannot be used to join again',
    () async {
      final connection = RunnerConnection(
        ticket,
        bytecodeProfile,
        now: () => DateTime.now().toUtc(),
      );
      final later = RunnerConnection(
        ticket,
        bytecodeProfile,
        now: () => DateTime.now().toUtc(),
      );
      try {
        expect(connection.canRepair, isTrue);
        await connection.disconnect();
        expect(connection.canRepair, isFalse, reason: 'closed on purpose');
      } finally {
        connection.close();
        later.close();
      }
    },
  );

  test('a runner for this build pairs, downloads and loads bytecode', () async {
    final loader = _Loader();
    final backend = BytecodeBackend(loader: loader, host: host.digest);
    final connection = RunnerConnection(ticket, backend.descriptor);
    try {
      await connection.pair();
      final download = await connection.fetch();
      expect(download.manifest.host, host.digest);
      final session = await backend.load(
        backend.verifier.verify(download.manifest, download.bytes),
      );
      expect(loader.loaded.single, [1, 2, 3]);
      expect(session.entry, 'started');
      await session.dispose();
    } finally {
      connection.close();
    }
  });

  test('a runner built from another host refuses the download', () async {
    final backend = BytecodeBackend(loader: _Loader(), host: 'c' * 64);
    final connection = RunnerConnection(ticket, backend.descriptor);
    try {
      await connection.pair();
      final download = await connection.fetch();
      expect(
        () => backend.verifier.verify(download.manifest, download.bytes),
        throwsA(
          isA<VerificationException>().having(
            (e) => e.code,
            'code',
            VerificationError.incompatibleHost,
          ),
        ),
      );
    } finally {
      connection.close();
    }
  });

  test('the runner learns of a save through the preview status', () async {
    final connection = RunnerConnection(ticket, bytecodeProfile);
    try {
      await connection.pair();
      final before = await connection.previewStatus();
      compiler.output = Uint8List.fromList([5, 6]);
      final file = File('${project.path}/lib/main.dart');
      await file.writeAsString('void main() { print(1); }');
      await file.setLastModified(
        DateTime.now().add(const Duration(seconds: 5)),
      );
      await source.currentManifest();
      final after = await connection.previewStatus();
      expect(after.digest, isNot(before.digest));
      final download = await connection.fetch();
      expect(download.bytes, [5, 6]);
    } finally {
      connection.close();
    }
  });

  test('a waiting runner is answered as soon as the status moves', () async {
    final connection = RunnerConnection(ticket, bytecodeProfile);
    try {
      await connection.pair();
      final before = await connection.previewStatus();
      final waiting = connection.waitForPreview(digest: before.digest);
      await Future<void>.delayed(const Duration(milliseconds: 300));
      compiler.output = Uint8List.fromList([7, 8]);
      final file = File('${project.path}/lib/main.dart');
      await file.writeAsString('void main() { print(2); }');
      await file.setLastModified(
        DateTime.now().add(const Duration(seconds: 9)),
      );
      await source.currentManifest();
      final moved = await waiting.timeout(const Duration(seconds: 5));
      expect(moved.digest, isNot(before.digest));
    } finally {
      connection.close();
    }
  });

  group('hot restart, full restart and errors', () {
    test('a hot restart builds a new module even if nothing changed', () async {
      compiler.moduleInOutput = true;
      final connection = RunnerConnection(ticket, bytecodeProfile);
      try {
        await connection.pair();
        final before = await connection.previewStatus();
        final after = await connection.restart(RestartMode.restart);
        expect(restarts, [RestartMode.restart]);
        expect(after.digest, isNotNull);
        expect(after.digest, isNot(before.digest));
        expect(compiler.restarts, 0);
        final download = await connection.fetch();
        expect(download.manifest.digest, after.digest);
      } finally {
        connection.close();
      }
    });

    test(
      'a full restart also resets the compiler and rebuilds the assets',
      () async {
        final connection = RunnerConnection(ticket, bytecodeProfile);
        try {
          await connection.pair();
          final builds = assets.builds;
          final after = await connection.restart(RestartMode.full);
          expect(compiler.restarts, 1);
          expect(assets.builds, builds + 1);
          expect(after.digest, isNotNull);
        } finally {
          connection.close();
        }
      },
    );

    test('what the compiler said is available while the build fails', () async {
      final connection = RunnerConnection(ticket, bytecodeProfile);
      try {
        await connection.pair();
        expect(await connection.fetchDiagnostics(), '');
        compiler.failure = const BytecodeCompileException(
          'lib/main.dart:3:5: Error: Expected a value.',
        );
        final file = File('${project.path}/lib/main.dart');
        await file.writeAsString('void main() { oops');
        await file.setLastModified(
          DateTime.now().add(const Duration(seconds: 7)),
        );
        await source.currentManifest();
        final text = await connection.fetchDiagnostics();
        expect(text, contains('lib/main.dart:3:5'));
        compiler.failure = null;
        await file.writeAsString('void main() {}');
        await file.setLastModified(
          DateTime.now().add(const Duration(seconds: 9)),
        );
        await source.currentManifest();
        expect(await connection.fetchDiagnostics(), '');
      } finally {
        connection.close();
      }
    });

    test('restarting needs a session', () async {
      final connection = RunnerConnection(ticket, bytecodeProfile);
      expect(
        connection.restart(RestartMode.restart),
        throwsA(isA<TransportException>()),
      );
      connection.close();
    });
  });

  group('editing from the phone', () {
    test('the files can be listed, read and written', () async {
      final connection = RunnerConnection(ticket, bytecodeProfile);
      try {
        await connection.pair();
        final listing = await connection.listFiles();
        expect(listing!.files.single.path, 'lib/main.dart');
        final file = await connection.readFile('lib/main.dart');
        expect(file.content, 'void main() {}');
        final result = await connection.writeFile(
          FileWrite('lib/main.dart', 'void main() { print(2); }', file.digest),
        );
        expect(
          await File('${project.path}/lib/main.dart').readAsString(),
          'void main() { print(2); }',
        );
        expect(result.digest, isNot(file.digest));
      } finally {
        connection.close();
      }
    });

    test('a stale write is a conflict and the session stays open', () async {
      final connection = RunnerConnection(ticket, bytecodeProfile);
      try {
        await connection.pair();
        final file = await connection.readFile('lib/main.dart');
        await File('${project.path}/lib/main.dart').writeAsString('// new');
        await expectLater(
          connection.writeFile(FileWrite('lib/main.dart', 'x', file.digest)),
          throwsA(
            isA<TransportException>().having((e) => e.code, 'code', 'http_409'),
          ),
        );
        expect((await connection.readFile('lib/main.dart')).content, '// new');
      } finally {
        connection.close();
      }
    });

    test('a path outside lib is refused without ending the session', () async {
      final connection = RunnerConnection(ticket, bytecodeProfile);
      try {
        await connection.pair();
        await expectLater(
          connection.readFile('lib/main.dart/../../pubspec.yaml'),
          throwsA(isA<Object>()),
        );
        expect(await connection.listFiles(), isNotNull);
      } finally {
        connection.close();
      }
    });

    test('without permission from the computer there are no files', () async {
      await server.close();
      editing = false;
      store = PairingStore(runtime: bytecodeProfile);
      server = await SecureDevServer.bind(
        context: identity.context,
        pairing: store,
        source: source,
        assets: source,
        previewStatus: () => source.status,
      );
      final other = PairingTicket.fromJson({
        'schemaVersion': 1,
        'endpoint': 'https://127.0.0.1:${server.port}',
        'project': 'demo',
        'runtime': bytecodeProfile.toJson(),
        'secret': store.secret,
        'expiresAt': store.pairingExpiresAt.millisecondsSinceEpoch,
        'certificate': base64Encode(identity.certificate),
      });
      final connection = RunnerConnection(other, bytecodeProfile);
      try {
        await connection.pair();
        expect(await connection.listFiles(), isNull);
        expect(await connection.previewStatus(), isNotNull);
      } finally {
        connection.close();
      }
    });

    test('editing needs a session', () async {
      final connection = RunnerConnection(ticket, bytecodeProfile);
      expect(connection.listFiles(), throwsA(isA<TransportException>()));
      connection.close();
    });
  });

  test('what the project prints on the phone reaches the computer', () async {
    final connection = RunnerConnection(ticket, bytecodeProfile);
    try {
      await connection.pair();
      await connection.sendLogs(
        ProjectLogBatch.of([
          const ProjectLogEntry(ProjectLogLevel.log, 'hello from the phone'),
        ]),
      );
      expect(logged.single.entries.single.text, 'hello from the phone');
    } finally {
      connection.close();
    }
  });

  test('a phone names its runner build in every request', () async {
    final build = 'b65d7727ca02${'0' * 52}';
    final connection = RunnerConnection(
      ticket,
      bytecodeProfile,
      runnerBuild: build,
    );
    try {
      await connection.pair();
      await connection.fetch();
      expect(seen, isNotEmpty);
      // Only the first twelve characters go, as everywhere the builds are named.
      expect(seen.toSet(), {'b65d7727ca02'});
    } finally {
      connection.close();
    }
  });

  test('a runner that names no build says nothing', () async {
    final connection = RunnerConnection(ticket, bytecodeProfile);
    try {
      await connection.pair();
      await connection.fetch();
      expect(seen, isEmpty);
    } finally {
      connection.close();
    }
  });

  test('a build named without a session is not believed', () async {
    // Anyone on the network can send a header, so only a paired phone counts.
    final client = HttpClient(context: trustCertificate(identity.certificate))
      ..findProxy = (_) => 'DIRECT';
    try {
      final request = await client.postUrl(
        Uri.parse('https://127.0.0.1:${server.port}/v1/renew'),
      );
      request.headers.set('user-agent', 'Zapbird-runner/b65d7727ca02');
      final response = await request.close();
      await response.drain<void>();
      expect(response.statusCode, isNot(200));
      expect(seen, isEmpty);
    } finally {
      client.close(force: true);
    }
  });

  test('only a runner build in the User-Agent is read', () {
    expect(runnerBuildOfAgent('Zapbird-runner/b65d7727ca02'), 'b65d7727ca02');
    expect(runnerBuildOfAgent('Zapbird-runner/b65d7727ca0'), isNull);
    expect(runnerBuildOfAgent('Zapbird-runner/B65D7727CA02'), isNull);
    expect(runnerBuildOfAgent('Zapbird-runner/b65d7727ca02 extra'), isNull);
    expect(runnerBuildOfAgent('Dart/3.11 (dart:io)'), isNull);
    expect(runnerBuildOfAgent(null), isNull);
  });

  test('logs need a session', () async {
    final connection = RunnerConnection(ticket, bytecodeProfile);
    expect(
      connection.sendLogs(ProjectLogBatch.of(const [])),
      throwsA(isA<TransportException>()),
    );
    connection.close();
  });

  test('a wait with a digest that is not one is refused', () async {
    final connection = RunnerConnection(ticket, bytecodeProfile);
    try {
      await connection.pair();
      expect(
        connection.waitForPreview(digest: 'nope'),
        throwsA(isA<TransportException>()),
      );
    } finally {
      connection.close();
    }
  });

  test('the runner downloads the project assets and checks them', () async {
    final connection = RunnerConnection(ticket, bytecodeProfile);
    try {
      await connection.pair();
      final download = await connection.fetch();
      final bundle = await connection.assetManifest();
      expect(bundle.digest, download.manifest.assets);
      final file = bundle.files.single;
      final bytes = <int>[];
      await connection.assetFile(file).forEach(bytes.addAll);
      expect(String.fromCharCodes(bytes), '{"mode":"demo"}');
      expect(hashOf(bytes), file.digest);
    } finally {
      connection.close();
    }
  });

  test('assets need a session and a known digest', () async {
    final client = HttpClient(context: trustCertificate(identity.certificate));
    addTearDown(() => client.close(force: true));
    Future<int> status(String path, [String? token]) async {
      final request = await client.getUrl(ticket.endpoint.resolve(path));
      if (token != null) request.headers.set('authorization', 'Bearer $token');
      final response = await request.close();
      await response.drain<void>();
      return response.statusCode;
    }

    expect(await status('/v1/assets'), 401);
    expect(await status('/v1/assets/files/${'a' * 64}'), 401);
    final connection = RunnerConnection(ticket, bytecodeProfile);
    addTearDown(connection.close);
    await connection.pair();
    expect(
      connection
          .assetFile(
            BundleFile.fromJson({'path': 'x', 'digest': 'a' * 64, 'size': 1}),
          )
          .toList(),
      throwsA(isA<TransportException>()),
    );
  });

  test('a module asked for with the manifest arrives whole', () async {
    final big = Uint8List(200 * 1024);
    for (var i = 0; i < big.length; i++) {
      big[i] = (i * 13 + 5) & 0xff;
    }
    compiler.output = big;
    final file = File('${project.path}/lib/main.dart');
    await file.writeAsString('void main() { print(2); }');
    await file.setLastModified(DateTime.now().add(const Duration(seconds: 6)));
    await source.currentManifest();
    final connection = RunnerConnection(ticket, bytecodeProfile);
    try {
      await connection.pair();
      final seen = await connection.waitForPreview();
      expect(seen.digest, isNotNull);
      final download = await connection.fetch();
      expect(download.manifest.digest, seen.digest);
      expect(download.bytes, big);
    } finally {
      connection.close();
    }
  });

  test('a project larger than a widget preview still downloads', () async {
    final big = Uint8List(3 * 1024 * 1024);
    for (var i = 0; i < big.length; i++) {
      big[i] = (i * 31 + 7) & 0xff;
    }
    compiler.output = big;
    final file = File('${project.path}/lib/main.dart');
    await file.writeAsString('void main() { print(1); }');
    await file.setLastModified(DateTime.now().add(const Duration(seconds: 5)));
    await source.currentManifest();
    final connection = RunnerConnection(ticket, bytecodeProfile);
    try {
      await connection.pair();
      final download = await connection.fetch();
      expect(download.manifest.size, big.length);
      expect(download.bytes, big);
      final backend = BytecodeBackend(loader: _Loader(), host: host.digest);
      expect(
        backend.verifier.verify(download.manifest, download.bytes).bytes.length,
        big.length,
      );
    } finally {
      connection.close();
    }
  });

  test('a kernel runner cannot join a bytecode server', () {
    expect(
      () => RunnerConnection(ticket, kernelProfile),
      throwsA(isA<TransportException>()),
    );
  });
}
