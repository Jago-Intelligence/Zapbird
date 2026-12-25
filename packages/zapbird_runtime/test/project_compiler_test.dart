import 'package:test/test.dart';
import 'package:zapbird_runtime/zapbird_runtime.dart';

void main() {
  const main =
      "import 'package:flutter/widgets.dart'; Widget createPreview() => Text('x');";
  test('dependencies cannot replace the root or runner packages', () {
    for (final name in ['demo', 'flutter', 'dart_eval', 'flutter_eval']) {
      expect(
        () => compileProject(
          {'main.dart': main},
          'demo',
          dependencies: {
            name: {'source.dart': 'void helper() {}'},
          },
        ),
        throwsArgumentError,
      );
    }
  });
  test('dependency paths and combined source counts are bounded', () {
    expect(
      () => compileProject(
        {'main.dart': main},
        'demo',
        dependencies: {
          'helper': {'../escape.dart': 'void helper() {}'},
        },
      ),
      throwsArgumentError,
    );
    expect(
      () => compileProject(
        {'main.dart': main},
        'demo',
        dependencies: {
          'helper': {
            for (var i = 0; i < 64; i++) '$i.dart': 'void helper() {}',
          },
        },
      ),
      throwsArgumentError,
    );
    expect(
      () => compileProject(
        {'main.dart': main},
        'demo',
        dependencies: {
          for (var i = 0; i < 16; i++)
            'package_$i': {'main.dart': 'void helper() {}'},
        },
      ),
      throwsArgumentError,
    );
  });
}
