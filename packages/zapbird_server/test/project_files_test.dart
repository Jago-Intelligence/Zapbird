import 'dart:io';

import 'package:test/test.dart';
import 'package:zapbird_server/src/kernel/project_files.dart';

void main() {
  test('packages pub or Flutter installed are told from local ones', () {
    for (final path in [
      '/Users/me/.pub-cache/hosted/pub.dev/http-1.6.0',
      'C:/Users/me/AppData/Local/Pub/Cache/hosted/pub.dev/http-1.6.0',
      'C:/src/flutter/packages/flutter',
      'C:/src/flutter/bin/cache/pkg/sky_engine',
      'D:/tools/cache/hosted/pub.dev/http-1.6.0',
    ]) {
      expect(isInstalledPackage(path, pubCache: r'D:\tools\cache'), isTrue);
    }
    for (final path in ['C:/Users/me/Desktop/demoapp', '/work/packages/pkg']) {
      expect(isInstalledPackage(path, pubCache: r'D:\tools\cache'), isFalse);
    }
  });

  late Directory workspace;
  late Directory app;

  Future<void> write(String path, String text) async {
    final file = File('${workspace.path}/$path');
    await file.parent.create(recursive: true);
    await file.writeAsString(text);
    await file.setLastModified(DateTime.now().add(const Duration(minutes: 5)));
  }

  setUp(() async {
    workspace = await Directory.systemTemp.createTemp('zapbird_files_');
    app = Directory('${workspace.path}/examples/app');
    // The workspace root is itself listed as a package, as Dart workspaces do.
    await write('.dart_tool/package_config.json', '''
{"configVersion":2,"packages":[
 {"name":"ws","rootUri":"../","packageUri":"lib/"},
 {"name":"app","rootUri":"../examples/app","packageUri":"lib/"},
 {"name":"pkg","rootUri":"../packages/pkg","packageUri":"lib/"}]}
''');
    await write('pubspec.yaml', 'name: ws');
    await write('examples/app/pubspec.yaml', 'name: app');
    await write('examples/app/lib/main.dart', 'void main() {}');
    await write('examples/app/assets/logo.png', 'png');
    await write('packages/pkg/pubspec.yaml', 'name: pkg');
    await write('packages/pkg/lib/pkg.dart', 'int x = 1;');
  });
  tearDown(() => workspace.delete(recursive: true));

  Future<ProjectChanges> after(Future<void> Function() change) async {
    final before = await ProjectFiles.read(app);
    await change();
    return (await ProjectFiles.read(app)).changesSince(before);
  }

  test('nothing changed means nothing to do', () async {
    expect((await after(() async {})).isEmpty, isTrue);
  });

  test('build output and other repository files are not watched', () async {
    final changes = await after(() async {
      await write('examples/app/.dart_tool/flutter_build/x/app.dill', 'x');
      await write('examples/app/build/out.bin', 'x');
      await write(
        'examples/app/.flutter-plugins-dependencies',
        'generated bookkeeping',
      );
      await write('packages/pkg/build/out.bin', 'x');
      await write('packages/pkg/.dart_tool/x', 'x');
      await write('packages/other/lib/ignored.dart', 'x');
      await write('docs/notes.py', 'x');
      await write('tooling/check.py', 'x');
      await write('examples/app/README.md', 'x');
    });
    expect(changes.isEmpty, isTrue, reason: '${changes.structuralPaths}');
  });

  test('edits to the project or a local package are Dart changes', () async {
    final changes = await after(() async {
      await write('examples/app/lib/main.dart', 'void main() { print(1); }');
      await write('packages/pkg/lib/pkg.dart', 'int x = 22;');
    });
    expect(changes.structural, isFalse);
    expect(changes.dart.map((p) => p.split('/').last), [
      'main.dart',
      'pkg.dart',
    ]);
  });

  test('a new Dart file is a Dart change', () async {
    final changes = await after(
      () => write('examples/app/lib/new.dart', 'int y = 1;'),
    );
    expect(changes.structural, isFalse);
    expect(changes.dart.single, endsWith('new.dart'));
  });

  test(
    'workspace lockfile and package resolution changes rebuild plugin metadata',
    () async {
      final lockChange = await after(
        () => write('pubspec.lock', 'packages: {}'),
      );
      expect(lockChange.structural, isTrue);
      final configChange = await after(() async {
        final file = File('${workspace.path}/.dart_tool/package_config.json');
        await file.writeAsString('${await file.readAsString()}\n');
      });
      expect(configChange.structural, isTrue);
    },
  );

  test('assets, pubspecs and removed files need a new build', () async {
    expect(
      (await after(
        () => write('examples/app/assets/logo.png', 'a much newer png'),
      )).structural,
      isTrue,
    );
    expect(
      (await after(
        () => write('examples/app/pubspec.yaml', 'name: app2 renamed'),
      )).structural,
      isTrue,
    );
    expect(
      (await after(
        () => write('packages/pkg/pubspec.yaml', 'name: pkg2 renamed'),
      )).structural,
      isTrue,
    );
    expect(
      (await after(
        () => File('${workspace.path}/examples/app/lib/main.dart').delete(),
      )).structural,
      isTrue,
    );
  });

  test('a relative path to the project reads the same files', () async {
    final relative = Directory('${workspace.path}/examples/app/../app');
    expect(
      (await ProjectFiles.read(relative)).fingerprint,
      (await ProjectFiles.read(app)).fingerprint,
    );
  });
}
