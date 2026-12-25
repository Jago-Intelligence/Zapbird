import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zapbird_flutter_adapter/zapbird_flutter_adapter.dart';

import 'support/application_fixture.dart';

void main() {
  testWidgets('lazy list builders scroll to items outside the first viewport', (
    tester,
  ) async {
    final session = load(r"""
import 'package:flutter/material.dart';
void main() => runApp(MaterialApp(home: Scaffold(body: ListView.builder(
  itemCount: 100, itemExtent: 60.0, padding: EdgeInsets.zero,
  physics: ClampingScrollPhysics(),
  itemBuilder: (context, index) => Text('Row $index'),
))));
""");
    await tester.pumpWidget(ApplicationHost(session: session));
    expect(find.text('Row 0'), findsOneWidget);
    expect(find.text('Row 80'), findsNothing);
    await tester.scrollUntilVisible(
      find.text('Row 40'),
      500,
      scrollable: find.byType(Scrollable),
    );
    expect(find.text('Row 40').hitTestable(), findsOneWidget);
    expect(
      tester.widget<ListView>(find.byType(ListView)).physics,
      isA<ClampingScrollPhysics>(),
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'horizontal separated lists invoke both builders while scrolling',
    (tester) async {
      final session = load(r"""
import 'package:flutter/material.dart';
void main() => runApp(MaterialApp(home: Scaffold(body: SizedBox(height: 100, child: ListView.separated(
  scrollDirection: Axis.horizontal, itemCount: 50, padding: EdgeInsets.zero,
  itemBuilder: (context, index) => SizedBox(width: 140, child: Text('Entry $index')),
  separatorBuilder: (context, index) => SizedBox(width: 40, child: Text('Gap $index')),
)))));
""");
      await tester.pumpWidget(ApplicationHost(session: session));
      expect(find.text('Entry 0'), findsOneWidget);
      expect(find.text('Gap 0'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Entry 20'),
        550,
        scrollable: find.byType(Scrollable),
      );
      expect(find.text('Entry 20').hitTestable(), findsOneWidget);
      expect(
        tester.widget<ListView>(find.byType(ListView)).scrollDirection,
        Axis.horizontal,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'single child scroll views forward options and reach the bottom',
    (tester) async {
      final session = load(r"""
import 'package:flutter/material.dart';
void main() => runApp(MaterialApp(home: Scaffold(body: SingleChildScrollView(
  padding: EdgeInsets.all(12), physics: BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
  keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
  child: Column(children: [Text('Top'), SizedBox(height: 1600), Text('Bottom')]),
))));
""");
      await tester.pumpWidget(ApplicationHost(session: session));
      expect(find.text('Top').hitTestable(), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Bottom'),
        500,
        scrollable: find.byType(Scrollable),
      );
      expect(find.text('Bottom').hitTestable(), findsOneWidget);
      final scroll = tester.widget<SingleChildScrollView>(
        find.byType(SingleChildScrollView),
      );
      expect(scroll.padding, const EdgeInsets.all(12));
      expect(scroll.physics, isA<BouncingScrollPhysics>());
      expect(scroll.physics?.parent, isA<AlwaysScrollableScrollPhysics>());
      expect(
        scroll.keyboardDismissBehavior,
        ScrollViewKeyboardDismissBehavior.onDrag,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('empty lists use Flutter defaults', (tester) async {
    final session = load(
      "import 'package:flutter/material.dart'; void main() => runApp(MaterialApp(home: Scaffold(body: ListView())));",
    );
    await tester.pumpWidget(ApplicationHost(session: session));
    final list = tester.widget<ListView>(find.byType(ListView));
    expect(list.scrollDirection, Axis.vertical);
    expect(list.reverse, isFalse);
    expect(list.shrinkWrap, isFalse);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets('never-scrollable physics prevents drag movement', (
    tester,
  ) async {
    final session = load(r"""
import 'package:flutter/material.dart';
void main() => runApp(MaterialApp(home: Scaffold(body: ListView.builder(
  itemCount: 100, itemExtent: 60.0, physics: NeverScrollableScrollPhysics(),
  itemBuilder: (context, index) => Text('Fixed $index'),
))));
""");
    await tester.pumpWidget(ApplicationHost(session: session));
    await tester.drag(find.byType(ListView), const Offset(0, -500));
    await tester.pumpAndSettle();
    expect(
      tester.state<ScrollableState>(find.byType(Scrollable)).position.pixels,
      0,
    );
    expect(find.text('Fixed 0').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets('nullable builders stop cleanly without a forced Widget cast', (
    tester,
  ) async {
    for (final kind in ['builder', 'separated']) {
      final options = kind == 'builder'
          ? 'itemCount: null,'
          : "itemCount: 10, separatorBuilder: (context, index) => Text('Gap'),";
      final session = load(
        "import 'package:flutter/material.dart'; void main() => runApp(MaterialApp(home: Scaffold(body: ListView.$kind($options itemBuilder: (context, index) { if (index >= 2) return null; return SizedBox(height: 60, child: Text('Short ' + index.toString())); }))));",
      );
      await tester.pumpWidget(ApplicationHost(session: session));
      expect(find.text('Short 0'), findsOneWidget);
      expect(find.text('Short 1'), findsOneWidget);
      expect(find.text('Short 2'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    }
  });
}
