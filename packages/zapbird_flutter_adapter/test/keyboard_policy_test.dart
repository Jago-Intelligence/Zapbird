import 'package:flutter_test/flutter_test.dart';
import 'package:zapbird_flutter_adapter/src/bindings/keyboard_values.dart';
import 'package:zapbird_flutter_adapter/zapbird_flutter_adapter.dart';

import 'support/application_fixture.dart';

void main() {
  test(
    'keyboard configuration values do not open other service entrypoints',
    () {
      const library = 'package:flutter/src/services/text_input.dart';
      expect(
        keyboardValueAllowed(library, 'TextInputType.emailAddress*g'),
        isTrue,
      );
      expect(
        keyboardValueAllowed(library, 'TextInputType.numberWithOptions'),
        isTrue,
      );
      for (final name in [
        'TextInput.setClient',
        'SystemChannels.textInput',
        'Clipboard.getData',
        'TextInputType.arbitrary',
      ]) {
        expect(keyboardValueAllowed(library, name), isFalse);
      }
      expect(
        keyboardValueAllowed(
          'package:flutter/src/services/platform_channel.dart',
          'TextInputType.text*g',
        ),
        isFalse,
      );
    },
  );
  test('platform channels stay blocked after enabling keyboard values', () {
    final verified = artifact(
      "import 'package:flutter/services.dart'; void main() { MethodChannel('zapbird.test'); }",
    );
    expect(
      () => ApplicationSession.load(verified),
      throwsA(
        predicate(
          (error) => error.toString().contains('Native API unavailable'),
        ),
      ),
    );
  });
}
