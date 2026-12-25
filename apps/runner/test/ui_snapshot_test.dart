import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zapbird_runner/app/runner_app.dart';

void main() {
  final output = Platform.environment['ZAPBIRD_UI_OUTPUT'];
  testWidgets('render the runner reference screens', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    tester.view.padding = const FakeViewPadding(top: 47, bottom: 34);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPadding);
    await tester.runAsync(() async {
      for (final name in ['Roboto', '.SF UI Text', '.SF UI Display']) {
        final path = Platform.environment['ZAPBIRD_UI_FONT'];
        if (path != null) {
          final loader = FontLoader(name)
            ..addFont(
              File(
                path,
              ).readAsBytes().then((bytes) => bytes.buffer.asByteData()),
            );
          await loader.load();
        }
      }
      final monoPath = Platform.environment['ZAPBIRD_MONO_FONT'];
      if (monoPath != null) {
        final loader = FontLoader('monospace')
          ..addFont(
            File(
              monoPath,
            ).readAsBytes().then((bytes) => bytes.buffer.asByteData()),
          );
        await loader.load();
      }
      final iconPath = Platform.environment['ZAPBIRD_ICON_FONT'];
      if (iconPath != null) {
        final loader = FontLoader('MaterialIcons')
          ..addFont(
            File(
              iconPath,
            ).readAsBytes().then((bytes) => bytes.buffer.asByteData()),
          );
        await loader.load();
      }
    });
    final key = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(key: key, child: const RunnerApp()),
    );
    await tester.pumpAndSettle();
    Future<void> capture(String name) async {
      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      await tester.runAsync(() async {
        final image = await boundary.toImage(pixelRatio: 2);
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        await Directory(output!).create(recursive: true);
        await File(
          '$output/$name.png',
        ).writeAsBytes(data!.buffer.asUint8List());
        image.dispose();
      });
    }

    await capture('home');
    await tester.tap(find.byIcon(Icons.tune_outlined));
    await tester.pumpAndSettle();
    await capture('settings');
    await tester.tap(find.text('Dark'));
    await tester.pumpAndSettle();
    await capture('settings-dark');
    await tester.tap(find.text('Light'));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.home_outlined));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Local account'));
    await tester.pumpAndSettle();
    await capture('account');
  }, skip: output == null);
}
