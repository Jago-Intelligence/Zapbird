import 'dart:io';

import 'package:test/test.dart';
import 'package:zapbird_runtime/zapbird_runtime.dart';
import 'package:zapbird_server/zapbird_server.dart';

void main() {
  late Directory project;
  final hasFlutter =
      Process.runSync(
        'flutter',
        ['--version'],
        // flutter is flutter.bat on Windows, which only its shell starts.
        runInShell: Platform.isWindows,
      ).exitCode ==
      0;

  test(
    'the Flutter tool compiles a real project into a verifiable bundle',
    () async {
      // A new project, so the test needs no example in the repository.
      final parent = await Directory.systemTemp.createTemp('fgo_kernel_');
      addTearDown(() => parent.delete(recursive: true));
      final made = await Process.run('flutter', [
        'create',
        '--no-pub',
        '--project-name',
        'kernel_probe',
        '${parent.path}/app',
      ], runInShell: Platform.isWindows);
      expect(made.exitCode, 0, reason: '${made.stdout}${made.stderr}');
      project = Directory('${parent.path}/app');
      final got = await Process.run(
        'flutter',
        ['pub', 'get', '--offline'],
        workingDirectory: project.path,
        runInShell: Platform.isWindows,
      );
      expect(got.exitCode, 0, reason: '${got.stdout}${got.stderr}');
      final source = await KernelProjectSource.open(project);
      addTearDown(source.close);
      await source.refresh();
      final manifest = (await source.currentManifest())!;
      expect(manifest.runtime.matches(kernelProfile), isTrue);
      expect(kernelBundleDigestMatches(manifest), isTrue);
      final kernel = manifest.files.firstWhere(
        (file) => file.path == 'kernel_blob.bin',
      );
      // The program contains the framework, so it is far larger than the app.
      expect(kernel.size, greaterThan(1024 * 1024));
      expect(manifest.engineRevision, hasLength(40));
      var read = 0;
      await for (final chunk in source.openFile(kernel.digest)) {
        read += chunk.length;
      }
      expect(read, kernel.size);
      await source.refresh();
      expect(source.status.error, isNull);
    },
    skip: hasFlutter ? false : 'flutter is not installed',
    timeout: const Timeout(Duration(minutes: 3)),
  );

  test('options accept the kernel runtime and a flutter path', () {
    final options = ServerOptions.parse([
      '--runtime',
      'kernel',
      '--flutter',
      '/opt/flutter/bin/flutter',
    ]);
    expect(options.kernel, isTrue);
    expect(options.flutterApplication, isFalse);
    expect(options.flutterExecutable, '/opt/flutter/bin/flutter');
    expect(ServerOptions.parse([]).kernel, isTrue);
    expect(
      () => ServerOptions.parse(['--runtime', 'other']),
      throwsArgumentError,
    );
  });
}
