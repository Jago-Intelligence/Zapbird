@TestOn('mac-os')
library;

import 'dart:io';

import 'package:test/test.dart';
import 'package:zapbird_protocol/zapbird_protocol.dart';
import 'package:zapbird_server/zapbird_server.dart';

// The edits people make every day, each saved against a running app with the
// real compilers and module check of an installed SDK. An edit either applies
// at once or is held; none may take the running app away.
// Set ZAPBIRD_TEST_SDK to the SDK folder; otherwise this is skipped.
const app = r'''
import 'package:flutter/material.dart';

void main() {
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Demo',
      theme: ThemeData(useMaterial3: true),
      home: const Home(title: 'Demo'),
    );
  }
}

class Home extends StatefulWidget {
  const Home({super.key, required this.title});

  final String title;

  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  int _counter = 0;
  int _index = 0;

  final List<Widget> _pages = [
    const Center(child: Text('Home page')),
    const Center(child: Text('Search page')),
  ];

  final List<String> _titles = ['Home', 'Search'];

  @override
  void initState() {
    super.initState();
    _counter = 0;
  }

  String _label() => 'Count';

  String _unused() => 'unused';

  void _increment() {
    setState(() {
      _counter++;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(_titles[_index])),
      body: _index == 0
          ? Column(
              children: [
                const Text('You pushed'),
                Text('${_label()} $_counter'),
              ],
            )
          : _pages[_index],
      floatingActionButton: FloatingActionButton(
        onPressed: _increment,
        child: const Icon(Icons.add),
      ),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _index,
        onTap: (i) => setState(() => _index = i),
        items: const [
          BottomNavigationBarItem(icon: Icon(Icons.home), label: 'Home'),
          BottomNavigationBarItem(icon: Icon(Icons.search), label: 'Search'),
        ],
      ),
    );
  }
}
''';

String _swap(String text, String from, String to) {
  if (!text.contains(from)) throw StateError('The app has no "$from"');
  return text.replaceFirst(from, to);
}

/// A widget added to the first page.
String _ui(String widget, [String added = '']) =>
    '${_swap(app, "const Text('You pushed'),", "const Text('You pushed'), $widget,")}$added';

const _stateless = '''

class Hello extends StatelessWidget {
  const Hello({super.key, this.name = 'you'});
  final String name;
  @override
  Widget build(BuildContext context) => Text('hi \$name');
}
''';

const _stateful = '''

class Tapper extends StatefulWidget {
  const Tapper({super.key});
  @override
  State<Tapper> createState() => _TapperState();
}

class _TapperState extends State<Tapper> {
  int taps = 0;
  @override
  Widget build(BuildContext context) =>
      TextButton(onPressed: () => setState(() => taps++), child: Text('\$taps'));
}
''';

final edits = <String, String>{
  'a text': _swap(app, 'You pushed', 'You tapped'),
  'a colour and a style': _ui(
    "Text('x', style: TextStyle(fontSize: 20, color: Colors.red))",
  ),
  'a const widget': _ui('const SizedBox(height: 20)'),
  'a container with decoration': _ui(
    'Container(padding: const EdgeInsets.all(8), decoration: BoxDecoration(color: Colors.blue, borderRadius: BorderRadius.circular(8)))',
  ),
  'a button with a closure': _ui(
    "ElevatedButton(onPressed: () { setState(() => _counter = 0); }, child: const Text('Reset'))",
  ),
  'a list built with map': _ui(
    'Column(children: _titles.map((t) => Text(t)).toList())',
  ),
  'an app bar action': _swap(
    app,
    'appBar: AppBar(title: Text(_titles[_index])),',
    'appBar: AppBar(title: Text(_titles[_index]), actions: [IconButton(icon: const Icon(Icons.refresh), onPressed: _increment)]),',
  ),
  'a new bottom bar item': _swap(
    app,
    'items: const [',
    "items: const [BottomNavigationBarItem(icon: Icon(Icons.map), label: 'Map'),",
  ),
  'the theme': _swap(
    app,
    'ThemeData(useMaterial3: true)',
    'ThemeData(useMaterial3: true, colorSchemeSeed: Colors.teal)',
  ),
  'a title in a list': _swap(app, "['Home', 'Search']", "['Home', 'Find']"),
  'a page in a list': _swap(app, "Text('Search page')", "Text('Find page')"),
  'a page added to a list': _swap(
    app,
    "const Center(child: Text('Search page')),",
    "const Center(child: Text('Search page')), const Center(child: Text('More')),",
  ),
  'the starting value of a counter': _swap(
    app,
    'int _counter = 0;',
    'int _counter = 5;',
  ),
  'what a method does': _swap(app, '_counter++;', '_counter += 2;'),
  'a new method': _swap(
    _ui('_card()'),
    'String _label()',
    "Widget _card() => const Card(child: Text('card'));\n  String _label()",
  ),
  'a new field': _swap(
    _ui('Text(_name)'),
    'int _index = 0;',
    "int _index = 0;\n  String _name = 'x';",
  ),
  'a new stateless widget, const': _ui('const Hello()', _stateless),
  'a new stateless widget, not const': _ui("Hello(name: 'me')", _stateless),
  'a new stateful widget': _ui('const Tapper()', _stateful),
  'a new widget as a page':
      '${_swap(app, "const Center(child: Text('Search page')),", 'const Hello(),')}$_stateless',
  'a new enum': '${_ui('Text(Mood.happy.name)')}\nenum Mood { happy, sad }\n',
  'a new top-level function':
      "${_ui('Text(shout(widget.title))')}\nString shout(String s) => s.toUpperCase();\n",
  'a new top-level constant':
      "${_ui('Text(greeting)')}\nconst greeting = 'hey';\n",
  'a new import': _ui(
    'Text(math.pi.toString())',
  ).replaceFirst('import ', "import 'dart:math' as math;\nimport "),
  'a removed method': _swap(app, "  String _unused() => 'unused';\n", ''),
  'a renamed method': _swap(
    app,
    'String _label()',
    'String _caption()',
  ).replaceFirst(r'${_label()}', r'${_caption()}'),
  'a method made async': _swap(
    app,
    'void _increment() {',
    'void _increment() async {\n    await Future<void>.delayed(Duration.zero);',
  ),
  'a new parameter': _swap(
    app,
    'String _label()',
    "String _label([String end = ':'])",
  ),
  'a changed initState': _swap(app, '_counter = 0;\n  }', '_counter = 1;\n  }'),
  'a removed field': _swap(
    app,
    "  final List<Widget> _pages = [\n    const Center(child: Text('Home page')),\n    const Center(child: Text('Search page')),\n  ];\n",
    '',
  ).replaceFirst(': _pages[_index],', ": const Text('none'),"),
  'main': _swap(
    app,
    'runApp(const MyApp());',
    'WidgetsFlutterBinding.ensureInitialized();\n  runApp(const MyApp());',
  ),
};

