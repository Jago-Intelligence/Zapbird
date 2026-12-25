import 'package:test/test.dart';
import 'package:zapbird_server/src/bytecode/dart_constraint.dart';

String pubspec(String sdk) =>
    '''
name: demo
description: "A project"
version: 1.0.0+1

environment:
  sdk: $sdk

dependencies:
  flutter:
    sdk: flutter
''';

void main() {
  test('a Dart newer than the runner\'s is lowered to it', () {
    final fix = fixDartConstraint(pubspec('^3.13.0'));
    expect(fix.changed, isTrue);
    expect(fix.from, '^3.13.0');
    expect(fix.to, '^3.11.0');
    expect(fix.text, contains('  sdk: ^3.11.0\n'));
    // The sdk under flutter: is not touched.
    expect(fix.text, contains('  flutter:\n    sdk: flutter'));
  });

  test('ranges and quotes are understood', () {
    for (final sdk in ['">=3.13.0 <4.0.0"', "'>=3.12.1 <4.0.0'", '^3.12.0']) {
      expect(dartTooNew(pubspec(sdk)), isTrue, reason: sdk);
    }
    final fix = fixDartConstraint(pubspec('">=3.13.0 <4.0.0"'));
    expect(fix.text, contains('sdk: "^3.11.0"'));
  });

  test('a Dart the runner understands is left alone', () {
    for (final sdk in [
      '^3.11.0',
      '^3.8.1',
      '^3.0.0',
      '">=3.11.5 <4.0.0"',
      'any',
    ]) {
      expect(dartTooNew(pubspec(sdk)), isFalse, reason: sdk);
      expect(fixDartConstraint(pubspec(sdk)).changed, isFalse, reason: sdk);
    }
  });

  test('a comment on the line survives', () {
    final fix = fixDartConstraint(pubspec('^3.14.0 # newest'));
    expect(fix.text, contains('sdk: ^3.11.0 # newest'));
  });

  test('a pubspec with no environment is left alone', () {
    expect(fixDartConstraint('name: demo\n').changed, isFalse);
    expect(dartLowerBound('name: demo\n'), isNull);
  });

  test('a pubspec with Windows line endings is fixed and keeps them', () {
    final crlf = pubspec('^3.13.7').replaceAll('\n', '\r\n');
    final fix = fixDartConstraint(crlf);
    expect(fix.changed, isTrue);
    expect(fix.text, contains('sdk: ^3.11.0\r\n'));
    expect(fix.text, isNot(contains('3.13')));
    expect(fix.text!.replaceAll('\r\n', ''), isNot(contains('\n')));
    expect(
      fixDartConstraint(pubspec('^3.13.7 # x').replaceAll('\n', '\r\n')).text,
      contains('sdk: ^3.11.0 # x\r\n'),
    );
  });
}
