import 'package:test/test.dart';
import 'package:zapbird_runtime/zapbird_runtime.dart';
import 'package:zapbird_server/zapbird_server.dart';

import 'support/project_fixture.dart';

void main() {
  test(
    'plain Dart server compiles main using bundled verified bindings',
    () async {
      final root = await projectFixture({
        'lib/main.dart':
            "import 'package:flutter/material.dart'; "
            "void main() => runApp(const MaterialApp(home: Text('fixture')));",
      }, application: true);
      addTearDown(() => root.delete(recursive: true));
      final source = await ProjectArtifactSource.open(
        root,
        flutterApplication: true,
      );
      final manifest = await source.currentManifest();
      expect(manifest!.runtime.matches(applicationProfile), isTrue);
      expect(manifest.entrypoint.function, 'main');
      expect(manifest.capabilities, ['flutter.ui']);
      expect(manifest.size, greaterThan(0));
    },
  );
  test(
    'application mode is explicit and capability mismatches are rejected',
    () async {
      expect(ServerOptions.parse([]).flutterApplication, isFalse);
      expect(
        ServerOptions.parse(['--runtime', 'flutter']).flutterApplication,
        isTrue,
      );
      expect(
        () => ServerOptions.parse(['--runtime', 'unknown']),
        throwsArgumentError,
      );
      // An application project, opened as a widget preview.
      final application = await projectFixture({
        'lib/main.dart': 'void main() {}',
      }, application: true);
      addTearDown(() => application.delete(recursive: true));
      await expectLater(
        ProjectArtifactSource.open(application),
        throwsStateError,
      );
      // A widget preview project, opened as an application.
      final widgets = await projectFixture({'lib/main.dart': 'void main() {}'});
      addTearDown(() => widgets.delete(recursive: true));
      await expectLater(
        ProjectArtifactSource.open(widgets, flutterApplication: true),
        throwsStateError,
      );
    },
  );
}
