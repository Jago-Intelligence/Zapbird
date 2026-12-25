import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';
import 'package:zapbird_runtime/zapbird_runtime.dart';
import 'package:zapbird_server/zapbird_server.dart';

import 'support/fake_toolchain.dart';

void main() {
  late Directory project;
  late FakeToolchain toolchain;
  final diagnostics = <String>[];
  setUp(() async {
    project = await flutterProject();
    toolchain = FakeToolchain();
    diagnostics.clear();
  });
  tearDown(() => project.delete(recursive: true));

  Future<KernelProjectSource> open() => KernelProjectSource.open(
    project,
    toolchain: toolchain,
    compiler: null,
    onDiagnostic: diagnostics.add,
  );

  Future<void> edit(String text) async {
    final file = File('${project.path}/lib/main.dart');
    await file.writeAsString(text);
    // Modification times can share a tick on some file systems.
    await file.setLastModified(DateTime.now().add(const Duration(seconds: 5)));
  }

  test(
    'a build becomes a manifest whose files can be read by digest',
    () async {
      toolchain.files = {
        'kernel_blob.bin': 'program',
        'assets/logo.png': 'png',
        'fonts/a.ttf': 'font',
      };
      final source = await open();
      expect(await source.currentManifest(), isNull);
      await source.refresh();
      final manifest = (await source.currentManifest())!;
      expect(manifest.runtime.matches(kernelProfile), isTrue);
      expect(manifest.flutterVersion, '3.41.7');
      expect(manifest.files.map((f) => f.path).toSet(), {
        'kernel_blob.bin',
        'assets/logo.png',
        'fonts/a.ttf',
        'zapbird_plugins.json',
      });
      expect(kernelBundleDigestMatches(manifest), isTrue);
      final kernel = manifest.files.firstWhere(
        (f) => f.path == 'kernel_blob.bin',
      );
      expect(
        utf8.decode(
          await source.openFile(kernel.digest).expand((b) => b).toList(),
        ),
        'program',
      );
      expect(source.status.digest, manifest.digest);
      await source.close();
    },
  );

  test('build bookkeeping files are not part of the bundle', () async {
    final source = await open();
    await source.refresh();
    final paths = (await source.currentManifest())!.files.map((f) => f.path);
    expect(paths, ['kernel_blob.bin', 'zapbird_plugins.json']);
    await source.close();
  });

  test('nothing is rebuilt until a project file changes', () async {
    final source = await open();
    await source.refresh();
    await source.refresh();
    expect(toolchain.builds, 1);
    final first = (await source.currentManifest())!.digest;
    toolchain.files = {'kernel_blob.bin': 'changed program'};
    await edit('void main() { print(1); }');
    await source.refresh();
    expect(toolchain.builds, 2);
    expect((await source.currentManifest())!.digest, isNot(first));
    await source.close();
  });

  test('a failed build keeps the last bundle and is not retried', () async {
    final source = await open();
    await source.refresh();
    final good = (await source.currentManifest())!.digest;
    toolchain.failure = const FlutterCommandException('lib/main.dart:1: error');
    await edit('void main( {');
    await source.refresh();
    expect(source.status.error, 'compile_failed');
    expect(source.status.digest, good);
    expect((await source.currentManifest())!.digest, good);
    expect(diagnostics.single, contains('lib/main.dart:1: error'));
    final attempts = toolchain.builds;
    await source.refresh();
    expect(toolchain.builds, attempts);
    toolchain.failure = null;
    toolchain.files = {'kernel_blob.bin': 'fixed'};
    await edit('void main() {}');
    await source.refresh();
    expect(source.status.error, isNull);
    expect((await source.currentManifest())!.digest, isNot(good));
    await source.close();
  });

  test('a first build that fails reports the error', () async {
    toolchain.failure = const FlutterCommandException('no good');
    final source = await open();
    await expectLater(
      source.refresh(),
      throwsA(isA<FlutterCommandException>()),
    );
    expect(await source.currentManifest(), isNull);
    expect(source.status.error, 'compile_failed');
  });

  test('overlapping refreshes share one build', () async {
    final source = await open();
    await Future.wait([source.refresh(), source.refresh(), source.refresh()]);
    expect(toolchain.builds, 1);
    await source.close();
  });

  test('only Flutter projects are accepted', () async {
    await File(
      '${project.path}/pubspec.yaml',
    ).writeAsString('name: demo\ndependencies:\n  path: ^1.0.0\n');
    await expectLater(open(), throwsStateError);
    await File('${project.path}/pubspec.yaml').delete();
    await expectLater(open(), throwsStateError);
    await File('${project.path}/pubspec.yaml').writeAsString(
      'name: Bad-Name\ndependencies:\n  flutter:\n    sdk: flutter\n',
    );
    await expectLater(open(), throwsStateError);
  });

  test('a link in the build output is refused', () async {
    final outside = await Directory.systemTemp.createTemp('zapbird_outside_');
    addTearDown(() => outside.delete(recursive: true));
    final builder = KernelBundleBuilder(_LinkToolchain(outside));
    await expectLater(builder.build(project), throwsStateError);
  });
}

final class _LinkToolchain extends FakeToolchain {
  _LinkToolchain(this.target);
  final Directory target;
  @override
  Future<void> buildBundle(Directory project, Directory output) async {
    await super.buildBundle(project, output);
    await Link('${output.path}/secret').create(target.path);
  }
}
