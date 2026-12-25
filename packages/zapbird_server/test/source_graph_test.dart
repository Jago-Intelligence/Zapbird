import 'dart:io';
import 'dart:typed_data';

import 'package:test/test.dart';
import 'package:zapbird_runtime/zapbird_runtime.dart';
import 'package:zapbird_server/src/project/source_graph.dart';
import 'package:zapbird_server/zapbird_server.dart';

import 'support/project_fixture.dart';

void main() {
  test('relative imports, package imports and exports reach the compiler', () async {
    final root = await projectFixture({
      'lib/start.dart':
          "import 'barrel.dart'; import 'package:demo/values/label.dart'; Widget createPreview() => buildPreview(label);",
      'lib/barrel.dart':
          "export 'package:flutter/widgets.dart'; export 'widgets/body.dart';",
      'lib/values/label.dart': "const label = 'Several files';",
      'lib/widgets/body.dart':
          "import 'package:flutter/widgets.dart'; Widget buildPreview(String label) => Center(child: Text(label));",
      'lib/widgets/helper.dart':
          "part of 'body.dart'; Widget wrap(String label) => Center(child: Text(label));",
      'lib/unused.dart': 'not valid Dart',
    }, entrypoint: 'lib/start.dart');
    addTearDown(() => root.delete(recursive: true));
    final source = await ProjectArtifactSource.open(root);
    final manifest = await source.currentManifest();
    final bytes = await source
        .read(manifest!.digest)
        .expand((chunk) => chunk)
        .toList();
    final session = await WidgetBackend().load(
      ArtifactVerifier(
        runtime: widgetProfile,
      ).verify(manifest, Uint8List.fromList(bytes)),
    );
    expect(session.root.child?.text, 'Several files');
    expect(manifest.entrypoint.library, 'package:demo/start.dart');
    await session.dispose();
  });
  test('imports and symlinks cannot read outside the project', () async {
    for (final uri in [
      '../../outside.dart',
      'file:///etc/passwd',
      'https://example.com/a.dart',
      'package:other/a.dart',
      '../%2e/private.dart',
    ]) {
      final root = await projectFixture({
        'lib/main.dart': "import '$uri'; Widget createPreview() => Text('x');",
      });
      try {
        await expectLater(
          SourceGraph.read(root.path, 'demo', 'lib/main.dart', 'createPreview'),
          throwsA(isA<Exception>()),
        );
      } finally {
        await root.delete(recursive: true);
      }
    }
  });
  test('syntax errors report a useful location', () async {
    final root = await projectFixture({
      'lib/main.dart':
          "import 'package:flutter/widgets.dart'; Widget createPreview() => Text('x');",
      'lib/second.dart': 'unused',
    });
    addTearDown(() => root.delete(recursive: true));
    await File(
      '${root.path}/lib/main.dart',
    ).writeAsString('void createPreview( {');
    await expectLater(
      SourceGraph.read(root.path, 'demo', 'lib/main.dart', 'createPreview'),
      throwsA(
        predicate((error) => error.toString().contains('lib/main.dart:')),
      ),
    );
  });
  test('async startup and conditional imports fail with an explanation', () async {
    for (final source in [
      "part 'helper.dart'; void createPreview() {}",
      "import 'package:flutter/widgets.dart'; Future<Widget> createPreview() async => Text('x');",
      "import 'a.dart' if (dart.library.io) 'b.dart'; void createPreview() {}",
    ]) {
      final root = await projectFixture({'lib/main.dart': source});
      try {
        await expectLater(
          SourceGraph.read(root.path, 'demo', 'lib/main.dart', 'createPreview'),
          throwsA(
            predicate((error) => error.toString().contains('lib/main.dart:')),
          ),
        );
      } finally {
        await root.delete(recursive: true);
      }
    }
  });
}
