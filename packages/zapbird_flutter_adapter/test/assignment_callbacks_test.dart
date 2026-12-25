import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zapbird_flutter_adapter/zapbird_flutter_adapter.dart';

import 'support/application_fixture.dart';

const _source = '''
import 'package:flutter/material.dart';
void main() => runApp(const Probe());
class Probe extends StatefulWidget {
  const Probe();
  @override
  State<Probe> createState() => _ProbeState();
}
class _ProbeState extends State<Probe> {
  bool touched = false;
  int taps = 0;
  String label = 'none';
  @override
  Widget build(BuildContext context) => MaterialApp(home: Scaffold(body: Column(children: [
    TextField(onTap: () => setState(() => touched = true)),
    ElevatedButton(onPressed: () => setState(() => taps += 1), child: Text('Count')),
    ElevatedButton(onPressed: () => setState(() => label = 'set'), child: Text('Label')),
    Text('Touched: \$touched'), Text('Taps: \$taps'), Text('Label: \$label'),
  ])));
}
''';

void main() {
  testWidgets('state assignments can be written as arrow callbacks', (
    tester,
  ) async {
    await tester.pumpWidget(ApplicationHost(session: load(_source)));
    await tester.tap(find.byType(TextField));
    await tester.pump();
    expect(find.text('Touched: true'), findsOneWidget);
    await tester.tap(find.text('Count'));
    await tester.tap(find.text('Count'));
    await tester.tap(find.text('Label'));
    await tester.pump();
    expect(find.text('Taps: 2'), findsOneWidget);
    expect(find.text('Label: set'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
