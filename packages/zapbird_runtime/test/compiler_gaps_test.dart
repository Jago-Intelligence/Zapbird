import 'dart:io';
import 'dart:isolate';
import 'package:dart_eval/dart_eval.dart';
import 'package:dart_eval/dart_eval_bridge.dart';
import 'package:test/test.dart';

Object? run(
  String main, {
  Map<String, Map<String, String>> packages = const {},
}) {
  final compiler = Compiler()..entrypoints.add('package:demo/main.dart');
  final program = compiler.compile({
    'demo': {'main.dart': main},
    ...packages,
  });
  final result = Runtime.ofProgram(
    program,
  ).executeLib('package:demo/main.dart', 'main');
  return result is $Value ? result.$reified : result;
}

Future<Map<String, String>> libraryOf(String package) async {
  final entry = await Isolate.resolvePackageUri(
    Uri.parse('package:$package/$package.dart'),
  );
  final root = Directory.fromUri(entry!.resolve('.'));
  return {
    for (final file in root.listSync(recursive: true).whereType<File>())
      if (file.path.endsWith('.dart'))
        file.path.substring(root.path.length): file.readAsStringSync(),
  };
}

void main() {
  group('Object construction', () {
    test('creates distinct values with identity equality', () {
      expect(
        run('''
final _key = Object();
class Holder { final Object token = Object(); }
bool main() {
  final a = Object();
  final b = Object();
  final byKey = {_key: 1};
  return a != b && a == a && byKey[_key] == 1 && Holder().token != Holder().token;
}
'''),
        isTrue,
      );
    });
  });

  group('generic functions', () {
    test('forward their type parameters to other generic functions', () {
      expect(
        run('''
T same<T>(T value) => value;
List<E> pass<E>(List<E> items, [int start = 0]) => items;
int count<E>(List<E> items) {
  final copy = pass<E>(items, 0);
  final ref = same<E>;
  return copy.length + (ref(items[0]) == items[0] ? 1 : 0);
}
int main() => count<int>([4, 5]);
'''),
        3,
      );
    });

    test('keep their type parameters after calling another function', () {
      expect(
        run('''
int size(List<int> values) => values.length;
E first<E>(List<E> items) {
  final n = size([1]);
  final List<E> alias = items;
  return alias[n - 1];
}
String main() => first<String>(['a', 'b']);
'''),
        'a',
      );
    });
  });

  group('assignment in arrow callbacks', () {
    test('field assignment can be returned from a callback', () {
      expect(
        run(r'''
class State {
  bool touched = false;
  int count = 0;
  String label = '';
  double ratio = 0;
  void update(void Function() change) { change(); }
  void touch() => update(() => touched = true);
  void bump() => update(() => count = 5);
  void rename() => update(() => label = 'x');
  void scale() => update(() => ratio = 1.5);
  void add() => update(() => count += 2);
  void viaThis() => update(() => this.touched = false);
}
String main() {
  final s = State();
  s.touch(); s.bump(); s.rename(); s.scale(); s.add();
  final afterAdd = s.count;
  s.viaThis();
  return '${s.touched} $afterAdd ${s.label} ${s.ratio}';
}
'''),
        'false 7 x 1.5',
      );
    });

    test('local assignment in an arrow callback still works', () {
      expect(
        run(
          'bool main() { var t = false; void Function() f = () => t = true; f(); return t; }',
        ),
        isTrue,
      );
    });
  });

  group('dynamic arguments to function values', () {
    Object? call(String declaration, String value, [String use = 'f(value)']) =>
        run(
          'String main() { final f = $declaration; dynamic value = $value; '
          'return $use; }',
        );
    Matcher rejected() => throwsA(
      predicate((e) => e.toString().contains('Cannot invoke function')),
    );

    test('valid values enter the function', () {
      expect(call("(int x) => 'ok'", '3'), 'ok');
      expect(call("(num x) => 'ok'", '3'), 'ok');
      expect(call("(Object x) => 'ok'", "'s'"), 'ok');
      expect(call("(String x) => 'ok'", "'s'"), 'ok');
      expect(call("(int? x) => 'ok'", 'null'), 'ok');
      expect(call("(dynamic x) => 'ok'", 'null'), 'ok');
      expect(call("({required int x}) => 'ok'", '3', 'f(x: value)'), 'ok');
      expect(call("({int? x}) => 'ok'", 'null', 'f(x: value)'), 'ok');
    });

    test('invalid values are rejected before the body runs', () {
      expect(() => call("(int x) => 'entered'", "'bad'"), rejected());
      expect(() => call("(int x) => 'entered'", 'null'), rejected());
      expect(() => call("(Object x) => 'entered'", 'null'), rejected());
      expect(() => call("(String x) => 'entered'", '3'), rejected());
      expect(
        () => call("(int x, String y) => 'entered'", "'bad'", "f(value, 'y')"),
        rejected(),
      );
      expect(
        () => call("({required int x}) => 'entered'", "'bad'", 'f(x: value)'),
        rejected(),
      );
      expect(
        () => call("({required int x}) => 'entered'", 'null', 'f(x: value)'),
        rejected(),
      );
    });
  });

  group('lists and numbers', () {
    test('a list passed to a function is changed in place', () {
      expect(
        run(r'''
void shift(List<int> l) { l.setRange(1, 3, l, 0); }
void grow<E>(List<E> l, E value) { l.add(value); l.removeAt(0); }
String main() { final l = [3, 1, 2]; shift(l); grow(l, 9); return l.toString(); }
'''),
        '[3, 1, 9]',
      );
    });

    test('a copy of a boxed parameter keeps its boxing', () {
      expect(
        run(r'''
int f(List<int> l, [int start = 0, int? end]) {
  end = RangeError.checkValidRange(start, end, l.length);
  var min = start;
  var max = end;
  return max - min;
}
int main() => f([1, 2, 3], 1);
'''),
        2,
      );
    });

    test('numbers, strings and dates are Comparable', () {
      expect(
        run(r'''
int compare(Object? a, Object? b) => (a as Comparable<Object?>).compareTo(b);
String main() => [compare(1, 2), compare(2.5, 1), compare('a', 'b'), compare(3, 3)].join(',');
'''),
        '-1,1,-1,0',
      );
    });
  });

  group('continue', () {
    String loops(String body) => run('String main() { $body }') as String;

    test('skips to the next iteration of each loop kind', () {
      expect(
        loops(
          r'''var s = 0; for (var i = 0; i < 6; i++) { if (i % 2 == 0) continue; s += i; } return '$s';''',
        ),
        '9',
      );
      expect(
        loops(
          r'''var i = 0; var s = 0; while (i < 6) { i++; if (i == 3) { continue; } s += i; } return '$s';''',
        ),
        '18',
      );
      expect(
        loops(
          r'''var s = 0; for (final x in [1, 2, 3, 4]) { if (x == 2) continue; s += x; } return '$s';''',
        ),
        '8',
      );
    });

    test('only affects the innermost loop and releases block locals', () {
      expect(
        loops(
          r'''var s = ''; for (var i = 0; i < 3; i++) { for (var j = 0; j < 3; j++) { if (j == 1) continue; s += '$i$j '; } } return s;''',
        ),
        '00 02 10 12 20 22 ',
      );
      expect(
        loops(
          r'''var s = 0; for (var i = 0; i < 5; i++) { var a = i * 2; { var b = a + 1; if (i == 2) continue; s += b; } s += 100; } return '$s';''',
        ),
        '420',
      );
    });

    test('works from a switch and when the body otherwise returns', () {
      expect(
        loops(
          r'''var s = 0; for (var i = 0; i < 4; i++) { switch (i) { case 1: continue; default: s += i; } s += 10; } return '$s';''',
        ),
        '35',
      );
      expect(
        loops(
          r'''var i = 0; while (true) { i++; if (i < 3) continue; return '$i'; }''',
        ),
        '3',
      );
    });

    test('outside a loop is a compile error', () {
      expect(() => run('void main() { continue; }'), throwsA(anything));
    });
  });

  group('break and argument boxing', () {
    test('break leaves every open scope, even inside nested branches', () {
      expect(
        run(r'''
String main() {
  var s = 0;
  for (var i = 0; i < 6; i++) { if (i == 3) break; s += i; }
  var j = 0;
  while (true) { j++; if (j > 1) { if (j == 4) break; s += j; } else { s += 10; } }
  var after = s + 100;
  return '$s $after';
}
'''),
        '18 118',
      );
    });

    test('a local used in several arguments stays boxed for the call', () {
      expect(
        run(r'''
String main() {
  final l = [1, 2, 3, 4, 5];
  final t = [0, 0, 0, 0, 0];
  var o = 1;
  t.setRange(o, o + 1, l, 0);
  return t.toString();
}
'''),
        '[0, 1, 0, 0, 0]',
      );
    });
  });

  group('collection 1.19.1 algorithms', () {
    late Map<String, String> collection;
    setUpAll(() async => collection = await libraryOf('collection'));

    // A fixed pseudo-random list, built the same way inside and outside.
    List<int> sample(int n) {
      var seed = 17;
      return [
        for (var i = 0; i < n; i++)
          (seed = (seed * 1103515245 + 12345) % 2147483648) % 1000,
      ];
    }

    const build = r'''
List<int> sample(int n) {
  var seed = 17;
  final out = <int>[];
  for (var i = 0; i < n; i++) {
    seed = (seed * 1103515245 + 12345) % 2147483648;
    out.add(seed % 1000);
  }
  return out;
}
''';

    Object? algorithms(String body) => run(
      "import 'package:collection/src/algorithms.dart'; $build $body",
      packages: {'collection': collection},
    );

    test('reverse and shuffle change the list in place', () {
      expect(
        algorithms(
          'String main() { final l = [1, 2, 3]; reverse(l); return l.toString(); }',
        ),
        '[3, 2, 1]',
      );
      expect(
        algorithms(
          'String main() { final l = sample(20); final s = [...l]; shuffle(l); l.sort(); s.sort(); return (l.toString() == s.toString()).toString(); }',
        ),
        'true',
      );
    });

    test('binary searches find positions with and without a comparator', () {
      expect(algorithms('int main() => binarySearch([1, 3, 5, 7], 5);'), 2);
      expect(algorithms('int main() => binarySearch([1, 3, 5, 7], 4);'), -1);
      expect(
        algorithms("int main() => binarySearch(['a', 'c', 'e'], 'e');"),
        2,
      );
      expect(
        algorithms(
          'int main() => binarySearch([1, 3, 5], 3, compare: (a, b) => a - b);',
        ),
        1,
      );
      expect(algorithms('int main() => lowerBound([1, 3, 5, 7], 4);'), 2);
      expect(algorithms('int main() => lowerBound([1, 3, 5, 7], 8);'), 4);
      expect(
        algorithms(
          'int main() => binarySearchBy([10, 20, 30], (x) => x ~/ 10, (a, b) => a - b, 20);',
        ),
        1,
      );
    });

    test('insertionSort orders numbers and strings', () {
      expect(
        algorithms(
          'String main() { final l = [3, 1, 2]; insertionSort(l); return l.toString(); }',
        ),
        '[1, 2, 3]',
      );
      expect(
        algorithms(
          "String main() { final l = ['b', 'c', 'a']; insertionSort(l); return l.toString(); }",
        ),
        '[a, b, c]',
      );
      expect(
        algorithms(
          'String main() { final l = [3, 1, 2]; insertionSortBy(l, (int x) => -x, (a, b) => a - b); return l.toString(); }',
        ),
        '[3, 2, 1]',
      );
    });

    test('mergeSort sorts long lists, which takes the merge path', () {
      final expected = (sample(150)..sort()).toString();
      expect(
        algorithms(
          'String main() { final l = sample(150); mergeSort(l); return l.toString(); }',
        ),
        expected,
      );
      expect(
        algorithms(
          'String main() { final l = sample(150); mergeSort(l, compare: (a, b) => b - a); return l.toString(); }',
        ),
        (sample(150)..sort((a, b) => b - a)).toString(),
      );
      expect(
        algorithms(
          "String main() { final l = ['d', 'b', 'c', 'a']; mergeSort(l); return l.toString(); }",
        ),
        '[a, b, c, d]',
      );
    });

    test('mergeSortBy is stable', () {
      // Keys repeat; equal keys must keep their original order.
      final items = sample(120);
      final expected = [
        for (var i = 0; i < items.length; i++) (items[i] % 10, i),
      ]..sort((a, b) => a.$1 != b.$1 ? a.$1 - b.$1 : a.$2 - b.$2);
      expect(
        algorithms(r'''
String main() {
  final items = sample(120);
  final order = [for (var i = 0; i < items.length; i++) i];
  mergeSortBy(order, (i) => items[i] % 10, (a, b) => a - b);
  return order.toString();
}
'''),
        [for (final e in expected) e.$2].toString(),
      );
    });

    test('quickSort sorts with a comparator', () {
      expect(
        algorithms(
          'String main() { final l = sample(200); quickSort(l, (a, b) => a - b); return l.toString(); }',
        ),
        (sample(200)..sort()).toString(),
      );
    });
  });
}
