import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zapbird_flutter_adapter/zapbird_flutter_adapter.dart';
import 'package:zapbird_protocol/zapbird_protocol.dart';
import 'package:zapbird_runtime/zapbird_runtime.dart';
import 'package:zapbird_server/zapbird_server.dart';
import 'package:zapbird_transport/zapbird_transport.dart';

import 'support/application_fixture.dart';

void main() {
  test(
    'Dart compiler and pinned TLS deliver verified application bytes',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'zapbird_application_',
      );
      SecureDevServer? server;
      RunnerConnection? client;
      try {
        await Directory('${directory.path}/lib').create();
        await File('${directory.path}/app.json').writeAsString(
          jsonEncode({
            'schemaVersion': 1,
            'name': 'demo',
            'entrypoint': 'lib/main.dart',
            'capabilities': ['flutter.ui'],
          }),
        );
        await File(
          '${directory.path}/lib/main.dart',
        ).writeAsString(counterSource());
        final source = await ProjectArtifactSource.open(
          directory,
          flutterApplication: true,
          compilerBindings: File(
            '../zapbird_runtime/lib/src/application/bindings.json',
          ),
        );
        final manifest = await source.currentManifest();
        expect(manifest!.entrypoint.function, 'main');
        final identity = await TlsIdentity.generate('127.0.0.1');
        server = await SecureDevServer.bind(
          context: identity.context,
          source: source,
          pairing: PairingStore(runtime: applicationProfile),
        );
        final ticket = PairingTicket.fromJson({
          'schemaVersion': 1,
          'project': 'demo',
          'endpoint': 'https://127.0.0.1:${server.port}',
          'runtime': applicationProfile.toJson(),
          'secret': server.pairing.secret,
          'expiresAt': server.pairing.pairingExpiresAt.millisecondsSinceEpoch,
          'certificate': base64Encode(identity.certificate),
        });
        client = RunnerConnection(ticket, applicationProfile);
        await client.pair();
        final download = await client.fetch();
        final verified = ArtifactVerifier(
          runtime: applicationProfile,
          capabilities: applicationCapabilities,
        ).verify(download.manifest, download.bytes);
        final session = await ApplicationBackend().load(verified);
        expect(session.root, isA<StatefulWidget>());
        await session.dispose();
        await client.disconnect();
      } finally {
        client?.close();
        await server?.close();
        await directory.delete(recursive: true);
      }
    },
  );
}