void main() {
  final sdk = Platform.environment['ZAPBIRD_TEST_SDK'];

  test(
    'everyday edits apply, or are held with a reason',
    () async {
      final project = await Directory.systemTemp.createTemp('zapbird_edits_');
      addTearDown(() => project.delete(recursive: true));
      await File('${project.path}/pubspec.yaml').writeAsString(
        'name: demo\nenvironment:\n  sdk: ^3.0.0\ndependencies:\n  flutter:\n    sdk: flutter\nflutter:\n  uses-material-design: true\n',
      );
      final main = File('${project.path}/lib/main.dart');
      await main.create(recursive: true);
      await main.writeAsString(app);
      final got = await Process.run('flutter', [
        'pub',
        'get',
        '--offline',
      ], workingDirectory: project.path);
      expect(got.exitCode, 0, reason: '${got.stdout}${got.stderr}');
      final host = await BytecodeHost.open(Directory(sdk!));
      final check = host.moduleCheck!;
      var said = <String>[];
      final source = await BytecodeProjectSource.open(
        project,
        host: host,
        patchValidator: ResidentModuleValidator(
          executable: check.host.path,
          arguments: (path) => check.arguments([path]),
          timeout: const Duration(seconds: 60),
        ),
        onPatch: (line) => said.add(line),
        onDiagnostic: (message) => said.add('Build: $message'),
      );
      addTearDown(source.close);
      var seconds = 0;
      Future<String> save(String text) async {
        await main.writeAsString(text);
        await main.setLastModified(
          DateTime.now().add(Duration(seconds: seconds += 5)),
        );
        return (await source.currentManifest())!.digest;
      }

      final root = (await source.currentManifest())!.digest;
      final results = <String, String>{};
      for (final MapEntry(:key, :value) in edits.entries) {
        // Each edit is made to the app as it started.
        final before = await save(app);
        await source.patchVerdict(root, root, PatchFeature.all);
        said = [];
        final after = await save(value);
        if (after == before) {
          results[key] = 'DOES NOT BUILD ${said.join(' | ')}';
          continue;
        }
        final verdict = await source.patchVerdict(
          before,
          root,
          PatchFeature.all,
        );
        // The running app is never taken away by a save.
        expect(verdict, isNot(isA<RestartRequired>()), reason: key);
        final held = said.where((l) => l.startsWith('Not applied yet'));
        final kept = said.where((l) => l.startsWith('Kept your app'));
        results[key] = held.isNotEmpty
            ? 'HELD ${held.first.split('. Your app').first.substring(17)}'
            : kept.isNotEmpty
            ? 'state kept, value waits for restart'
            : 'applied';
      }
      for (final MapEntry(:key, :value) in results.entries) {
        // ignore: avoid_print
        print('EDIT ${key.padRight(36)} $value');
      }
      expect({
        for (final e in results.entries)
          if (e.value == 'applied') e.key,
      }, containsAll(edits.keys.toSet().difference(notYet)));
    },
    skip: sdk == null ? 'ZAPBIRD_TEST_SDK is not set' : null,
    timeout: const Timeout(Duration(minutes: 8)),
  );
}

/// Edits that do not show at once yet. Every other one must, so one that stops
/// doing so fails the test.
const notYet = {
  // These wait for a restart in `flutter run` too.
  'the starting value of a counter',
  'a changed initState',
  'main',
  // Held: the patch compiler cannot carry these yet.
  'a new enum',
  'a method made async',
  'a new parameter',
};
