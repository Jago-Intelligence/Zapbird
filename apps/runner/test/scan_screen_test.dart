import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zapbird_runner/app/appearance.dart';
import 'package:zapbird_runner/connection/scan/scan_controls.dart';
import 'package:zapbird_runner/connection/scan/scan_frame.dart';
import 'package:zapbird_runner/connection/scan/scan_hint.dart';
import 'package:zapbird_runner/connection/scan/scan_unavailable.dart';
import 'package:zapbird_runner/connection/scan/scanner_overlay.dart';
import 'package:zapbird_runner/connection/scan_screen.dart';

Widget themed(Widget child, Brightness brightness) => MaterialApp(
  theme: runnerTheme(brightness),
  home: Scaffold(body: child),
);

void main() {
  group('the scan window', () {
    test('is square, inside the screen and above the middle', () {
      for (final size in const [
        Size(320, 568),
        Size(390, 844),
        Size(430, 932),
        Size(844, 390),
        Size(1024, 768),
        Size(150, 150),
      ]) {
        final window = ScanFrame.windowFor(size);
        expect(window.width, closeTo(window.height, .001), reason: "$size");
        expect(window.left, greaterThanOrEqualTo(0), reason: '$size');
        expect(window.right, lessThanOrEqualTo(size.width), reason: '$size');
        expect(window.top, greaterThanOrEqualTo(0), reason: '$size');
        expect(window.bottom, lessThanOrEqualTo(size.height), reason: '$size');
        expect(window.center.dx, closeTo(size.width / 2, .01), reason: '$size');
        expect(
          window.center.dy,
          lessThanOrEqualTo(size.height / 2),
          reason: "$size",
        );
      }
    });

    test('grows with the screen up to a limit', () {
      final small = ScanFrame.windowFor(const Size(320, 568)).width;
      final large = ScanFrame.windowFor(const Size(430, 932)).width;
      final huge = ScanFrame.windowFor(const Size(1200, 900)).width;
      expect(small, lessThan(large));
      expect(huge, ScanFrame.maxSide);
    });
  });

  testWidgets('the overlay paints around the window without errors', (
    tester,
  ) async {
    const window = Rect.fromLTWH(60, 120, 270, 270);
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: ScannerOverlay(window: window)),
      ),
    );
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byType(CustomPaint), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  test('the overlay repaints only when something moved', () {
    const window = Rect.fromLTWH(0, 0, 10, 10);
    const painter = ScannerOverlayPainter(window: window, progress: .2);
    expect(
      painter.shouldRepaint(
        const ScannerOverlayPainter(window: window, progress: .2),
      ),
      isFalse,
    );
    expect(
      painter.shouldRepaint(
        const ScannerOverlayPainter(window: window, progress: .3),
      ),
      isTrue,
    );
    expect(
      painter.shouldRepaint(
        const ScannerOverlayPainter(
          window: Rect.fromLTWH(1, 0, 10, 10),
          progress: .2,
        ),
      ),
      isTrue,
    );
  });

  testWidgets('the sweep stops when animations are reduced', (tester) async {
    await tester.pumpWidget(
      const MediaQuery(
        data: MediaQueryData(disableAnimations: true),
        child: MaterialApp(
          home: Scaffold(
            body: ScannerOverlay(window: Rect.fromLTWH(0, 0, 200, 200)),
          ),
        ),
      ),
    );
    // Nothing is scheduled, so settling finishes at once.
    await tester.pumpAndSettle(const Duration(milliseconds: 50));
  });

  for (final brightness in Brightness.values) {
    testWidgets('the hint reads well in the ${brightness.name} theme', (
      tester,
    ) async {
      await tester.pumpWidget(
        themed(const Center(child: ScanHint()), brightness),
      );
      expect(find.text('Scan the QR code'), findsOneWidget);
      expect(find.textContaining('zapbird start'), findsOneWidget);
      final title = tester.renderObject<RenderParagraph>(
        find.text('Scan the QR code'),
      );
      expect(
        title.text.style?.color,
        runnerTheme(brightness).colorScheme.onSurface,
      );
    });
  }

  testWidgets('the hint shows what went wrong', (tester) async {
    await tester.pumpWidget(
      themed(
        const Center(
          child: ScanHint(error: 'This is not a valid Zapbird pairing QR.'),
        ),
        Brightness.light,
      ),
    );
    expect(find.text('Not a Zapbird code'), findsOneWidget);
    expect(
      find.text('This is not a valid Zapbird pairing QR.'),
      findsOneWidget,
    );
  });

  testWidgets('round buttons are tappable and labelled', (tester) async {
    var taps = 0;
    await tester.pumpWidget(
      themed(
        Center(
          child: ScanRoundButton(
            icon: Icons.close_rounded,
            label: 'Close scanner',
            onPressed: () => taps++,
          ),
        ),
        Brightness.dark,
      ),
    );
    await tester.tap(find.byTooltip('Close scanner'));
    expect(taps, 1);
    expect(find.bySemanticsLabel('Close scanner'), findsOneWidget);
  });

  testWidgets('the camera error view follows the theme', (tester) async {
    await tester.pumpWidget(
      themed(
        const ScanUnavailable(reason: 'Allow camera access.'),
        Brightness.light,
      ),
    );
    expect(find.text('Camera unavailable'), findsOneWidget);
    expect(find.text('Allow camera access.'), findsOneWidget);
  });

  testWidgets('the screen builds with its controls and hint', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: runnerTheme(Brightness.light),
        home: const ScanScreen(),
      ),
    );
    await tester.pump();
    expect(find.byTooltip('Close scanner'), findsOneWidget);
    expect(find.text('Scan the QR code'), findsOneWidget);
    expect(find.byType(ScannerOverlay), findsOneWidget);
  });
}
