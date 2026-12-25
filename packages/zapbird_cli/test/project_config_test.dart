import 'dart:io';

import 'package:test/test.dart';
import 'package:zapbird_cli/src/project/platform_files.dart';
import 'package:zapbird_cli/src/project/project_config.dart';
import 'package:zapbird_cli/zapbird_cli.dart';
import 'package:zapbird_server/zapbird_server.dart';

const _plist = '''<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>CFBundleName</key>
	<string>app</string>
	<key>UISupportedInterfaceOrientations</key>
	<array>
		<string>UIInterfaceOrientationPortrait</string>
	</array>
</dict>
</plist>
''';

const _manifest =
    '''<manifest xmlns:android="http://schemas.android.com/apk/res/android">
    <application
        android:label="app"
        android:name="\${applicationName}">
    </application>
</manifest>
''';

Future<Directory> _project({
  List<String> imports = const ['image_picker', 'http'],
  String? plist = _plist,
}) async {
  final root = await Directory.systemTemp.createTemp('fgo_config_');
  addTearDown(() => root.delete(recursive: true));
  File('${root.path}/pubspec.yaml').writeAsStringSync('''
name: app
dependencies:
  flutter:
    sdk: flutter
  image_picker: any
  http: any
  geolocator: any
''');
  Directory('${root.path}/lib').createSync();
  File('${root.path}/lib/main.dart').writeAsStringSync(
    [
      for (final p in imports) "import 'package:$p/$p.dart';",
      "import 'package:app/other.dart';",
      'void main() {}',
    ].join('\n'),
  );
  if (plist != null) {
    Directory('${root.path}/ios/Runner').createSync(recursive: true);
    File('${root.path}/$iosPlistPath').writeAsStringSync(plist);
  }
  Directory('${root.path}/android/app/src/main').createSync(recursive: true);
  File('${root.path}/$androidManifestPath').writeAsStringSync(_manifest);
  return root;
}

String _read(Directory project, String path) =>
    File('${project.path}/$path').readAsStringSync();

void _write(Directory project, String path, String text) =>
    File('${project.path}/$path').writeAsStringSync(text);

Future<void> _reason(Directory project, String id, String reason) async {
  final text = _read(project, configFileName);
  final pattern = RegExp('(  $id:\\n(?:    .*\\n)*?    reason: )".*"');
  expect(pattern.hasMatch(text), isTrue, reason: 'no reason line for $id');
  _write(
    project,
    configFileName,
    text.replaceFirstMapped(pattern, (m) => '${m.group(1)}"$reason"'),
  );
}

