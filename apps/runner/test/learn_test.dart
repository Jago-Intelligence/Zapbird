import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zapbird_runner/app/appearance.dart';
import 'package:zapbird_runner/learn/lesson_progress.dart';
import 'package:zapbird_runner/learn/lessons.dart';
import 'package:zapbird_runner/shell/learn_page.dart';
import 'package:zapbird_runner/shell/ui/sheets/glass_sheet.dart';

Future<void> pumpLearn(WidgetTester tester, {VoidCallback? onScan}) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: runnerTheme(Brightness.light),
      home: Scaffold(body: LearnPage(onScan: onScan ?? () {})),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> reveal(WidgetTester tester, Finder finder) => tester
    .scrollUntilVisible(finder, 200, scrollable: find.byType(Scrollable).last);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('the progress', () {
    test('is remembered for the next launch', () async {
      final first = LessonProgress();
      await first.load();
      await first.set('widgets', done: true);
      final second = LessonProgress();
      await second.load();
      expect(second.isDone('widgets'), isTrue);
      expect(second.count(['widgets', 'styling']), 1);
      await second.clear(['widgets']);
      final third = LessonProgress();
      await third.load();
      expect(third.isDone('widgets'), isFalse);
    });
  });

  group('the Learn page', () {
    testWidgets('lists every lesson and starts at zero', (tester) async {
      await pumpLearn(tester);
      expect(find.text('Create your first app'), findsOneWidget);
      expect(find.text('0 of ${lessons.length}'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text(lessons.last.title),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text(lessons.last.title), findsOneWidget);
    });

    testWidgets('marking a lesson complete counts it', (tester) async {
      await pumpLearn(tester);
      await tester.scrollUntilVisible(
        find.text(lessons.first.title),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      // Built is not the same as on screen: bring the whole tile into view.
      await tester.ensureVisible(find.text(lessons.first.title));
      await tester.pumpAndSettle();
      await tester.tap(find.text(lessons.first.title));
      await tester.pumpAndSettle();
      expect(find.text('Lesson 1'), findsWidgets);
      await reveal(tester, find.text('Mark complete'));
      await tester.ensureVisible(find.text('Mark complete'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mark complete'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('1 of ${lessons.length}'),
        -200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('1 of ${lessons.length}'), findsOneWidget);
    });
  });

  group('the first app playground', () {
    Future<void> open(WidgetTester tester) async {
      await tester.tap(find.text('Create your first app'));
      await tester.pumpAndSettle();
    }

    testWidgets('writes the app name into the commands', (tester) async {
      await pumpLearn(tester);
      await open(tester);
      expect(find.text('zapbird create my_app'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'shop_app');
      await tester.pumpAndSettle();
      expect(find.text('zapbird create shop_app'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Not Valid');
      await tester.pumpAndSettle();
      expect(find.text('zapbird create my_app'), findsOneWidget);
    });

    testWidgets('moves to the next step when one is done', (tester) async {
      await pumpLearn(tester);
      await open(tester);
      await reveal(tester, find.text('Show what you will see'));
      await tester.tap(find.text('Show what you will see'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Created zapbird.yaml'), findsOneWidget);
      await reveal(tester, find.text('Done'));
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(find.text('cd my_app'), findsOneWidget);
    });

    testWidgets('the scan step opens the scanner after leaving', (
      tester,
    ) async {
      var scans = 0;
      await pumpLearn(tester, onScan: () => scans++);
      await open(tester);
      await reveal(tester, find.text('Scan and approve'));
      await tester.tap(find.text('Scan and approve'));
      await tester.pumpAndSettle();
      await reveal(tester, find.text('Open the scanner'));
      await tester.tap(find.text('Open the scanner'));
      await tester.pumpAndSettle();
      expect(scans, 1);
      expect(find.text('Your first app'), findsNothing);
    });
  });

  testWidgets('a bottom sheet has the large rounded corners', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () =>
                showGlassSheet(context, builder: (_) => const Text('Inside')),
            child: const Text('Open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    final clip = tester.widget<ClipRRect>(
      find.ancestor(of: find.text('Inside'), matching: find.byType(ClipRRect)),
    );
    expect(clip.borderRadius, BorderRadius.circular(sheetRadius));
    expect(sheetRadius, greaterThanOrEqualTo(32));
  });
}
