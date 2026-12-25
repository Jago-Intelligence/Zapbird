import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zapbird_flutter_adapter/zapbird_flutter_adapter.dart';

import 'support/application_fixture.dart';

void main() {
  testWidgets(
    'directional alignment constructors and constants reach native layout',
    (tester) async {
      for (final value in [
        'AlignmentDirectional(0.5, -0.5)',
        'AlignmentDirectional.bottomEnd',
      ]) {
        final session = load(
          "import 'package:flutter/material.dart'; void main() => runApp(MaterialApp(home: Align(alignment: $value, child: Text('Aligned'))));",
        );
        await tester.pumpWidget(ApplicationHost(session: session));
        final align = tester
            .widgetList<Align>(find.byType(Align))
            .singleWhere(
              (widget) =>
                  widget.child is Text &&
                  (widget.child as Text).data == 'Aligned',
            );
        expect(
          align.alignment,
          value.contains('bottomEnd')
              ? AlignmentDirectional.bottomEnd
              : const AlignmentDirectional(0.5, -0.5),
        );
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      }
    },
  );
  testWidgets('alignment types work in fitting and fractional layouts', (
    tester,
  ) async {
    for (final type in ['FittedBox', 'FractionallySizedBox']) {
      final session = load(
        "import 'package:flutter/material.dart'; void main() => runApp(MaterialApp(home: SizedBox(width: 100, height: 100, child: $type(alignment: AlignmentDirectional.topStart, child: Text('Fit')))));",
      );
      await tester.pumpWidget(ApplicationHost(session: session));
      if (type == 'FittedBox') {
        expect(
          tester.widget<FittedBox>(find.byType(FittedBox)).alignment,
          AlignmentDirectional.topStart,
        );
      } else {
        expect(
          tester
              .widget<FractionallySizedBox>(find.byType(FractionallySizedBox))
              .alignment,
          AlignmentDirectional.topStart,
        );
      }
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('Align keeps its optional default and directional getters work', (
    tester,
  ) async {
    final session = load(
      "import 'package:flutter/material.dart'; void main() { final value = AlignmentDirectional(0.5, -0.5); runApp(MaterialApp(home: Align(child: Text(value.start.toString() + ',' + value.y.toString())))); }",
    );
    await tester.pumpWidget(ApplicationHost(session: session));
    expect(find.text('0.5,-0.5'), findsOneWidget);
    final align = tester
        .widgetList<Align>(find.byType(Align))
        .singleWhere((widget) => widget.child is Text);
    expect(align.alignment, Alignment.center);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
