import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zapbird_flutter_adapter/zapbird_flutter_adapter.dart';

import 'support/application_fixture.dart';

void main() {
  testWidgets(
    'password, read-only and decoration options reach the native field',
    (tester) async {
      final session = load("""
import 'package:flutter/material.dart';
void main() => runApp(MaterialApp(home: Scaffold(body: TextField(
  obscureText: true, obscuringCharacter: '*', readOnly: true, enabled: false,
  autocorrect: false, enableSuggestions: false, enableInteractiveSelection: false,
  cursorWidth: 3.0, cursorHeight: 18.0, cursorColor: Colors.red, textAlign: TextAlign.end,
  keyboardType: TextInputType.visiblePassword, textInputAction: TextInputAction.done,
  decoration: InputDecoration(labelText: 'Password', hintText: 'Enter password', errorText: 'Try again',
    filled: true, fillColor: Colors.blue, contentPadding: EdgeInsets.all(16),
    border: UnderlineInputBorder(), focusedBorder: OutlineInputBorder(
      borderSide: BorderSide(color: Colors.red, width: 2.0), borderRadius: BorderRadius.circular(8),
    ),
  ),
))));
""");
      await tester.pumpWidget(ApplicationHost(session: session));
      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.obscureText, isTrue);
      expect(field.obscuringCharacter, '*');
      expect(field.readOnly, isTrue);
      expect(field.enabled, isFalse);
      expect(field.autocorrect, isFalse);
      expect(field.enableSuggestions, isFalse);
      expect(field.enableInteractiveSelection, isFalse);
      expect(field.cursorWidth, 3);
      expect(field.cursorHeight, 18);
      expect(field.cursorColor, Colors.red);
      expect(field.textAlign, TextAlign.end);
      expect(field.keyboardType, TextInputType.visiblePassword);
      expect(field.decoration?.labelText, 'Password');
      expect(field.decoration?.hintText, 'Enter password');
      expect(field.decoration?.errorText, 'Try again');
      expect(field.decoration?.filled, isTrue);
      expect(field.decoration?.fillColor, Colors.blue);
      expect(field.decoration?.contentPadding, const EdgeInsets.all(16));
      expect(field.decoration?.border, isA<UnderlineInputBorder>());
      final border = field.decoration!.focusedBorder! as OutlineInputBorder;
      expect(border.borderRadius, BorderRadius.circular(8));
      expect(border.borderSide, const BorderSide(color: Colors.red, width: 2));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'numeric keyboard values, borderless fields and default options work',
    (tester) async {
      final session = load(
        "import 'package:flutter/material.dart'; void main() => runApp(MaterialApp(home: Scaffold(body: TextField(keyboardType: TextInputType.numberWithOptions(signed: true, decimal: true), decoration: InputDecoration(border: InputBorder.none)))));",
      );
      await tester.pumpWidget(ApplicationHost(session: session));
      final field = tester.widget<TextField>(find.byType(TextField));
      expect(
        field.keyboardType,
        const TextInputType.numberWithOptions(signed: true, decimal: true),
      );
      expect(field.decoration?.border, InputBorder.none);
      expect(field.maxLines, 1);
      expect(field.autocorrect, isTrue);
      expect(field.readOnly, isFalse);
      expect(field.autofocus, isFalse);
      expect(field.obscureText, isFalse);
      expect(field.cursorWidth, 2);
      expect(field.scrollPadding, const EdgeInsets.all(20));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
