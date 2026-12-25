import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:zapbird_protocol/zapbird_protocol.dart';
import 'package:zapbird_runtime/zapbird_runtime.dart';

Future<void> main(List<String> args) async {
  final file = File(args.last);
  if (args.first == 'compile') {
    await file.writeAsBytes(
      compilePreview(
        "import 'package:flutter/widgets.dart'; Widget createPreview() => Center(child: Text('AOT fixture'));",
        'demo',
      ),
    );
    return;
  }
  final bytes = await file.readAsBytes();
  final manifest = ArtifactManifest.fromJson({
    'schemaVersion': 1,
    'digest': sha256.convert(bytes).toString(),
    'size': bytes.length,
    'runtime': widgetProfile.toJson(),
    'capabilities': <String>[],
    'entrypoint': {
      'library': 'package:demo/main.dart',
      'function': 'createPreview',
    },
  });
  final session = await WidgetBackend().load(
    ArtifactVerifier(runtime: widgetProfile).verify(manifest, bytes),
  );
  if (session.root.child?.text != 'AOT fixture')
    throw StateError('Unexpected preview');
  await session.dispose();
  stdout.writeln('AOT worker rendered verified fixture');
}
