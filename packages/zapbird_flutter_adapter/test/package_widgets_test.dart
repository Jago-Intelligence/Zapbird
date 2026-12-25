import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zapbird_flutter_adapter/zapbird_flutter_adapter.dart';

import 'support/application_fixture.dart';

void main() {
  testWidgets('a source package can provide a reusable Flutter widget', (
    tester,
  ) async {
    final verified = artifact(
      """
import 'package:flutter/material.dart';
import 'package:cards/cards.dart';
void main() => runApp(MaterialApp(home: Scaffold(body: PackageCard(title: 'Package widget'))));
""",
      dependencies: {
        'cards': {
          'cards.dart': """
import 'package:flutter/material.dart';
class PackageCard extends StatelessWidget {
  const PackageCard({required this.title});
  final String title;
  @override
  Widget build(BuildContext context) => Container(
    color: Colors.blue, padding: EdgeInsets.all(12), child: Text(title),
  );
}
""",
        },
      },
    );
    final session = ApplicationSession.load(verified);
    await tester.pumpWidget(ApplicationHost(session: session));
    expect(find.text('Package widget'), findsOneWidget);
    final card = tester
        .widgetList<Container>(find.byType(Container))
        .singleWhere(
          (widget) =>
              widget.child is Text &&
              (widget.child as Text).data == 'Package widget',
        );
    expect(card.color, Colors.blue);
    expect(card.padding, const EdgeInsets.all(12));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
