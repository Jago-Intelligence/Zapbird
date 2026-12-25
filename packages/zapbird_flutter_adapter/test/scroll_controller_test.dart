import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zapbird_flutter_adapter/zapbird_flutter_adapter.dart';

import 'support/application_fixture.dart';

void main() {
  testWidgets(
    'scroll controllers preserve options and accept positional jumpTo',
    (tester) async {
      final session = load(r"""
import 'package:flutter/material.dart';
void main() => runApp(const ScrollDemo());
class ScrollDemo extends StatefulWidget {
  const ScrollDemo();
  @override
  State<ScrollDemo> createState() => _ScrollDemoState();
}
class _ScrollDemoState extends State<ScrollDemo> {
  final controller = ScrollController(initialScrollOffset: 120.0, keepScrollOffset: false, debugLabel: 'preview');
  @override
  void dispose() { controller.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) => MaterialApp(home: Scaffold(body: Column(children: [
    ElevatedButton(onPressed: () { if (controller.hasClients) controller.jumpTo(1200.0); }, child: Text('Jump')),
    ElevatedButton(onPressed: () => controller.animateTo(2400.0, duration: Duration(milliseconds: 100), curve: Curves.linear), child: Text('Animate')),
    Expanded(child: ListView.builder(controller: controller, itemCount: 100, itemExtent: 60.0,
      itemBuilder: (context, index) => Text('Item $index'))),
  ])));
}
""");
      await tester.pumpWidget(ApplicationHost(session: session));
      final controller = tester
          .widget<ListView>(find.byType(ListView))
          .controller!;
      expect(controller.initialScrollOffset, 120);
      expect(controller.keepScrollOffset, isFalse);
      expect(controller.debugLabel, 'preview');
      expect(controller.offset, 120);
      await tester.tap(find.text('Jump'));
      await tester.pump();
      expect(controller.offset, 1200);
      expect(find.text('Item 20').hitTestable(), findsOneWidget);
      await tester.tap(find.text('Animate'));
      await tester.pumpAndSettle();
      expect(controller.offset, 2400);
      expect(find.text('Item 40').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      expect(() => controller.addListener(() {}), throwsFlutterError);
    },
  );
}
