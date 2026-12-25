import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zapbird_flutter_adapter/zapbird_flutter_adapter.dart';

import 'support/application_fixture.dart';

void main() {
  testWidgets('Scaffold forwards layout, drawer and footer arguments', (
    tester,
  ) async {
    final session = load("""
import 'package:flutter/material.dart';
void main() => runApp(MaterialApp(home: Scaffold(
  backgroundColor: Colors.red,
  extendBody: true, extendBodyBehindAppBar: true, primary: false,
  resizeToAvoidBottomInset: false,
  drawer: Drawer(child: Text('Start drawer')),
  endDrawer: Drawer(child: Text('End drawer')),
  drawerScrimColor: Colors.blue, drawerEdgeDragWidth: 30.0,
  drawerEnableOpenDragGesture: false, endDrawerEnableOpenDragGesture: false,
  drawerBarrierDismissible: false, restorationId: 'preview',
  bottomNavigationBar: Text('Bottom bar'), bottomSheet: Text('Sheet'),
  persistentFooterButtons: [Text('Footer')],
  persistentFooterAlignment: AlignmentDirectional.centerStart,
  body: Text('Body'),
)));
""");
    await tester.pumpWidget(ApplicationHost(session: session));
    final scaffold = tester.widget<Scaffold>(find.byType(Scaffold));
    expect(scaffold.extendBody, isTrue);
    expect(scaffold.extendBodyBehindAppBar, isTrue);
    expect(scaffold.primary, isFalse);
    expect(scaffold.resizeToAvoidBottomInset, isFalse);
    expect(scaffold.backgroundColor, Colors.red);
    expect(scaffold.drawer, isA<Drawer>());
    expect(scaffold.endDrawer, isA<Drawer>());
    expect(scaffold.drawerScrimColor, Colors.blue);
    expect(scaffold.drawerEdgeDragWidth, 30);
    expect(scaffold.drawerEnableOpenDragGesture, isFalse);
    expect(scaffold.endDrawerEnableOpenDragGesture, isFalse);
    expect(scaffold.drawerBarrierDismissible, isFalse);
    expect(scaffold.restorationId, 'preview');
    expect(
      scaffold.persistentFooterAlignment,
      AlignmentDirectional.centerStart,
    );
    expect(find.text('Bottom bar'), findsOneWidget);
    expect(find.text('Footer'), findsOneWidget);
    expect(find.text('Sheet'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('omitted Scaffold arguments keep Flutter defaults', (
    tester,
  ) async {
    final session = load(
      "import 'package:flutter/material.dart'; void main() => runApp(MaterialApp(home: Scaffold(body: Text('Default'))));",
    );
    await tester.pumpWidget(ApplicationHost(session: session));
    final scaffold = tester.widget<Scaffold>(find.byType(Scaffold));
    expect(scaffold.primary, isTrue);
    expect(scaffold.extendBody, isFalse);
    expect(scaffold.extendBodyBehindAppBar, isFalse);
    expect(scaffold.drawerEnableOpenDragGesture, isTrue);
    expect(scaffold.endDrawerEnableOpenDragGesture, isTrue);
    expect(scaffold.drawerBarrierDismissible, isTrue);
    expect(scaffold.resizeToAvoidBottomInset, isNull);
    expect(scaffold.persistentFooterAlignment, AlignmentDirectional.centerEnd);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