void main() {
  test('only packages the code imports count', () async {
    final project = await _project();
    expect(await importedPackages(project), {'image_picker', 'http'});
    expect(neededPermissions({'image_picker', 'http'}), {
      'camera': ['image_picker'],
      'internet': ['http'],
      'photos': ['image_picker'],
    });
  });

  test('init writes what the code needs, with TODO reasons', () async {
    final project = await _project();
    final update = await createConfig(project);
    expect(update.created, isTrue);
    final config = (await ProjectConfig.read(project))!;
    expect(
      config.permissions.keys,
      containsAll(['camera', 'photos', 'internet']),
    );
    expect(config.permissions['camera']!.placeholder, isTrue);
    expect(config.permissions['internet']!.placeholder, isFalse);
    expect(config.permissions.containsKey('location'), isFalse);
  });

  test('a reason already in Info.plist is kept', () async {
    final project = await _project(
      plist: _plist.replaceFirst(
        '</dict>',
        '\t<key>NSCameraUsageDescription</key>\n\t<string>Scan receipts.</string>\n</dict>',
      ),
    );
    await createConfig(project);
    final config = (await ProjectConfig.read(project))!;
    expect(config.permissions['camera']!.reason, 'Scan receipts.');
    expect(config.permissions['camera']!.placeholder, isFalse);
  });

  test('a new import adds its permission and keeps the comments', () async {
    final project = await _project(imports: ['http']);
    await createConfig(project);
    final before = _read(project, configFileName);
    expect(before, isNot(contains('location')));
    _write(project, configFileName, '$before\n# mine\n');
    File(
      '${project.path}/lib/map.dart',
    ).writeAsStringSync("import 'package:geolocator/geolocator.dart';");
    final update = await updateConfig(project);
    expect(update.added, ['location']);
    final after = _read(project, configFileName);
    expect(after, contains('# mine'));
    expect(after, contains('# Zapbird settings'));
    expect(after, contains('used_by: [geolocator]'));
    // Nothing more to add the second time.
    expect((await updateConfig(project)).added, isEmpty);
  });

  test(
    'apply writes reasons and permissions, and twice changes nothing',
    () async {
      final project = await _project();
      await createConfig(project);
      await _reason(project, 'camera', 'Take a photo for your profile.');
      await _reason(project, 'photos', 'Pick & save photos.');
      final first = await applyConfig(project);
      expect(first.where((f) => f.level == FindingLevel.fail), isEmpty);
      final plist = InfoPlist(_read(project, iosPlistPath));
      expect(
        plist.string('NSCameraUsageDescription'),
        'Take a photo for your profile.',
      );
      expect(
        plist.string('NSPhotoLibraryUsageDescription'),
        'Pick & save photos.',
      );
      expect(plist.string('CFBundleName'), 'app');
      final manifest = AndroidManifest(_read(project, androidManifestPath));
      expect(
        manifest.permissions,
        containsAll([
          'android.permission.CAMERA',
          'android.permission.INTERNET',
        ]),
      );
      final plistText = _read(project, iosPlistPath);
      final second = await applyConfig(project);
      expect(second.where((f) => f.level == FindingLevel.changed), isEmpty);
      expect(_read(project, iosPlistPath), plistText);
      final check = await checkConfig(project);
      expect(check.where((f) => f.level == FindingLevel.fail), isEmpty);
    },
  );

  test('a TODO reason is not written and is reported', () async {
    final project = await _project();
    await createConfig(project);
    final findings = await applyConfig(project);
    expect(
      findings.where((f) => f.level == FindingLevel.fail).map((f) => f.message),
      contains(contains('permissions.camera.reason is still a placeholder')),
    );
    expect(_read(project, iosPlistPath), isNot(contains('TODO')));
    expect(_read(project, iosPlistPath), isNot(contains('NSCameraUsage')));
  });

  test('a value changed by hand is kept unless forced', () async {
    final project = await _project();
    await createConfig(project);
    await _reason(project, 'camera', 'First.');
    await _reason(project, 'photos', 'Photos.');
    await applyConfig(project);
    _write(
      project,
      iosPlistPath,
      _read(project, iosPlistPath).replaceFirst('First.', 'Typed by hand.'),
    );
    await _reason(project, 'camera', 'Second.');
    final findings = await applyConfig(project);
    expect(
      findings.where((f) => f.level == FindingLevel.fail).single.message,
      contains('changed by hand'),
    );
    expect(_read(project, iosPlistPath), contains('Typed by hand.'));
    await applyConfig(project, force: true);
    expect(_read(project, iosPlistPath), contains('Second.'));
  });

  test('a YAML edit after apply updates the file without a conflict', () async {
    final project = await _project();
    await createConfig(project);
    await _reason(project, 'camera', 'First.');
    await _reason(project, 'photos', 'Photos.');
    await applyConfig(project);
    await _reason(project, 'camera', 'Second.');
    final findings = await applyConfig(project);
    expect(findings.where((f) => f.level == FindingLevel.fail), isEmpty);
    expect(_read(project, iosPlistPath), contains('Second.'));
  });

  test('removing a permission takes back only what apply added', () async {
    final project = await _project(
      plist: _plist.replaceFirst(
        '</dict>',
        '\t<key>NSMicrophoneUsageDescription</key>\n\t<string>Mine.</string>\n</dict>',
      ),
    );
    await createConfig(project);
    await _reason(project, 'camera', 'Camera.');
    await _reason(project, 'photos', 'Photos.');
    await applyConfig(project);
    final text = _read(project, configFileName);
    _write(
      project,
      configFileName,
      text.replaceFirst(RegExp(r'  photos:\n(    .*\n)+'), ''),
    );
    await applyConfig(project);
    final plist = _read(project, iosPlistPath);
    expect(plist, isNot(contains('NSPhotoLibraryUsageDescription')));
    expect(plist, contains('NSCameraUsageDescription'));
    // Never written by apply, so never removed by it.
    expect(plist, contains('NSMicrophoneUsageDescription'));
  });

  test('check names a package whose permission is not listed', () async {
    final project = await _project(imports: ['http']);
    await createConfig(project);
    File(
      '${project.path}/lib/cam.dart',
    ).writeAsStringSync("import 'package:image_picker/image_picker.dart';");
    final findings = await checkConfig(project);
    expect(
      findings.where((f) => f.level == FindingLevel.fail).map((f) => f.message),
      contains(contains('image_picker needs camera')),
    );
  });

  test('check fails when the files are out of date', () async {
    final project = await _project(imports: ['http']);
    await createConfig(project);
    final findings = await checkConfig(project);
    expect(
      findings.where((f) => f.level == FindingLevel.fail).map((f) => f.message),
      contains(contains('Run zapbird config apply')),
    );
  });

  test('extra Info.plist and Android entries go in as written', () async {
    final project = await _project(imports: []);
    _write(project, configFileName, '''
version: 1
app:
  name: Shop
permissions: {}
ios:
  info_plist:
    LSApplicationQueriesSchemes: [https, mailto]
    ITSAppUsesNonExemptEncryption: false
android:
  permissions: [WAKE_LOCK]
''');
    await applyConfig(project);
    final plist = InfoPlist(_read(project, iosPlistPath));
    expect(plist.array('LSApplicationQueriesSchemes'), ['https', 'mailto']);
    expect(plist.boolean('ITSAppUsesNonExemptEncryption'), isFalse);
    expect(plist.string('CFBundleDisplayName'), 'Shop');
    final manifest = AndroidManifest(_read(project, androidManifestPath));
    expect(manifest.permissions, contains('android.permission.WAKE_LOCK'));
    expect(manifest.label, 'Shop');
  });

  test('a broken zapbird.yaml is named', () async {
    final project = await _project();
    _write(project, configFileName, 'permissions: [oops');
    expect(
      () => applyConfig(project),
      throwsA(
        isA<ConfigException>().having(
          (e) => e.message,
          'message',
          contains('not valid YAML'),
        ),
      ),
    );
  });

  group('zapbird start', () {
    Future<(int, String)> start(Directory project) async {
      final out = StringBuffer();
      final sdks = await Directory.systemTemp.createTemp('fgo_sdk_');
      addTearDown(() => sdks.delete(recursive: true));
      final cli = ZapbirdCli(
        out: out,
        err: StringBuffer(),
        store: SdkStore(sdks),
        environment: const {},
        startServer: (_) async {},
        currentDirectory: project,
      );
      final code = await cli.run(['start', '--project', project.path]);
      return (code, out.toString());
    }

    test('creates zapbird.yaml the first time', () async {
      final project = await _project();
      final (code, out) = await start(project);
      expect(code, 0);
      expect(out, contains('Created zapbird.yaml'));
      expect(File('${project.path}/$configFileName').existsSync(), isTrue);
    });

    test('says what a newly imported package added', () async {
      final project = await _project(imports: ['http']);
      await start(project);
      File(
        '${project.path}/lib/cam.dart',
      ).writeAsStringSync("import 'package:image_picker/image_picker.dart';");
      final (_, out) = await start(project);
      expect(out, contains('Added the camera, the photo library'));
    });

    test('leaves a folder that is not a Flutter app alone', () async {
      final folder = await Directory.systemTemp.createTemp('fgo_dart_');
      addTearDown(() => folder.delete(recursive: true));
      File('${folder.path}/pubspec.yaml').writeAsStringSync('name: tool\n');
      await start(folder);
      expect(File('${folder.path}/$configFileName').existsSync(), isFalse);
    });
  });

  test('create runs flutter create, then writes zapbird.yaml', () async {
    final parent = await Directory.systemTemp.createTemp('fgo_create_');
    addTearDown(() => parent.delete(recursive: true));
    final calls = <List<String>>[];
    final cli = ZapbirdCli(
      out: StringBuffer(),
      err: StringBuffer(),
      environment: const {},
      currentDirectory: parent,
      flutterCreate: (flutter, args) async {
        calls.add([flutter, ...args]);
        final dir = Directory(args.last)..createSync();
        File('${dir.path}/pubspec.yaml').writeAsStringSync(
          'name: shop\ndependencies:\n  flutter:\n    sdk: flutter\n',
        );
        return 0;
      },
    );
    expect(await cli.run(['create', 'shop', '--org', 'com.acme']), 0);
    expect(calls.single, [
      'flutter',
      '--org',
      'com.acme',
      '${parent.path}/shop',
    ]);
    expect(File('${parent.path}/shop/$configFileName').existsSync(), isTrue);
  });

  test('release check refuses com.example ids', () async {
    final project = await _project(imports: []);
    await createConfig(project);
    await applyConfig(project);
    Directory('${project.path}/ios/Runner.xcodeproj').createSync();
    File(
      '${project.path}/ios/Runner.xcodeproj/project.pbxproj',
    ).writeAsStringSync(
      'PRODUCT_BUNDLE_IDENTIFIER = com.example.app;\n'
      'PRODUCT_BUNDLE_IDENTIFIER = com.example.app.RunnerTests;\n',
    );
    File('${project.path}/android/app/build.gradle.kts').writeAsStringSync(
      'android {\n  defaultConfig {\n    applicationId = "com.acme.app"\n  }\n'
      '  buildTypes {\n    release {\n      signingConfig = signingConfigs.getByName("debug")\n    }\n  }\n}\n',
    );
    final out = StringBuffer();
    final cli = ZapbirdCli(
      out: out,
      err: StringBuffer(),
      environment: const {},
      currentDirectory: project,
    );
    expect(await cli.run(['release', 'check']), 1);
    final text = out.toString();
    expect(text, contains('iOS bundle id is com.example.app'));
    expect(text, contains('Android applicationId com.acme.app'));
    expect(text, contains('signed with the debug key'));
    expect(text, contains('pubspec.yaml has no version'));
  });
}
