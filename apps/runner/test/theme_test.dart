import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zapbird_runner/app/appearance.dart';
import 'package:zapbird_runner/app/runner_app.dart';

void main() {
  Color? titleColor(WidgetTester tester) => tester
      .renderObject<RenderParagraph>(find.text('Zapbird'))
      .text
      .style
      ?.color;

  for (final brightness in Brightness.values) {
    testWidgets('the page title follows the ${brightness.name} theme', (
      tester,
    ) async {
      tester.platformDispatcher.platformBrightnessTestValue = brightness;
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
      await tester.pumpWidget(const RunnerApp());
      final scheme = runnerTheme(brightness).colorScheme;
      expect(titleColor(tester), scheme.onSurface);
      // Dark text on a light page and light text on a dark page.
      expect(
        ThemeData.estimateBrightnessForColor(titleColor(tester)!),
        brightness == Brightness.light ? Brightness.dark : Brightness.light,
        reason: 'the colour is the opposite of the page',
      );
    });
  }

  testWidgets('every text style carries a colour and the app typeface', (
    tester,
  ) async {
    for (final brightness in Brightness.values) {
      final theme = runnerTheme(brightness);
      final styles = {
        'headlineSmall': theme.textTheme.headlineSmall,
        'titleLarge': theme.textTheme.titleLarge,
        'titleMedium': theme.textTheme.titleMedium,
        'bodyLarge': theme.textTheme.bodyLarge,
        'bodyMedium': theme.textTheme.bodyMedium,
        'appBarTitle': theme.appBarTheme.titleTextStyle,
      };
      styles.forEach((name, style) {
        expect(style?.color, isNotNull, reason: '$name has no colour');
        expect(style?.fontFamily, 'Poppins', reason: '$name is not Poppins');
      });
    }
    expect(
      runnerTheme(Brightness.light).textTheme.bodyMedium?.color,
      isNot(Colors.white),
    );
  });

  testWidgets('the typeface is bundled and used on screen', (tester) async {
    await tester.pumpWidget(const RunnerApp());
    final style = tester
        .renderObject<RenderParagraph>(find.text('Zapbird'))
        .text
        .style;
    expect(style?.fontFamily, 'Poppins');
    expect(TextStyle(fontFamily: runnerFontFamily).fontFamily, 'Poppins');
  });
}
