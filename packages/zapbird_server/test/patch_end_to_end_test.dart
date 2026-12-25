@TestOn('mac-os')
library;

import 'dart:io';
import 'dart:typed_data';

import 'package:test/test.dart';
import 'package:zapbird_protocol/zapbird_protocol.dart';
import 'package:zapbird_server/zapbird_server.dart';

// Runs the real compilers and the real module check from an installed SDK.
// Set ZAPBIRD_TEST_SDK to the SDK folder; otherwise this is skipped.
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
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(_title())),
    body: Center(child: Text('Count $_count')),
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
  setUp(() async {
    project = await Directory.systemTemp.createTemp('fgo_e2e_');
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
  });
  tearDown(() => project.delete(recursive: true));

  test(
    'a build body edit becomes a patch the real module check accepts',
    () async {
      final host = await BytecodeHost.open(Directory(sdk!));
      final check = host.moduleCheck!;
      final source = await BytecodeProjectSource.open(
        project,
        host: host,
        patchValidator: ProcessModuleValidator(
          executable: check.host.path,
          arguments: check.arguments,
          timeout: const Duration(seconds: 60),
        ),
      );
      addTearDown(source.close);
      final first = (await source.currentManifest())!.digest;
      final main = File('${project.path}/lib/main.dart');
      await main.writeAsString(
        app
            .replaceFirst("'one'", "'two ' + _count.toString()")
            .replaceFirst("'Count \$_count'", "'Total \$_count'"),
      );
      await main.setLastModified(
        DateTime.now().add(const Duration(seconds: 5)),
      );
      final second = (await source.currentManifest())!.digest;
      expect(second, isNot(first));
      final clock = Stopwatch()..start();
      final verdict = await source.patchVerdict(first, first, PatchFeature.all);
      // ignore: avoid_print
      print(
        'patch verdict in ${clock.elapsedMilliseconds} ms: ${verdict.toJson()}',
      );
      expect(verdict, isA<PatchAvailable>());
      final patch = (verdict as PatchAvailable).patch;
      expect(patch.members.map((m) => '${m.owner}.${m.name}').toSet(), {
        '_HomeState._title',
        '_HomeState.build',
      });
      expect(patch.size, greaterThan(100));

      // A structural edit is held back: a changed type would not fit the
      // objects that already exist, and the running app is left as it is.
      await main.writeAsString(
        app.replaceFirst('int _count = 0;', 'num _count = 0;'),
      );
      await main.setLastModified(
        DateTime.now().add(const Duration(seconds: 9)),
      );
      await source.currentManifest();
      expect(
        await source.patchVerdict(first, first, PatchFeature.all),
        isA<PatchUnchanged>(),
      );
    },
    skip: sdk == null ? 'ZAPBIRD_TEST_SDK is not set' : null,
    timeout: const Timeout(Duration(minutes: 4)),
  );

  test(
    'a change that is undone is patched back, not ignored',
    () async {
      final host = await BytecodeHost.open(Directory(sdk!));
      final check = host.moduleCheck!;
      final source = await BytecodeProjectSource.open(
        project,
        host: host,
        patchValidator: ResidentModuleValidator(
          executable: check.host.path,
          arguments: (path) => check.arguments([path]),
          timeout: const Duration(seconds: 60),
        ),
      );
      addTearDown(source.close);
      final main = File('${project.path}/lib/main.dart');
      final first = (await source.currentManifest())!.digest;
      var seconds = 5;
      Future<String> save(String text) async {
        await main.writeAsString(text);
        await main.setLastModified(
          DateTime.now().add(Duration(seconds: seconds += 5)),
        );
        return (await source.currentManifest())!.digest;
      }

      // The phone runs the first build, is patched to 'red', and then the
      // developer puts the file back as it was.
      final red = await save(app.replaceFirst("'one'", "'red'"));
      expect(
        await source.patchVerdict(first, first, PatchFeature.all),
        isA<PatchAvailable>(),
      );
      await save(app);
      final back = await source.patchVerdict(red, first, PatchFeature.all);
      expect(back, isA<PatchAvailable>());
      expect(
        (back as PatchAvailable).patch.members.map((m) => m.name),
        contains('_title'),
      );
    },
    skip: sdk == null ? 'ZAPBIRD_TEST_SDK is not set' : null,
    timeout: const Timeout(Duration(minutes: 4)),
  );

  test(
    'saves after the first are patched with their build and checked warm',
    () async {
      final host = await BytecodeHost.open(Directory(sdk!));
      final check = host.moduleCheck!;
      final messages = <String>[];
      final source = await BytecodeProjectSource.open(
        project,
        host: host,
        onPatch: messages.add,
        patchValidator: ResidentModuleValidator(
          executable: check.host.path,
          arguments: (path) => check.arguments([path]),
          timeout: const Duration(seconds: 60),
        ),
      );
      addTearDown(source.close);
      final main = File('${project.path}/lib/main.dart');
      var seconds = 5;
      final first = (await source.currentManifest())!.digest;
      final rootBytes = Uint8List.fromList(
        await source.read(first).expand((chunk) => chunk).toList(),
      );
      var phone = first;
      Uint8List? lastPatch;
      // Downloading the build is enough for the server to know the phone's
      // module; the first save is then patched with its build too. The pause
      // stands for the moment before the developer's first edit.
      await Future<void>.delayed(const Duration(seconds: 3));
      for (var i = 0; i < 4; i++) {
        await main.writeAsString(app.replaceFirst("'one'", "'v$i'"));
        await main.setLastModified(
          DateTime.now().add(Duration(seconds: seconds += 5)),
        );
        final clock = Stopwatch()..start();
        final built = (await source.currentManifest())!.digest;
        final built_ms = clock.elapsedMilliseconds;
        clock.reset();
        final verdict = await source.patchVerdict(
          phone,
          first,
          PatchFeature.all,
        );
        // ignore: avoid_print
        print(
          'save $i: build ${built_ms} ms, then ${clock.elapsedMilliseconds} ms to answer: ${messages.last}',
        );
        expect(verdict, isA<PatchAvailable>());
        phone = built;
        lastPatch = Uint8List.fromList(
          await source
              .readPatch((verdict as PatchAvailable).patch.module!)
              .expand((chunk) => chunk)
              .toList(),
        );
      }
      // The real helper, fed what must not get through, and then a good module.
      final validator = ResidentModuleValidator(
        executable: check.host.path,
        arguments: (path) => check.arguments([path]),
        timeout: const Duration(seconds: 15),
      );
      addTearDown(validator.close);
      await source.close();
      final good = lastPatch!;
      final dbg = await Directory(
        '${Directory.systemTemp.path}/fgo_dbg',
      ).create();
      await File('${dbg.path}/root.bytecode').writeAsBytes(rootBytes);
      await File('${dbg.path}/patch.bytecode').writeAsBytes(good);
      expect(
        await validator.accepts([rootBytes, good]),
        isTrue,
        reason: 'first',
      );
      expect(
        await validator.accepts([rootBytes, good.sublist(0, good.length ~/ 2)]),
        isFalse,
        reason: 'truncated',
      );
      expect(
        await validator.accepts([
          rootBytes,
          Uint8List.fromList(List.filled(300, 7)),
        ]),
        isFalse,
        reason: 'garbage',
      );
      expect(
        await validator.accepts([rootBytes, good]),
        isTrue,
        reason: 'it starts again after a refusal',
      );
      final warm = Stopwatch()..start();
      expect(await validator.accepts([rootBytes, good]), isTrue);
      // ignore: avoid_print
      print('warm check of a good module: ${warm.elapsedMilliseconds} ms');
    },
    skip: sdk == null ? 'ZAPBIRD_TEST_SDK is not set' : null,
    timeout: const Timeout(Duration(minutes: 5)),
  );

  test(
    'added methods, classes and functions are patched and pass the real check',
    () async {
      final host = await BytecodeHost.open(Directory(sdk!));
      final check = host.moduleCheck!;
      final messages = <String>[];
      final source = await BytecodeProjectSource.open(
        project,
        host: host,
        onPatch: messages.add,
        patchValidator: ResidentModuleValidator(
          executable: check.host.path,
          arguments: (path) => check.arguments([path]),
          timeout: const Duration(seconds: 60),
        ),
      );
      addTearDown(source.close);
      final main = File('${project.path}/lib/main.dart');
      var seconds = 5;
      Future<String> save(String text) async {
        await main.writeAsString(text);
        await main.setLastModified(
          DateTime.now().add(Duration(seconds: seconds += 5)),
        );
        return (await source.currentManifest())!.digest;
      }

      final first = (await source.currentManifest())!.digest;
      await source.read(first).drain<void>();
      await Future<void>.delayed(const Duration(seconds: 2));
      final edited = app
          .replaceFirst(
            "  String _title() => 'one';",
            "  String _title() => 'one';\n"
                "  String _suffix(int n) => n > 3 ? ' (many)' : '';",
          )
          .replaceFirst(
            "body: Center(child: Text('Count \$_count')),",
            "body: Center(child: Column(children: [\n"
                "      Text('Count \$_count\${_suffix(_count)}'),\n"
                "      Badge(label: shout('new')),\n"
                "    ])),",
          )
          .replaceFirst(
            'void main()',
            "String shout(String s) => s.toUpperCase();\n\n"
                "class Badge extends StatelessWidget {\n"
                "  const Badge({super.key, required this.label});\n"
                "  final String label;\n"
                "  @override\n"
                "  Widget build(BuildContext context) => Text('[\$label]');\n"
                "}\n\n"
                'void main()',
          );
      await save(edited);
      final verdict = await source.patchVerdict(first, first, PatchFeature.all);
      // ignore: avoid_print
      print('additions: ${messages.last}');
      expect(verdict, isA<PatchAvailable>(), reason: messages.join('\n'));
      expect((verdict as PatchAvailable).patch.members.map((m) => m.name), [
        'build',
      ]);
      // A new field of an existing class needs the runner's field store.
      final withField = edited
          .replaceFirst(
            '  int _count = 0;',
            '  int _count = 0;\n  int _taps = 0;',
          )
          .replaceFirst(
            "Text('Count \$_count\${_suffix(_count)}'),",
            "Text('Count \$_count\${_suffix(_count)} \$_taps'),",
          );
      await save(withField);
      final fieldVerdict = await source.patchVerdict(
        first,
        first,
        PatchFeature.all,
      );
      // ignore: avoid_print
      print('field: ${messages.last}');
      if (host.bundled.containsKey('zapbird_runtime') ||
          fieldVerdict is PatchAvailable) {
        expect(fieldVerdict, isA<PatchAvailable>(), reason: messages.last);
      } else {
        expect(fieldVerdict, isA<RestartRequired>());
        expect(messages.last, contains('newer Zapbird runner'));
      }
    },
    skip: sdk == null ? 'ZAPBIRD_TEST_SDK is not set' : null,
    timeout: const Timeout(Duration(minutes: 5)),
  );
}
