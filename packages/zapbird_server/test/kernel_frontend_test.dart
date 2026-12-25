import 'dart:io';

import 'package:test/test.dart';
import 'package:zapbird_runtime/zapbird_runtime.dart';
import 'package:zapbird_server/zapbird_server.dart';

const _app = '''
import 'package:flutter/widgets.dart';
void main() => runApp(const Directionality(
  textDirection: TextDirection.ltr,
  child: Text('MARK'),
));
''';

/// These run the real Flutter SDK, so they skip where it is missing.
void main() {
  final hasFlutter =
      Process.runSync(
        'flutter',
        ['--version'],
        // flutter is flutter.bat on Windows, which only its shell starts.
        runInShell: Platform.isWindows,
      ).exitCode ==
      0;
  late Directory project;

  setUp(() async {
    project = await Directory.systemTemp.createTemp('zapbird_real_');
    await File('${project.path}/pubspec.yaml').writeAsString(
      'name: real_app\nenvironment:\n  sdk: ">=3.0.0 <4.0.0"\n'
      'dependencies:\n  flutter:\n    sdk: flutter\n',
    );
    await Directory('${project.path}/lib').create();
    await File('${project.path}/lib/main.dart').writeAsString(_app);
    final pub = await Process.run(
      'flutter',
      ['pub', 'get', '--offline'],
      workingDirectory: project.path,
      runInShell: Platform.isWindows,
    );
    if (pub.exitCode != 0) fail('flutter pub get failed: ${pub.stderr}');
  });
  tearDown(() => project.delete(recursive: true));

  Future<void> edit(String text) async {
    final file = File('${project.path}/lib/main.dart');
    await file.writeAsString(text);
    await file.setLastModified(DateTime.now().add(const Duration(seconds: 5)));
  }

  test(
    'the real compiler turns an edit into a small update in milliseconds',
    () async {
      final source = await KernelProjectSource.open(project);
      addTearDown(source.close);
      await source.refresh();
      final first = (await source.updates())!;
      expect(first.updates, isEmpty);
      final manifest = (await source.currentManifest())!;
      expect(kernelBundleDigestMatches(manifest), isTrue);
      final kernel = manifest.files.firstWhere(
        (file) => file.path == 'kernel_blob.bin',
      );
      expect(kernel.size, greaterThan(1024 * 1024));

      await edit(_app.replaceFirst('MARK', 'CHANGED'));
      final timer = Stopwatch()..start();
      await source.refresh();
      timer.stop();
      final second = (await source.updates())!;
      expect(source.status.error, isNull);
      expect(second.base, first.base, reason: 'the bundle is unchanged');
      final update = second.updates.single;
      expect(update.size, lessThan(512 * 1024));
      expect(timer.elapsedMilliseconds, lessThan(5000));
      final bytes = await source
          .openUpdate(update.digest)
          .expand((chunk) => chunk)
          .toList();
      expect(bytes, hasLength(update.size));
      expect(String.fromCharCodes(bytes), contains('CHANGED'));

      // A type error is reported and the last good state is kept.
      await edit('${_app}int broken = "x";\n');
      await source.refresh();
      expect(source.status.error, 'compile_failed');
      expect((await source.updates())!.updates, hasLength(1));
      await edit(_app.replaceFirst('MARK', 'FIXED'));
      await source.refresh();
      expect(source.status.error, isNull);
      expect((await source.updates())!.updates, hasLength(2));

      // Asking for a new bundle folds the edits into the program.
      await source.rebase();
      final rebased = (await source.updates())!;
      expect(rebased.base, isNot(first.base));
      expect(rebased.updates, isEmpty);
    },
    skip: hasFlutter ? false : 'flutter is not installed',
    timeout: const Timeout(Duration(minutes: 4)),
  );
  test(
    'Dart plugin registration is included in the incremental program',
    () async {
      final pubspec = File('${project.path}/pubspec.yaml');
      await pubspec.writeAsString(
        '${await pubspec.readAsString()}  path_provider: 2.1.6\n',
      );
      final pub = await Process.run(
        'flutter',
        ['pub', 'get', '--offline'],
        workingDirectory: project.path,
        runInShell: Platform.isWindows,
      );
      expect(pub.exitCode, 0, reason: '${pub.stderr}');
      await edit(
        "import 'package:flutter/widgets.dart'; "
        "import 'package:path_provider/path_provider.dart'; "
        "void main() { runApp(const SizedBox()); getApplicationSupportDirectory(); }",
      );
      final source = await KernelProjectSource.open(project);
      addTearDown(source.close);
      await source.refresh();
      expect(source.status.error, isNull);
      final manifest = (await source.currentManifest())!;
      final kernel = manifest.files.firstWhere(
        (file) => file.path == 'kernel_blob.bin',
      );
      final bytes = await source
          .openFile(kernel.digest)
          .expand((chunk) => chunk)
          .toList();
      expect(String.fromCharCodes(bytes), contains('PathProviderFoundation'));
      final plugins = manifest.files.firstWhere(
        (file) => file.path == 'zapbird_plugins.json',
      );
      final metadata = await source
          .openFile(plugins.digest)
          .expand((chunk) => chunk)
          .toList();
      expect(
        String.fromCharCodes(metadata),
        contains('path_provider_foundation'),
      );
      await source.refresh();
      expect(source.status.error, isNull);
    },
    skip: hasFlutter ? false : 'flutter is not installed',
    timeout: const Timeout(Duration(minutes: 3)),
  );
}
