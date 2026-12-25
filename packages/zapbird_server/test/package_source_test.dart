import 'dart:io';
import 'dart:typed_data';

import 'package:test/test.dart';
import 'package:zapbird_runtime/zapbird_runtime.dart';
import 'package:zapbird_server/src/project/source_graph.dart';
import 'package:zapbird_server/zapbird_server.dart';

import 'support/package_fixture.dart';

void main() {
  test(
    'resolved package sources execute and edits publish a new artifact',
    () async {
      final root = await packageFixture();
      addTearDown(() => root.delete(recursive: true));
      final source = await ProjectArtifactSource.open(root);
      final first = (await source.currentManifest())!;
      final bytes = await source
          .read(first.digest)
          .expand((chunk) => chunk)
          .toList();
      final session = await WidgetBackend().load(
        ArtifactVerifier(
          runtime: widgetProfile,
        ).verify(first, Uint8List.fromList(bytes)),
      );
      expect(session.root.text, 'Package label');
      await session.dispose();
      await File(
        '${root.path}/packages/labels/lib/labels.dart',
      ).writeAsString("String label() => 'Changed';");
      expect((await source.currentManifest())!.digest, isNot(first.digest));
      await File(
        '${root.path}/packages/labels/lib/labels.dart',
      ).writeAsString('invalid syntax {');
      final last = source.status.digest;
      expect((await source.currentManifest())!.digest, last);
      expect(source.status.error, 'compile_failed');
    },
  );

  test('transitive dependencies and package exports are followed', () async {
    final root = await packageFixture(
      metadata: 'dependencies:\n  words: any\n',
      source: "export 'src/label.dart';",
    );
    addTearDown(() => root.delete(recursive: true));
    await Directory('${root.path}/packages/labels/lib/src').create();
    await File('${root.path}/packages/labels/lib/src/label.dart').writeAsString(
      "import 'package:words/words.dart'; String label() => word();",
    );
    await Directory('${root.path}/packages/words/lib').create(recursive: true);
    await File(
      '${root.path}/packages/words/pubspec.yaml',
    ).writeAsString('name: words\nversion: 1.0.0\n');
    await File(
      '${root.path}/packages/words/lib/words.dart',
    ).writeAsString("String word() => 'Transitive';");
    await writePackageConfig(root, {
      'demo': '../',
      'labels': '../packages/labels/',
      'words': '../packages/words/',
    });
    final graph = await SourceGraph.read(
      root.path,
      'demo',
      'lib/main.dart',
      'createPreview',
    );
    expect(graph.packages.keys, containsAll(['demo', 'labels', 'words']));
    final bytes = compileProject(
      graph.sources,
      'demo',
      dependencies: graph.dependencies,
    );
    expect(bytes, isNotEmpty);
  });

  test(
    'undeclared and unresolved imports fail with an actionable error',
    () async {
      final root = await packageFixture();
      addTearDown(() => root.delete(recursive: true));
      await File('${root.path}/pubspec.yaml').writeAsString('name: demo\n');
      await expectLater(
        SourceGraph.read(root.path, 'demo', 'lib/main.dart', 'createPreview'),
        throwsA(predicate((e) => e.toString().contains('Declare labels'))),
      );
      await File(
        '${root.path}/pubspec.yaml',
      ).writeAsString('name: demo\ndependencies:\n  labels: any\n');
      await writePackageConfig(root, {'demo': '../'});
      await expectLater(
        SourceGraph.read(root.path, 'demo', 'lib/main.dart', 'createPreview'),
        throwsA(predicate((e) => e.toString().contains('unresolved'))),
      );
    },
  );

  test(
    'native plugins, hooks and package assets require runner integration',
    () async {
      for (final metadata in [
        'flutter:\n  plugin:\n    platforms: {}\n',
        'hooks:\n  build: tool/build.dart\n',
        'flutter:\n  assets: [assets/logo.png]\n',
      ]) {
        final root = await packageFixture(metadata: metadata);
        try {
          await expectLater(
            SourceGraph.read(
              root.path,
              'demo',
              'lib/main.dart',
              'createPreview',
            ),
            throwsA(
              predicate((e) => e.toString().contains('runner integration')),
            ),
          );
        } finally {
          await root.delete(recursive: true);
        }
      }
    },
  );

  test(
    'dependency symlinks cannot read outside lib or into another package',
    () async {
      final root = await packageFixture();
      addTearDown(() => root.delete(recursive: true));
      final file = File('${root.path}/packages/labels/lib/labels.dart');
      await file.delete();
      await File(
        '${root.path}/packages/labels/private.dart',
      ).writeAsString("String label() => 'Private';");
      await Link(file.path).create('../private.dart');
      await expectLater(
        SourceGraph.read(root.path, 'demo', 'lib/main.dart', 'createPreview'),
        throwsA(predicate((e) => e.toString().contains('outside'))),
      );
    },
    // Relative links behave differently on Windows, where creating one also
    // needs Developer Mode; the check itself is the same code on every system.
    skip: Platform.isWindows ? 'relative symbolic links' : null,
  );
}
