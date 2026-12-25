import 'package:test/test.dart';
import 'package:zapbird_server/src/bytecode/pubspec_fix.dart';

const base = '''name: demo
description: A demo # keep
environment:
  sdk: ^3.11.0

dependencies:
  flutter:
    sdk: flutter
  provider: ^6.0.0 # state
  get: "4.6.0"
  local:
    path: ../local

dev_dependencies:
  flutter_test:
    sdk: flutter

flutter:
  uses-material-design: true
''';

void main() {
  test('a direct dependency gets the exact version and keeps its comment', () {
    final fix = pinPackages(base, {'provider': '6.1.5+1', 'get': '4.7.3'});
    expect(fix.text, contains('  provider: 6.1.5+1 # state\n'));
    expect(fix.text, contains('  get: 4.7.3\n'));
    expect(fix.text, contains('description: A demo # keep'));
    expect(fix.changes, hasLength(2));
    expect(fix.manual, isEmpty);
  });

  test('a package already at the version is left alone', () {
    final fix = pinPackages(base, {'get': '4.6.0'});
    expect(fix.changed, isFalse);
    expect(fix.text, base);
  });

  test('a package nothing lists directly goes in dependency_overrides', () {
    final fix = pinPackages(base, {'pointycastle': '3.9.1'});
    expect(
      fix.text,
      endsWith(
        'flutter:\n  uses-material-design: true\n\ndependency_overrides:\n  pointycastle: 3.9.1\n',
      ),
    );
    final again = pinPackages(fix.text, {'meta': '1.16.0'});
    expect(again.text, contains('  pointycastle: 3.9.1\n  meta: 1.16.0'));
  });

  test('an existing override is changed in place', () {
    final text = '${base}dependency_overrides:\n  meta: 1.0.0\n';
    final fix = pinPackages(text, {'meta': '1.16.0'});
    expect(fix.text, contains('  meta: 1.16.0'));
    expect('dependency_overrides:'.allMatches(fix.text), hasLength(1));
  });

  test('a map-form dependency is not edited and is reported', () {
    final fix = pinPackages(base, {'local': '1.0.0'});
    expect(fix.changed, isFalse);
    expect(fix.manual.single, contains('local'));
    expect(fix.text, base);
  });

  test('a workspace member is told to edit the root', () {
    final member = 'resolution: workspace\n$base';
    final fix = pinPackages(member, {'pointycastle': '3.9.1'});
    expect(fix.changed, isFalse);
    expect(fix.manual.single, contains('workspace root'));
  });

  test('the result is stable when run twice', () {
    final once = pinPackages(base, {
      'provider': '6.1.5+1',
      'pointycastle': '3.9.1',
    });
    final twice = pinPackages(once.text, {
      'provider': '6.1.5+1',
      'pointycastle': '3.9.1',
    });
    expect(twice.changed, isFalse);
    expect(twice.text, once.text);
  });

  test('a pubspec with Windows line endings is pinned and keeps them', () {
    final crlf =
        'name: app\r\ndependencies:\r\n  get: ^4.6.0 # state\r\n  provider: ^6.0.0\r\n';
    final fix = pinPackages(crlf, {'get': '4.7.3', 'other': '1.0.0'});
    expect(fix.changed, isTrue);
    expect(fix.text, contains('  get: 4.7.3 # state\r\n'));
    expect(fix.text, contains('dependency_overrides:\r\n  other: 1.0.0'));
    expect(fix.text.replaceAll('\r\n', ''), isNot(contains('\n')));
  });
}
