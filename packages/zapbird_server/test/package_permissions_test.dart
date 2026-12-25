import 'dart:io';
import 'dart:typed_data';

import 'package:test/test.dart';
import 'package:zapbird_runtime/zapbird_runtime.dart';
import 'package:zapbird_server/src/project/source_graph.dart';
import 'package:zapbird_server/zapbird_server.dart';

import 'support/package_fixture.dart';

void main() {
  test('loading source packages does not grant host file access', () async {
    final root = await packageFixture(
      source:
          "import 'dart:io'; String label() => File('pubspec.yaml').readAsStringSync();",
    );
    addTearDown(() => root.delete(recursive: true));
    final source = await ProjectArtifactSource.open(root);
    final manifest = (await source.currentManifest())!;
    final bytes = await source
        .read(manifest.digest)
        .expand((chunk) => chunk)
        .toList();
    final verified = ArtifactVerifier(
      runtime: widgetProfile,
    ).verify(manifest, Uint8List.fromList(bytes));
    await expectLater(WidgetBackend().load(verified), throwsStateError);
  });

  test('conventional hook scripts are rejected without execution', () async {
    final root = await packageFixture();
    addTearDown(() => root.delete(recursive: true));
    final hook = File('${root.path}/packages/labels/hook/build.dart');
    await hook.parent.create();
    await hook.writeAsString('invalid code that must never run');
    await expectLater(
      SourceGraph.read(root.path, 'demo', 'lib/main.dart', 'createPreview'),
      throwsA(predicate((e) => e.toString().contains('runner integration'))),
    );
  });

  test(
    'a stale package configuration cannot point at a different project',
    () async {
      final root = await packageFixture();
      addTearDown(() => root.delete(recursive: true));
      await writePackageConfig(root, {
        'demo': '../packages/labels/',
        'labels': '../packages/labels/',
      });
      await expectLater(
        SourceGraph.read(root.path, 'demo', 'lib/main.dart', 'createPreview'),
        throwsA(predicate((e) => e.toString().contains('does not match'))),
      );
    },
  );
}
