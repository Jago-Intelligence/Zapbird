import 'dart:io';

import 'package:test/test.dart';
import 'package:zapbird_server/zapbird_server.dart';

import 'support/project_fixture.dart';

void main() {
  test(
    'unsupported named properties report file and line and preserve the last build',
    () async {
      final root = await projectFixture({
        'lib/main.dart':
            "import 'package:flutter/material.dart'; void main() => runApp(MaterialApp(home: Scaffold(body: Text('Good'))));",
      }, application: true);
      addTearDown(() => root.delete(recursive: true));
      final errors = <String>[];
      final source = await ProjectArtifactSource.open(
        root,
        flutterApplication: true,
        onDiagnostic: errors.add,
      );
      final first = await source.currentManifest();
      await File('${root.path}/lib/main.dart').writeAsString(
        "import 'package:flutter/material.dart'; void main() => runApp(MaterialApp(home: Scaffold(floatingActionButtonLocation: true))); ",
      );
      expect((await source.currentManifest())!.digest, first!.digest);
      expect(errors.single, contains('lib/main.dart:'));
      expect(errors.single, contains('floatingActionButtonLocation'));
      expect(source.status.error, 'compile_failed');
    },
  );
  test('prefixed calls and missing literal assets are checked too', () async {
    for (final code in [
      "import 'package:flutter/material.dart' as ui; void main() => ui.runApp(ui.Scaffold(floatingActionButtonLocation: true));",
      "import 'package:flutter/widgets.dart'; void main() => runApp(Image.asset('assets/missing.png'));",
    ]) {
      final root = await projectFixture({
        'lib/main.dart': code,
      }, application: true);
      try {
        final source = await ProjectArtifactSource.open(
          root,
          flutterApplication: true,
        );
        await expectLater(
          source.currentManifest(),
          throwsA(
            predicate((error) => error.toString().contains('lib/main.dart:')),
          ),
        );
      } finally {
        await root.delete(recursive: true);
      }
    }
  });
  test('a project class can share a binding name', () async {
    final root = await projectFixture({
      'lib/main.dart':
          "import 'package:flutter/widgets.dart'; class Scaffold { Scaffold({required bool floatingActionButtonLocation}); } void main() { Scaffold(floatingActionButtonLocation: true); runApp(Text('Local class')); }",
    }, application: true);
    addTearDown(() => root.delete(recursive: true));
    final source = await ProjectArtifactSource.open(
      root,
      flutterApplication: true,
    );
    expect(await source.currentManifest(), isNotNull);
  });
}
