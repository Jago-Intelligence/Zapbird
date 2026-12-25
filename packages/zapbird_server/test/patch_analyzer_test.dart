import 'package:test/test.dart';
import 'package:zapbird_protocol/zapbird_protocol.dart';
import 'package:zapbird_server/src/bytecode/patch_analyzer.dart';

const lib = 'package:app/main.dart';
const all = PatchFeature.all;

const base = '''
import 'package:flutter/widgets.dart';

void main() => runApp(const Home());

class Home extends StatefulWidget {
  const Home({super.key});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  int count = 0;
  final controller = ScrollController();
  String label() => 'before';
  void bump() {
    setState(() => count++);
  }
  @override
  Widget build(BuildContext context) => Text(label());
}

String greeting(String name) => 'hi \$name';
''';

PatchAnalysis run(String after, {Set<String> supported = all}) =>
    PatchAnalyzer.analyze(
      before: {lib: base},
      after: {lib: after},
      supported: supported,
    );

Set<RestartReason> reasons(PatchAnalysis a) => {
  for (final c in a.causes) c.reason,
};

void main() {
  test('comments and formatting are not changes', () {
    final a = run(
      base.replaceFirst('int count = 0;', '// note\n  int   count = 0;'),
    );
    expect(a.unchanged, isTrue);
  });

  test('a changed method body is patchable', () {
    final a = run(base.replaceFirst("'before'", "'after'"));
    expect(a.restartRequired, isFalse);
    expect(a.members.single.owner, '_HomeState');
    expect(a.members.single.name, 'label');
    expect(a.members.single.features, {PatchFeature.literalReturn});
  });

  test('block, closure and top-level function bodies are patchable', () {
    final a = run(
      base
          .replaceFirst(
            'setState(() => count++);',
            'setState(() => count += 2);',
          )
          .replaceFirst("'hi ", "'yo "),
    );
    expect(a.members.map((m) => m.name).toSet(), {'bump', 'greeting'});
    final bump = a.members.firstWhere((m) => m.name == 'bump');
    expect(
      bump.features,
      containsAll([PatchFeature.generalBody, PatchFeature.closure]),
    );
  });

  test('unsupported body features ask for a restart', () {
    final a = run(
      base.replaceFirst('setState(() => count++);', 'count++;'),
      supported: {PatchFeature.literalReturn},
    );
    expect(reasons(a), {RestartReason.unsupportedBody});
  });

  test('main does not run again: its change waits for a restart', () {
    final a = run(
      base
          .replaceFirst(
            '=> runApp(const Home());',
            '{ print(1); runApp(const Home()); }',
          )
          .replaceFirst("'before'", "'after'"),
    );
    expect(a.restartRequired, isFalse);
    expect(a.kept, ['main()']);
    expect(a.members.map((m) => m.name), ['label']);
  });

  test('an initState that calls super waits for a restart too', () {
    const code = '''
class S extends B {
  @override
  void initState() { super.initState(); print(1); }
}
''';
    final a = PatchAnalyzer.analyze(
      before: {lib: code},
      after: {lib: code.replaceFirst('print(1)', 'print(2)')},
      supported: all,
    );
    expect(a.restartRequired, isFalse);
    expect(a.kept, ['S.initState()']);
    expect(a.members, isEmpty);
  });

  test('removing or renaming a method of one\'s own is patched', () {
    final removed = run(base.replaceFirst("String label() => 'before';", ''));
    expect(removed.restartRequired, isFalse);
  });

  test('removing an override requires a restart', () {
    for (final method in [
      "@override\n  String name() => 'a';",
      "String toString() => 'a';",
    ]) {
      final code = 'class S {\n  $method\n}\n';
      final a = PatchAnalyzer.analyze(
        before: {lib: code},
        after: {lib: 'class S {\n}\n'},
        supported: all,
      );
      expect(reasons(a), {RestartReason.members}, reason: method);
    }
  });

  group('restart-required', () {
    final cases = <String, (String, RestartReason)>{
      'field type': (
        base.replaceFirst('int count', 'num count'),
        RestartReason.members,
      ),
      'return type': (
        base.replaceFirst('String label()', 'Object label()'),
        RestartReason.signature,
      ),
      'parameter added': (
        base.replaceFirst('void bump()', 'void bump([int by = 1])'),
        RestartReason.signature,
      ),
      'made async': (
        base.replaceFirst('void bump() {', 'void bump() async {'),
        RestartReason.signature,
      ),
      'constructor': (
        base.replaceFirst(
          'const Home({super.key});',
          'const Home({super.key, int x = 0});',
        ),
        RestartReason.members,
      ),
      'superclass': (
        base.replaceFirst(
          'extends State<Home>',
          'extends State<Home> with AutomaticKeepAliveClientMixin',
        ),
        RestartReason.declarations,
      ),
    };
    cases.forEach((name, c) {
      test(name, () {
        final a = run(c.$1);
        expect(a.restartRequired, isTrue, reason: name);
        expect(reasons(a), contains(c.$2), reason: a.causes.join(', '));
      });
    });
  });

  group('additions travel with the patch', () {
    Set<String> added(PatchAnalysis a) => {
      for (final x in a.added) x.toString(),
    };

    test('a new field of an existing class', () {
      final a = run(
        base.replaceFirst('int count = 0;', 'int count = 0;\n  int extra = 1;'),
      );
      expect(a.restartRequired, isFalse, reason: a.causes.join(', '));
      expect(added(a), {'add-field _HomeState.extra'});
    });

    test('a new helper method, called from a changed body', () {
      final a = run(
        base
            .replaceFirst(
              'String label()',
              "String extra() => 'x';\n  String label()",
            )
            .replaceFirst('Text(label())', 'Text(label() + extra())'),
      );
      expect(a.restartRequired, isFalse, reason: a.causes.join(', '));
      expect(added(a), {'add-method _HomeState.extra'});
      expect(a.members.single.name, 'build');
    });

    test('a new class and a new top-level function and value', () {
      final a = run(
        '$base\nclass Extra extends StatelessWidget {\n'
        '  const Extra({super.key});\n'
        '  @override\n'
        "  Widget build(BuildContext context) => const Text('x');\n"
        '}\n'
        "String shout(String s) => s.toUpperCase();\n"
        'const answer = 42;\n',
      );
      expect(a.restartRequired, isFalse, reason: a.causes.join(', '));
      expect(added(a), {
        'add-class Extra',
        'add-function shout',
        'add-variable answer',
      });
    });

    test('a new import', () {
      final a = run(
        base.replaceFirst(
          "import 'package:flutter/widgets.dart';",
          "import 'package:flutter/widgets.dart';\nimport 'dart:async';",
        ),
      );
      expect(a.restartRequired, isFalse);
    });

    test('a removed import still restarts', () {
      final a = run(
        base.replaceFirst("import 'package:flutter/widgets.dart';", ''),
      );
      expect(reasons(a), contains(RestartReason.libraries));
    });

    test('a new method that calls super restarts', () {
      final a = run(
        base.replaceFirst(
          'String label()',
          'void extra() { super.dispose(); }\n  String label()',
        ),
      );
      expect(reasons(a), contains(RestartReason.members));
    });

    test('a new generic or mixin class restarts', () {
      expect(
        reasons(run('$base\nclass Box<T> {}\n')),
        contains(RestartReason.declarations),
      );
      expect(
        reasons(run('$base\nmixin Loud {}\n')),
        contains(RestartReason.declarations),
      );
    });
  });

  group('a new starting value keeps the running state', () {
    PatchAnalysis change(String before, String after) => PatchAnalyzer.analyze(
      before: {lib: before},
      after: {lib: after},
      supported: all,
    );

    test('of a field, a final list, a static and a top-level variable', () {
      const code = '''
int total = 1;
class S {
  int count = 0;
  final List<String> titles = ['a'];
  static String name = 'x';
  var ratio = -1.5;
}
''';
      final a = change(
        code,
        code
            .replaceFirst('total = 1', 'total = 2')
            .replaceFirst('count = 0', 'count = 5')
            .replaceFirst("['a']", "['b']")
            .replaceFirst("'x'", "'y'")
            .replaceFirst('-1.5', '2.5'),
      );
      expect(a.restartRequired, isFalse);
      expect(a.members, isEmpty);
      expect(
        a.kept,
        unorderedEquals(['total', 'S.count', 'S.titles', 'S.name', 'S.ratio']),
      );
    });

    test('and bodies changed in the same save are still patched', () {
      final a = run(
        base
            .replaceFirst("'before'", "'after'")
            .replaceFirst('int count = 0;', 'int count = 9;'),
      );
      expect(a.restartRequired, isFalse);
      expect(a.members.map((m) => m.name), ['label']);
      expect(a.kept, ['_HomeState.count']);
    });

    test('but not where keeping the old value is unsafe', () {
      const cases = {
        'a constant': ('const a = 1;', 'const a = 2;'),
        'a static constant': (
          'class S { static const a = 1; }',
          'class S { static const a = 2; }',
        ),
        'a type worked out from the value': (
          'class S { final a = <int>[]; }',
          'class S { final a = <String>[]; }',
        ),
        'a value of another type': (
          'class S { var a = 1; }',
          "class S { var a = 'one'; }",
        ),
        'a changed type': ('class S { int a = 1; }', 'class S { num a = 1; }'),
        'a field of a const class': (
          'class S { const S(); final int a = 1; }',
          'class S { const S(); final int a = 2; }',
        ),
        'a value taken away': (
          'class S { int? a = 1; }',
          'class S { int? a; }',
        ),
        'a field made final': (
          'class S { int a = 1; }',
          'class S { final int a = 1; }',
        ),
      };
      for (final MapEntry(:key, value: (before, after)) in cases.entries) {
        expect(change(before, after).restartRequired, isTrue, reason: key);
      }
    });
  });

  group('a final field of written-out data takes its new value', () {
    const code = r'''
class S {
  int count = 0;
  final List<String> _titles = ['Home', 'Search'];
  final List<int> sizes = [1];
  final Object controller = Object();
  void initState() { super.initState(); _titles.length; }
  String build() => 'now $_titles';
  int total() => sizes.length + count;
}
''';
    PatchAnalysis change(String from, String to, {bool renew = true}) =>
        PatchAnalyzer.analyze(
          before: {lib: code},
          after: {lib: code.replaceFirst(from, to)},
          supported: all,
          renewFields: renew,
        );

    test('and the bodies that read it are replaced', () {
      final a = change("'Search'", "'Find'");
      expect(a.restartRequired, isFalse);
      expect(a.kept, isEmpty);
      expect(a.members.map((m) => m.name), ['build']);
      expect(a.added.map((x) => x.toString()), ['add-field S._titles']);
      expect(a.added.single.toSpec()['stamp'], isNotEmpty);
    });

    test('each value has its own stamp', () {
      final one = change("'Search'", "'Find'").added.single.stamp;
      final two = change("'Search'", "'Look'").added.single.stamp;
      expect(one, isNot(two));
      expect(change("'Search'", "'Find'").added.single.stamp, one);
    });

    test('but not when the compiler cannot do it', () {
      final a = change("'Search'", "'Find'", renew: false);
      expect(a.kept, ['S._titles']);
      expect(a.members, isEmpty);
      expect(a.added, isEmpty);
    });

    test('what the app may have changed keeps its value', () {
      for (final (from, to, label) in [
        ('int count = 0', 'int count = 9', 'S.count'),
        ('= Object()', '= Object.new()', 'S.controller'),
      ]) {
        final a = change(from, to);
        expect(a.kept, [label]);
        expect(a.added, isEmpty);
      }
    });

    test('and so does a field read by a body that cannot be replaced', () {
      final before = '$code\nint count(S s, {int more = 0}) => s.sizes.length;';
      final a = PatchAnalyzer.analyze(
        before: {lib: before},
        after: {lib: before.replaceFirst('[1]', '[2]')},
        supported: all,
        renewFields: true,
      );
      expect(a.kept, ['S.sizes']);
      expect(a.members, isEmpty);
    });
  });

  test('a new or removed library requires a restart', () {
    expect(
      reasons(
        PatchAnalyzer.analyze(
          before: {lib: base},
          after: {lib: base, 'package:app/b.dart': 'void f() {}'},
          supported: all,
        ),
      ),
      {RestartReason.libraries},
    );
    expect(
      reasons(
        PatchAnalyzer.analyze(before: {lib: base}, after: {}, supported: all),
      ),
      {RestartReason.libraries},
    );
  });

  test('source that does not parse is invalid, not a restart', () {
    final a = run(base.replaceFirst("'before'", "'before"));
    expect(a.isInvalid, isTrue);
    expect(a.restartRequired, isFalse);
  });

  test('a mix of patchable and unpatchable edits restarts as a whole', () {
    final a = run(
      base
          .replaceFirst("'before'", "'after'")
          .replaceFirst('int count', 'num count'),
    );
    expect(a.restartRequired, isTrue);
  });

  test('result is a valid protocol patch', () {
    final a = run(base.replaceFirst("'before'", "'after'"));
    final patch = ReloadPatch(
      base: 'a' * 64,
      target: 'b' * 64,
      baseModule: 'm1',
      targetModule: 'm2',
      members: a.members,
    );
    expect(ReloadPatch.fromJson(patch.toJson()).members.single.name, 'label');
  });

  group('bodies the patch compiler cannot take', () {
    const code = '''
class P { String m() => 'p'; }
class C extends P {
  int n = 0;
  String s(int a) => 'a';
  String t([int a = 0]) => 'a';
  set v(int x) { n = x; }
  @override
  String m() => 'c';
}
class G<T> { String g() => 'a'; }
mixin M { String w() => 'a'; }
extension E on int { String e() => 'a'; }
''';
    PatchAnalysis edit(String from, String to) => PatchAnalyzer.analyze(
      before: {lib: code},
      after: {lib: code.replaceFirst(from, to)},
      supported: all,
    );
    test('super call', () {
      final a = edit(
        "String m() => 'c';",
        'String m() { return super.m() + "x"; }',
      );
      expect(reasons(a), {RestartReason.unsupportedBody});
    });
    test('optional parameter', () {
      expect(
        reasons(
          edit(
            "String t([int a = 0]) => 'a';",
            "String t([int a = 0]) => 'b';",
          ),
        ),
        {RestartReason.unsupportedBody},
      );
    });
    test('setter', () {
      expect(reasons(edit('n = x;', 'n = x + 1;')), {
        RestartReason.unsupportedBody,
      });
    });
    test('generic class, mixin and extension', () {
      for (final edit_ in [
        edit("String g() => 'a';", "String g() => 'b';"),
        edit("String w() => 'a';", "String w() => 'b';"),
        edit("String e() => 'a';", "String e() => 'b';"),
      ]) {
        expect(reasons(edit_), {RestartReason.unsupportedBody});
      }
    });
    test('an ordinary method body is allowed', () {
      final a = edit(
        "String s(int a) => 'a';",
        "String s(int a) { final b = a + n; return '\$b'; }",
      );
      expect(a.restartRequired, isFalse);
      expect(a.members.single.features, contains(PatchFeature.generalBody));
    });
  });
}
