import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';
import 'package:zapbird_server/src/kernel/plugin_inventory.dart';

void main() {
  late Directory root;
  Future<void> spec(String name, String yaml) async {
    final file = File('${root.path}/$name/pubspec.yaml');
    await file.parent.create(recursive: true);
    await file.writeAsString('name: $name\n$yaml');
  }

  setUp(() async {
    root = await Directory.systemTemp.createTemp('zapbird_plugins_');
    await Directory('${root.path}/.dart_tool').create();
    await File('${root.path}/.dart_tool/package_config.json').writeAsString(
      jsonEncode({
        'configVersion': 2,
        'packages': [
          for (final name in [
            'app',
            'wrapper',
            'camera_ios',
            'camera_android',
            'unrelated',
          ])
            {'name': name, 'rootUri': '../$name/'},
        ],
      }),
    );
    await spec(
      'app',
      'dependencies:\n  flutter:\n    sdk: flutter\n  wrapper: any\ndev_dependencies:\n  unrelated: any\n',
    );
    await spec(
      'wrapper',
      'dependencies:\n  camera_ios: any\n  camera_android: any\n',
    );
    await spec(
      'camera_ios',
      'version: 1.2.3\nflutter:\n  plugin:\n    platforms:\n      ios:\n        pluginClass: CameraPlugin\n',
    );
    await spec(
      'camera_android',
      'version: 2.0.0\nflutter:\n  plugin:\n    platforms:\n      android:\n        ffiPlugin: true\n',
    );
    await spec(
      'unrelated',
      'version: 9.0.0\nflutter:\n  plugin:\n    platforms:\n      ios:\n        pluginClass: UnrelatedPlugin\n',
    );
  });
  tearDown(() => root.delete(recursive: true));
  test(
    'federated transitive plugins are found without dev or unrelated workspace packages',
    () async {
      final result = await projectPlugins(Directory('${root.path}/app'));
      expect(result.platforms['ios'], {'camera_ios': '1.2.3'});
      expect(result.platforms['android'], {'camera_android': '2.0.0'});
    },
  );
  test('dart plugin implementations are included and cycles terminate', () async {
    await spec(
      'camera_ios',
      'version: 1.2.3\ndependencies:\n  wrapper: any\nflutter:\n  plugin:\n    platforms:\n      ios:\n        dartPluginClass: CameraDartPlugin\n',
    );
    expect(
      (await projectPlugins(Directory('${root.path}/app'))).platforms['ios'],
      {'camera_ios': '1.2.3'},
    );
  });
  test(
    'unresolved dependencies fail instead of producing an empty inventory',
    () async {
      await spec('wrapper', 'dependencies:\n  missing: any\n');
      await expectLater(
        projectPlugins(Directory('${root.path}/app')),
        throwsStateError,
      );
    },
  );
  test('missing package configuration fails closed', () async {
    await File('${root.path}/.dart_tool/package_config.json').delete();
    await expectLater(
      projectPlugins(Directory('${root.path}/app')),
      throwsStateError,
    );
  });

  group('dart plugin registration', () {
    Future<void> library(String name) async {
      final file = File('${root.path}/$name/lib/$name.dart');
      await file.parent.create(recursive: true);
      await file.writeAsString('// $name');
    }

    test('plugins with a Dart class are found in a fixed order', () async {
      await spec(
        'camera_ios',
        'version: 1.2.3\nflutter:\n  plugin:\n    platforms:\n      ios:\n        pluginClass: CameraPlugin\n        dartPluginClass: CameraDart\n',
      );
      await spec(
        'camera_android',
        'version: 2.0.0\nflutter:\n  plugin:\n    platforms:\n      android:\n        dartPluginClass: AndroidOnly\n',
      );
      await library('camera_ios');
      await library('camera_android');
      final plugins = await dartPlugins(Directory('${root.path}/app'), 'ios');
      expect(plugins.map((p) => '${p.package}:${p.className}'), [
        'camera_ios:CameraDart',
      ]);
      final android = await dartPlugins(
        Directory('${root.path}/app'),
        'android',
      );
      expect(android.map((p) => p.className), ['AndroidOnly']);
    });

    test('a plugin with only a native class has nothing to register', () async {
      expect(await dartPlugins(Directory('${root.path}/app'), 'ios'), isEmpty);
    });

    test('a plugin without its main library cannot be registered', () async {
      await spec(
        'camera_ios',
        'version: 1.2.3\nflutter:\n  plugin:\n    platforms:\n      ios:\n        dartPluginClass: CameraDart\n',
      );
      await expectLater(
        dartPlugins(Directory('${root.path}/app'), 'ios'),
        throwsStateError,
      );
    });

    test('a class name that is not an identifier is refused', () async {
      await spec(
        'camera_ios',
        'version: 1.2.3\nflutter:\n  plugin:\n    platforms:\n      ios:\n        dartPluginClass: "A();evil()"\n',
      );
      await library('camera_ios');
      await expectLater(
        dartPlugins(Directory('${root.path}/app'), 'ios'),
        throwsStateError,
      );
    });

    test('the registrant calls each plugin and survives a failure', () {
      final source = registrantSource(const [
        DartPlugin('a_plugin', 'APlugin'),
        DartPlugin('b_plugin', 'BPlugin'),
      ]);
      expect(
        source,
        contains("import 'package:a_plugin/a_plugin.dart' as plugin0;"),
      );
      expect(source, contains('plugin1.BPlugin.registerWith();'));
      expect(RegExp('try \\{').allMatches(source).length, 2);
      expect(source, contains('void registerRunnerPlugins()'));
      expect(
        registrantSource(const []),
        contains('void registerRunnerPlugins() {\n}'),
      );
    });
  });
}
