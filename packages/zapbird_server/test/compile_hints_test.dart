import 'package:test/test.dart';
import 'package:zapbird_server/src/bytecode/compile_hints.dart';

void main() {
  test('a dynamic call is explained', () {
    final hint = hintFor(
      'file:///p/lib/main.dart:3:5: Error: Dynamic calls are not allowed in a dynamic module.',
    );
    expect(hint, contains('cast'));
  });

  test('a class the runner lacks names its package', () {
    final hint = hintFor(
      "file:///p/lib/main.dart:3:5: Error: Cannot use class 'package:fancy_ui/fancy.dart::Fancy' in a dynamic module.",
    );
    expect(hint, contains('fancy_ui'));
    expect(hint, contains('runner-packages.md'));
  });

  test('a package in the pub cache is found from its path', () {
    final hint = hintFor(
      "/Users/me/.pub-cache/hosted/pub.dev/some_pkg-1.2.3/lib/a.dart:1:1: Error: Cannot invoke member 'x' from a dynamic module.",
    );
    expect(hint, contains('some_pkg'));
  });

  test('extending and overriding have their own advice', () {
    expect(
      hintFor(
        "Error: Cannot extend, implement or mix-in class 'A' in a dynamic module.",
      ),
      contains('composition'),
    );
    expect(
      hintFor("Error: Cannot override member 'A.b' in a dynamic module."),
      contains('public member'),
    );
  });

  test('other errors get no hint', () {
    expect(hintFor("lib/main.dart:1:1: Error: Expected ';'."), isNull);
  });

  test('the packages involved are listed once', () {
    expect(
      packagesIn([
        "Error: Cannot use class 'package:b/b.dart::B' in a dynamic module.",
        "Error: Cannot use class 'package:a/a.dart::A' in a dynamic module.",
        "Error: Cannot use class 'package:a/a.dart::C' in a dynamic module.",
      ]),
      ['a', 'b'],
    );
  });
}
