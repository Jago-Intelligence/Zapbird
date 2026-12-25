import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';
import 'package:zapbird_server/zapbird_server.dart';

import 'support/bytecode_fixture.dart';

void main() {
  late Directory root;
  late Directory hostDirectory;

  Future<void> package(
    String name, {
    String dependencies = '',
    String? iosPlugin,
    String? androidPlugin,
  }) async {
    final file = File('${root.path}/$name/pubspec.yaml');
    await file.parent.create(recursive: true);
    final platforms = [
      if (iosPlugin != null) '      ios:\n        pluginClass: $iosPlugin\n',
      if (androidPlugin != null)
        '      android:\n        package: dev.test\n        pluginClass: $androidPlugin\n',
    ];
    final plugin = platforms.isEmpty
        ? ''
        : 'flutter:\n  plugin:\n    platforms:\n${platforms.join()}';
    await file.writeAsString(
      'name: $name\nversion: 1.0.0\n$dependencies$plugin',
    );
  }

  Future<BytecodeHost> host(Map<String, String> plugins) async {
    hostDirectory = await hostFixture(
      native: {'camera'},
      bundled: {'camera': '0.12.0'},
      iosPlugins: plugins,
    );
    return BytecodeHost.open(hostDirectory);
  }

  setUp(() async {
    root = await Directory.systemTemp.createTemp('zapbird_check_');
    await Directory('${root.path}/.dart_tool').create();
    await File('${root.path}/.dart_tool/package_config.json').writeAsString(
      jsonEncode({
        'configVersion': 2,
        'packages': [
          for (final name in [
            'app',
            'camera',
            'camera_avfoundation',
            'maps',
            'maps_ios',
            'maps_android',
          ])
            {'name': name, 'rootUri': '../$name/'},
        ],
      }),
    );
    await package(
      'app',
      dependencies:
          'dependencies:\n  flutter:\n    sdk: flutter\n  camera: any\n',
    );
    await package(
      'camera',
      dependencies: 'dependencies:\n  camera_avfoundation: any\n',
    );
    await package('camera_avfoundation', iosPlugin: 'CameraPlugin');
    await package(
      'maps',
      dependencies: 'dependencies:\n  maps_ios: any\n  maps_android: any\n',
    );
    await package('maps_ios', iosPlugin: 'MapsPlugin');
    await package('maps_android');
  });
  tearDown(() async {
    await root.delete(recursive: true);
    await hostDirectory.delete(recursive: true);
  });

  Future<void> use(String dependencies) => package(
    'app',
    dependencies: 'dependencies:\n  flutter:\n    sdk: flutter\n$dependencies',
  );

  test('a project that uses what the runner has passes', () async {
    final runner = await host({'camera_avfoundation': '0.10.3'});
    await checkNativePlugins(runner, Directory('${root.path}/app'));
  });

  test('a project with no native packages passes', () async {
    final runner = await host({});
    await use('');
    await checkNativePlugins(runner, Directory('${root.path}/app'));
  });

  test('a different plugin version is not a problem', () async {
    final runner = await host({'camera_avfoundation': '9.9.9'});
    await checkNativePlugins(runner, Directory('${root.path}/app'));
  });

  group('on Android', () {
    Future<BytecodeHost> androidHost(Map<String, String> plugins) async {
      hostDirectory = await hostFixture(
        targetPlatform: 'android',
        androidPlugins: plugins,
      );
      return BytecodeHost.open(hostDirectory);
    }

    Future<void> droid() async {
      await package('droid', androidPlugin: 'DroidPlugin');
      await File('${root.path}/.dart_tool/package_config.json').writeAsString(
        jsonEncode({
          'configVersion': 2,
          'packages': [
            for (final name in ['app', 'droid'])
              {'name': name, 'rootUri': '../$name/'},
          ],
        }),
      );
      await use('  droid: any\n');
    }

    test('a plugin the Android runner has passes', () async {
      final runner = await androidHost({'droid': '1.0.0'});
      await droid();
      await checkNativePlugins(
        runner,
        Directory('${root.path}/app'),
        platform: runner.targetPlatform,
      );
    });

    test(
      'a plugin the Android runner lacks is refused and says Android',
      () async {
        final runner = await androidHost({});
        await droid();
        await expectLater(
          checkNativePlugins(
            runner,
            Directory('${root.path}/app'),
            platform: runner.targetPlatform,
          ),
          throwsA(
            isA<MissingNativePlugins>().having(
              (e) => e.message,
              'message',
              allOf(contains('android'), contains('droid')),
            ),
          ),
        );
      },
    );

    test(
      'a plugin that exists only on Android does not stop an iOS runner',
      () async {
        final runner = await host({'camera_avfoundation': '0.10.3'});
        await droid();
        await checkNativePlugins(runner, Directory('${root.path}/app'));
      },
    );
  });

  test('a missing plugin is named with the package that needs it', () async {
    final runner = await host({'camera_avfoundation': '0.10.3'});
    await use('  camera: any\n  maps: any\n');
    await expectLater(
      checkNativePlugins(runner, Directory('${root.path}/app')),
      throwsA(
        isA<MissingNativePlugins>()
            .having((e) => e.missing.keys, 'missing', ['maps_ios'])
            .having((e) => e.neededBy['maps_ios'], 'neededBy', {'maps'})
            .having(
              (e) => e.message,
              'message',
              allOf(
                contains('maps_ios 1.0.0'),
                contains('from maps'),
                contains('cannot be downloaded'),
                contains('camera'),
              ),
            ),
      ),
    );
  });

  test('the native code of other platforms does not matter on iOS', () async {
    final runner = await host({'camera_avfoundation': '0.10.3'});
    await use('  camera: any\n');
    await checkNativePlugins(runner, Directory('${root.path}/app'));
    final needed = await projectPlugins(Directory('${root.path}/app'));
    expect(needed.platforms['android'], isEmpty);
  });

  test('an unresolved dependency is a compile error with a hint', () async {
    final runner = await host({});
    await use('  missing_pkg: any\n');
    await expectLater(
      checkNativePlugins(runner, Directory('${root.path}/app')),
      throwsA(
        isA<BytecodeCompileException>().having(
          (e) => e.message,
          'message',
          contains('flutter pub get'),
        ),
      ),
    );
  });

  test('a project that needs a missing plugin does not compile', () async {
    final runner = await host({});
    final fake = FakeBytecodeCompiler();
    final source = await BytecodeProjectSource.open(
      Directory('${root.path}/app'),
      host: runner,
      compiler: fake,
    );
    addTearDown(source.close);
    await expectLater(
      source.currentManifest(),
      throwsA(isA<MissingNativePlugins>()),
    );
    expect(fake.compiles, 0);
    expect(source.status.error, 'compile_failed');
  });
}
