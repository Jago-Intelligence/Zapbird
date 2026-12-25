import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zapbird_runner/connection/preview_controller.dart';
import 'package:zapbird_runner/history/recent_project_store.dart';
import 'package:zapbird_runner/shell/home_page.dart';

void main() {
  late _Store store;
  late PreviewController controller;
  setUp(() async {
    store = _Store()..projects = ['counter_preview'];
  });
  tearDown(() => controller.dispose());
  testWidgets(
    'a restored disconnected project stays visible and requests a fresh scan',
    (tester) async {
      controller = PreviewController(recentStore: store);
      await controller.loadRecentProjects();
      var scans = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: HomePage(
              controller: controller,
              onScan: () => scans++,
              onOpen: () =>
                  fail('Disconnected history must not open a stale session'),
            ),
          ),
        ),
      );
      await controller.disconnect();
      await tester.pumpAndSettle();
      expect(find.text('counter_preview'), findsOneWidget);
      expect(find.text('Disconnected · scan a fresh QR'), findsOneWidget);
      await tester.ensureVisible(find.text('counter_preview'));
      await tester.tap(find.text('counter_preview'));
      expect(scans, 1);
    },
  );
  testWidgets('Clear removes the visible and persisted recent list', (
    tester,
  ) async {
    controller = PreviewController(recentStore: store);
    await controller.loadRecentProjects();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListenableBuilder(
            listenable: controller,
            builder: (_, _) =>
                HomePage(controller: controller, onScan: () {}, onOpen: () {}),
          ),
        ),
      ),
    );
    await tester.ensureVisible(find.text('CLEAR'));
    await tester.tap(find.text('CLEAR'));
    await tester.pumpAndSettle();
    expect(find.text('counter_preview'), findsNothing);
    expect(store.projects, isEmpty);
    expect(find.text('Projects you pair with appear here.'), findsOneWidget);
  });
  testWidgets(
    'active history opens the preview and offers switching separately',
    (tester) async {
      controller = _ActiveController(store)..projectName = 'counter_preview';
      await controller.loadRecentProjects();
      var opens = 0, scans = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: HomePage(
              controller: controller,
              onScan: () => scans++,
              onOpen: () => opens++,
            ),
          ),
        ),
      );
      expect(find.text('Active · open preview'), findsOneWidget);
      await tester.ensureVisible(find.text('Active · open preview'));
      await tester.tap(find.text('Active · open preview'));
      expect(opens, 1);
      await tester.ensureVisible(find.text('Open another project'));
      await tester.tap(find.text('Open another project'));
      expect(scans, 1);
    },
  );
}

class _Store extends RecentProjectStore {
  List<String> projects = [];
  @override
  Future<List<String>> load() async => List.of(projects);
  @override
  Future<bool> save(List<String> value) async {
    projects = List.of(value);
    return true;
  }
}

class _ActiveController extends PreviewController {
  _ActiveController(RecentProjectStore store) : super(recentStore: store);
  @override
  bool get connected => true;
  @override
  bool get hasPreview => true;
}
