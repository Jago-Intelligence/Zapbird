import 'dart:convert';

import 'package:test/test.dart';
import 'package:zapbird_protocol/zapbird_protocol.dart';
import 'package:zapbird_runtime/zapbird_runtime.dart';
import 'package:zapbird_server/zapbird_server.dart';
import 'package:zapbird_transport/zapbird_transport.dart';

import 'support/bytecode_fixture.dart';
import 'support/fake_toolchain.dart';

void main() {
  test(
    'every request is traced with its status and time, and no secret',
    () async {
      final identity = await TlsIdentity.generate('127.0.0.1');
      final project = await flutterProject(name: 'demo');
      final hostDirectory = await hostFixture();
      final host = await BytecodeHost.open(hostDirectory);
      final source = await BytecodeProjectSource.open(
        project,
        host: host,
        compiler: FakeBytecodeCompiler(),
        assets: FakeAssetBuilder(),
      );
      await source.currentManifest();
      final store = PairingStore(runtime: bytecodeProfile);
      final lines = <String>[];
      final server = await SecureDevServer.bind(
        context: identity.context,
        pairing: store,
        source: source,
        assets: source,
        previewStatus: () => source.status,
        trace: lines.add,
      );
      final ticket = PairingTicket.fromJson({
        'schemaVersion': 1,
        'endpoint': 'https://127.0.0.1:${server.port}',
        'project': 'demo',
        'runtime': bytecodeProfile.toJson(),
        'secret': store.secret,
        'expiresAt': store.pairingExpiresAt.millisecondsSinceEpoch,
        'certificate': base64Encode(identity.certificate),
      });
      final connection = RunnerConnection(ticket, bytecodeProfile);
      try {
        await connection.pair();
        final download = await connection.fetch();
        // Wait for the last line, which is written after the response is sent.
        for (var i = 0; i < 50 && lines.length < 3; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 20));
        }
        final text = lines.join('\n');
        expect(text, contains('POST /v1/pair 200'));
        expect(text, contains('GET /v1/manifest 200'));
        expect(
          text,
          contains(RegExp(r'GET /v1/artifacts/[a-f0-9]{8}… 200 \d+ms')),
        );
        expect(text, isNot(contains(download.manifest.digest)));
        expect(text, isNot(contains(store.secret)));
      } finally {
        connection.close();
        await server.close();
        await source.close();
        await project.delete(recursive: true);
        await hostDirectory.delete(recursive: true);
      }
    },
  );

  test('--verbose is read', () {
    expect(ServerOptions.parse(['--verbose']).verbose, isTrue);
    expect(ServerOptions.parse([]).verbose, isFalse);
  });
}
