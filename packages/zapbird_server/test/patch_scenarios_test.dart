@TestOn('mac-os')
library;

import 'dart:io';

import 'package:test/test.dart';
import 'package:zapbird_protocol/zapbird_protocol.dart';
import 'package:zapbird_server/zapbird_server.dart';

// Saves a developer really makes, against the real compilers and module check
// of an installed SDK. Set ZAPBIRD_TEST_SDK to the SDK folder; otherwise
// this is skipped.
const app = r'''
import 'package:flutter/material.dart';

void main() => runApp(const MaterialApp(home: Home()));

class Home extends StatefulWidget {
  const Home({super.key});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  int _count = 0;
  String _title() => 'one';
  String _label() => 'Count';
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.white,
    appBar: AppBar(title: Text(_title())),
    body: Center(child: Text('${_label()} $_count')),
    floatingActionButton: FloatingActionButton(
      onPressed: () => setState(() => _count++),
      child: const Icon(Icons.add),
    ),
  );
}
''';

void main() {
  final sdk = Platform.environment['ZAPBIRD_TEST_SDK'];
  late Directory project;
  late BytecodeProjectSource source;
  late String first;
  var seconds = 5;

  Future<String> save(String text) async {
    final main = File('${project.path}/lib/main.dart');
    await main.writeAsString(text);
    await main.setLastModified(
      DateTime.now().add(Duration(seconds: seconds += 5)),
    );
    return (await source.currentManifest())!.digest;
  }

  Future<PatchVerdict> ask(String phone) =>
      source.patchVerdict(phone, first, PatchFeature.all);

  Set<String> names(PatchVerdict verdict) => {
    for (final m in (verdict as PatchAvailable).patch.members) m.name,
  };

  setUp(() async {
    seconds = 5;
    project = await Directory.systemTemp.createTemp('fgo_scenario_');
    await File('${project.path}/pubspec.yaml').writeAsString(
      'name: demo\nenvironment:\n  sdk: ^3.0.0\ndependencies:\n  flutter:\n    sdk: flutter\n',
    );
    await Directory('${project.path}/lib').create();
    await File('${project.path}/lib/main.dart').writeAsString(app);
    final result = await Process.run('flutter', [
      'pub',
      'get',
      '--offline',
    ], workingDirectory: project.path);
    expect(result.exitCode, 0, reason: '${result.stdout}${result.stderr}');
    final host = await BytecodeHost.open(Directory(sdk!));
    final check = host.moduleCheck!;
    source = await BytecodeProjectSource.open(
      project,
      host: host,
      patchValidator: ResidentModuleValidator(
        executable: check.host.path,
        arguments: (path) => check.arguments([path]),
        timeout: const Duration(seconds: 60),
      ),
    );
    first = (await source.currentManifest())!.digest;
    // The runner has the build; the first save comes some time after.
    await source.read(first).drain<void>();
    await Future<void>.delayed(const Duration(seconds: 1));
  });
  tearDown(() async {
    await source.close();
    await project.delete(recursive: true);
  });

  final skip = sdk == null ? 'ZAPBIRD_TEST_SDK is not set' : null;
  const limit = Timeout(Duration(minutes: 3));

  test(
    'white, red, white: each save reaches the phone',
    () async {
      final red = await save(app.replaceFirst('Colors.white', 'Colors.red'));
      final one = await ask(first);
      expect(one, isA<PatchAvailable>());
      expect(names(one), contains('build'));
      final back = await save(app);
      final two = await ask(red);
      expect(two, isA<PatchAvailable>());
      expect(names(two), contains('build'));
      // And again, as a developer trying colours does.
      var phone = back;
      for (final color in ['blue', 'white', 'green', 'white']) {
        final built = await save(
          app.replaceFirst('Colors.white', 'Colors.$color'),
        );
        expect(await ask(phone), isA<PatchAvailable>(), reason: color);
        phone = built;
      }
    },
    skip: skip,
    timeout: limit,
  );

  test(
    'two bodies changed, one undone: both are sent',
    () async {
      final both = await save(
        app.replaceFirst("'one'", "'two'").replaceFirst("'Count'", "'Total'"),
      );
      expect(names(await ask(first)), {'_title', '_label'});
      await save(app.replaceFirst("'Count'", "'Total'"));
      final undone = await ask(both);
      expect(undone, isA<PatchAvailable>());
      // _title is back to the root's body and _label stays changed: the phone
      // holds the first change, so both must be replaced again.
      expect(names(undone), {'_title', '_label'});
    },
    skip: skip,
    timeout: limit,
  );

  test(
    'a save with a mistake keeps the build, the fix is patched',
    () async {
      final good = await save(app.replaceFirst("'one'", "'two'"));
      expect(await ask(first), isA<PatchAvailable>());
      // The phone now runs `good`. A broken file is saved, then the mistake is
      // fixed in a new way.
      await save(app.replaceFirst("'one'", "'three"));
      final during = await ask(good);
      expect(during, isNot(isA<PatchAvailable>()));
      final fixed = await save(app.replaceFirst("'one'", "'four'"));
      expect(fixed, isNot(good));
      final after = await ask(good);
      expect(after, isA<PatchAvailable>());
      expect(names(after), contains('_title'));
    },
    skip: skip,
    timeout: limit,
  );

  test(
    'a new method that build uses is patched in',
    () async {
      await save(
        app
            .replaceFirst(
              "String _label() => 'Count';",
              "String _label() => 'Count';\n  String _extra() => '!';",
            )
            .replaceFirst(
              r"'${_label()} $_count'",
              r"'${_label()} $_count${_extra()}'",
            ),
      );
      final verdict = await ask(first);
      expect(verdict, isA<PatchAvailable>());
      expect(names(verdict), contains('build'));
    },
    skip: skip,
    timeout: limit,
  );

  test(
    'a changed starting value keeps the running state, and patches go on',
    () async {
      final changed = await save(
        app.replaceFirst('int _count = 0;', 'int _count = 5;'),
      );
      expect(await ask(first), isA<PatchUnchanged>());
      await save(
        app
            .replaceFirst('int _count = 0;', 'int _count = 5;')
            .replaceFirst("'one'", "'two'"),
      );
      final verdict = await ask(changed);
      expect(verdict, isA<PatchAvailable>());
      expect(names(verdict), {'_title'});
    },
    skip: skip,
    timeout: limit,
  );

  test(
    'saving the same text again says there is nothing to apply',
    () async {
      final first2 = await save(app.replaceFirst("'one'", "'two'"));
      expect(await ask(first), isA<PatchAvailable>());
      await save(app.replaceFirst("'one'", "'two'"));
      expect(await ask(first2), isA<PatchUnchanged>());
    },
    skip: skip,
    timeout: limit,
  );
}
