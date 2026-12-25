import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:test/test.dart';
import 'package:zapbird_protocol/zapbird_protocol.dart';
import 'package:zapbird_runtime/zapbird_runtime.dart';

VerifiedArtifact artifact(String body) {
  final bytes = compilePreview(
    "import 'package:flutter/widgets.dart'; $body",
    'demo',
  );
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
  return ArtifactVerifier(runtime: widgetProfile).verify(manifest, bytes);
}

void main() {
  test('previews built for the previous interpreter are rejected', () {
    final bytes = compilePreview(
      "import 'package:flutter/widgets.dart'; Widget createPreview() => Text('x');",
      'demo',
    );
    final manifest = ArtifactManifest.fromJson({
      'schemaVersion': 1,
      'digest': sha256.convert(bytes).toString(),
      'size': bytes.length,
      'runtime': {'id': 'zapbird_widgets', 'version': '0.1.0'},
      'capabilities': <String>[],
      'entrypoint': {
        'library': 'package:demo/main.dart',
        'function': 'createPreview',
      },
    });
    expect(widgetProfile.version, '0.2.0');
    expect(widgetProfile.matches(manifest.runtime), isFalse);
    expect(
      () => ArtifactVerifier(runtime: widgetProfile).verify(manifest, bytes),
      throwsA(isA<VerificationException>()),
    );
  });
  test('compiled Flutter factory becomes a bounded preview tree', () async {
    final session = await WidgetBackend().load(
      artifact(
        "Widget createPreview() => Center(child: Text('Core preview'));",
      ),
    );
    expect(session.root.toJson(), {
      'type': 'Center',
      'child': {'type': 'Text', 'text': 'Core preview'},
    });
    await session.dispose();
  });
  test('infinite interpreter loop is terminated outside UI isolate', () async {
    final value = artifact(
      "Widget createPreview() { while (true) {} return Text('never'); }",
    );
    await expectLater(WidgetBackend().load(value), throwsA(isA<Exception>()));
  });
  test('unsupported widgets fail compilation', () {
    expect(
      () => compilePreview(
        "import 'package:flutter/widgets.dart'; Widget createPreview() => Image.network('https://example.com');",
        'demo',
      ),
      throwsA(anything),
    );
  });
  test('widget depth budget is enforced', () async {
    final value = artifact(
      "Widget createPreview() { Widget item = Text('x'); for (int i = 0; i < 40; i++) { item = Center(child: item); } return item; }",
    );
    await expectLater(WidgetBackend().load(value), throwsStateError);
  });
  test('interpreted code cannot read a real host file without a grant', () async {
    final directory = await Directory.systemTemp.createTemp(
      'zapbird_permission_',
    );
    try {
      final file = File('${directory.path}/private.txt');
      await file.writeAsString('sensitive fixture');
      final value = artifact(
        "import 'dart:io'; Widget createPreview() { File('${file.path}').readAsStringSync(); return Text('not allowed'); }",
      );
      await expectLater(WidgetBackend().load(value), throwsStateError);
    } finally {
      await directory.delete(recursive: true);
    }
  });
}
