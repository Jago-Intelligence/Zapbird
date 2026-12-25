import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zapbird_flutter_adapter/zapbird_flutter_adapter.dart';
import 'package:zapbird_runtime/zapbird_runtime.dart';
import 'package:zapbird_server/zapbird_server.dart';

void main() {
  testWidgets('counter showcase compiles and its controls respond', (
    tester,
  ) async {
    final session = await tester.runAsync(() async {
      final root = await Directory.systemTemp.createTemp('zapbird_showcase_');
      addTearDown(() => root.delete(recursive: true));
      await Directory('${root.path}/lib').create();
      await File('${root.path}/app.json').writeAsString(
        '{"schemaVersion":1,"name":"showcase","entrypoint":"lib/main.dart",'
        '"capabilities":["flutter.ui"]}',
      );
      await File(
        'test/fixtures/showcase.dart.txt',
      ).copy('${root.path}/lib/main.dart');
      final source = await ProjectArtifactSource.open(
        root,
        flutterApplication: true,
        compilerBindings: File(
          '../zapbird_runtime/lib/src/application/bindings.json',
        ),
      );
      final manifest = (await source.currentManifest())!;
      final bytes = await source
          .read(manifest.digest)
          .expand((chunk) => chunk)
          .toList();
      return ApplicationSession.load(
        ArtifactVerifier(
          runtime: applicationProfile,
          capabilities: applicationCapabilities,
        ).verify(manifest, Uint8List.fromList(bytes)),
      );
    });
    await tester.pumpWidget(ApplicationHost(session: session!));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump();
    expect(find.text('Interpreter showcase'), findsOneWidget);
    await tester.tap(find.text('Increment'));
    await tester.pump();
    expect(find.text('Count: 1'), findsOneWidget);
    await tester.tap(find.text('Reset counter'));
    await tester.pump();
    expect(find.text('Count: 0'), findsOneWidget);
    final message = find.byType(TextField).first;
    await tester.ensureVisible(message);
    await tester.enterText(message, 'Test message');
    await tester.pump();
    expect(find.text('Typed: Test message'), findsOneWidget);
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pump();
    expect(find.text('Submitted: Test message'), findsOneWidget);
    await tester.ensureVisible(find.text('Jump down'));
    await tester.tap(find.text('Jump down'));
    await tester.pump();
    final list = tester
        .widgetList<ListView>(find.byType(ListView))
        .singleWhere((widget) => widget.controller != null);
    expect(list.controller!.offset, 600);
    await tester.tap(find.text('Animate to top'));
    await tester.pumpAndSettle();
    expect(list.controller!.offset, 0);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
