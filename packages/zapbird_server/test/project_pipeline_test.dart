import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';
import 'package:zapbird_protocol/zapbird_protocol.dart';
import 'package:zapbird_runtime/zapbird_runtime.dart';
import 'package:zapbird_server/zapbird_server.dart';
import 'package:zapbird_transport/zapbird_transport.dart';

void main() {
  test(
    'project changes travel through Dart TLS into the runtime without a host build',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'zapbird_project_test_',
      );
      SecureDevServer? server;
      RunnerConnection? client;
      ProjectWatcher? watcher;
      try {
        await Directory('${directory.path}/lib').create();
        await File('${directory.path}/app.json').writeAsString(
          jsonEncode({
            'schemaVersion': 1,
            'name': 'demo',
            'entrypoint': 'lib/main.dart',
            'capabilities': <String>[],
          }),
        );
        final file = File('${directory.path}/lib/main.dart');
        Future<void> source(String text) => file
            .writeAsString(
              "import 'package:flutter/widgets.dart'; Widget createPreview() => Center(child: Text('$text')); ",
            )
            .then((_) {});
        await source('Core A');
        final artifacts = await ProjectArtifactSource.open(directory);
        await artifacts.currentManifest();
        watcher = ProjectWatcher(artifacts)..start();
        final identity = await TlsIdentity.generate('127.0.0.1');
        final pairing = PairingStore(runtime: widgetProfile);
        server = await SecureDevServer.bind(
          context: identity.context,
          source: artifacts,
          pairing: pairing,
          previewStatus: () => artifacts.status,
        );
        final ticket = PairingTicket.decode(
          utf8.encode(
            jsonEncode({
              'schemaVersion': 1,
              'endpoint': 'https://127.0.0.1:${server.port}',
              'project': 'demo',
              'runtime': widgetProfile.toJson(),
              'secret': pairing.secret,
              'expiresAt': pairing.pairingExpiresAt.millisecondsSinceEpoch,
              'certificate': base64Encode(identity.certificate),
            }),
          ),
        );
        client = RunnerConnection(ticket, widgetProfile);
        await client.pair();
        Future<String?> preview() async {
          final download = await client!.fetch();
          final session = await WidgetBackend().load(
            ArtifactVerifier(
              runtime: widgetProfile,
            ).verify(download.manifest, download.bytes),
          );
          final text = session.root.child?.text;
          await session.dispose();
          return text;
        }

        Future<PreviewStatus> waitFor(
          bool Function(PreviewStatus) predicate,
        ) async {
          final deadline = DateTime.now().add(const Duration(seconds: 15));
          while (DateTime.now().isBefore(deadline)) {
            final status = await client!.previewStatus();
            if (predicate(status)) return status;
            await Future<void>.delayed(const Duration(milliseconds: 50));
          }
          throw StateError('Watcher did not publish the expected state');
        }

        expect(await preview(), 'Core A');
        final first = await client.previewStatus();
        await source('Core B');
        final second = await waitFor(
          (status) => status.digest != first.digest && status.error == null,
        );
        expect(await preview(), 'Core B');
        await file.writeAsString('invalid Dart source');
        final failed = await waitFor(
          (status) => status.error == 'compile_failed',
        );
        expect(failed.digest, second.digest);
        expect(await preview(), 'Core B');
        final replacement = File('${directory.path}/lib/replacement.dart');
        await replacement.writeAsString(
          "import 'package:flutter/widgets.dart'; Widget createPreview() => Center(child: Text('Core C'));",
        );
        await replacement.rename(file.path);
        await waitFor(
          (status) => status.error == null && status.digest != second.digest,
        );
        expect(await preview(), 'Core C');
        await client.disconnect();
      } finally {
        client?.close();
        await watcher?.close();
        await server?.close();
        await directory.delete(recursive: true);
      }
    },
  );
  test(
    'project entrypoints cannot follow symlinks outside the selected root',
    () async {
      final root = await Directory.systemTemp.createTemp('zapbird_path_test_');
      final outside = await Directory.systemTemp.createTemp(
        'zapbird_external_',
      );
      try {
        await Directory('${root.path}/lib').create();
        await File('${root.path}/app.json').writeAsString(
          jsonEncode({
            'schemaVersion': 1,
            'name': 'demo',
            'entrypoint': 'lib/main.dart',
            'capabilities': <String>[],
          }),
        );
        await File('${outside.path}/main.dart').writeAsString('external');
        await Link(
          '${root.path}/lib/main.dart',
        ).create('${outside.path}/main.dart');
        final source = await ProjectArtifactSource.open(root);
        await expectLater(
          source.currentManifest(),
          throwsA(predicate((error) => error.toString().contains('outside'))),
        );
      } finally {
        await root.delete(recursive: true);
        await outside.delete(recursive: true);
      }
    },
    skip: Platform.isWindows,
  );
}
