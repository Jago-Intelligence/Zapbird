import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';
import 'package:zapbird_server/src/app_info_reader.dart';

const _png = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 1, 2, 3];

void main() {
  late Directory project;
  setUp(
    () async => project = await Directory.systemTemp.createTemp('fgo_app_'),
  );
  tearDown(() => project.delete(recursive: true));

  Future<void> write(String path, String text) async {
    final file = File('${project.path}/$path');
    await file.parent.create(recursive: true);
    await file.writeAsString(text);
  }

  test('a bare project is named after its package', () async {
    await write('pubspec.yaml', 'name: my_cool_app\n');
    final info = await readAppInfo(project);
    expect(info.name, 'My Cool App');
    expect(info.bundleId, isNull);
    expect(info.icon, isNull);
  });

  test('the name, ids and icon come from the project files', () async {
    await write('pubspec.yaml', 'name: demo\n');
    await write(
      'ios/Runner/Info.plist',
      '<dict><key>CFBundleDisplayName</key>\n<string>Chat Buddy</string></dict>',
    );
    await write(
      'ios/Runner.xcodeproj/project.pbxproj',
      'PRODUCT_BUNDLE_IDENTIFIER = com.example.chatbuddy.RunnerTests;\n'
          'PRODUCT_BUNDLE_IDENTIFIER = com.example.chatbuddy;\n',
    );
    await write(
      'android/app/build.gradle.kts',
      'android { defaultConfig { applicationId = "com.example.chatbuddy" } }',
    );
    const set = 'ios/Runner/Assets.xcassets/AppIcon.appiconset';
    await write(
      '$set/Contents.json',
      jsonEncode({
        'images': [
          {'filename': 'a1024.png', 'size': '1024x1024', 'scale': '1x'},
          {'filename': 'a180.png', 'size': '60x60', 'scale': '3x'},
          {'filename': 'a40.png', 'size': '20x20', 'scale': '2x'},
        ],
      }),
    );
    for (final name in ['a1024.png', 'a180.png', 'a40.png']) {
      await File('${project.path}/$set/$name').writeAsBytes(_png);
    }
    final info = await readAppInfo(project);
    expect(info.name, 'Chat Buddy');
    expect(info.bundleId, 'com.example.chatbuddy');
    expect(info.androidId, 'com.example.chatbuddy');
    expect(info.icon, _png);
  });

  test('zapbird.yaml names the app first, a variable is not a name', () async {
    await write('pubspec.yaml', 'name: demo\n');
    await write(
      'ios/Runner/Info.plist',
      r'<key>CFBundleDisplayName</key><string>$(PRODUCT_NAME)</string>',
    );
    expect((await readAppInfo(project)).name, 'Demo');
    await write('zapbird.yaml', 'version: 1\napp:\n  name: "My App"\n');
    expect((await readAppInfo(project)).name, 'My App');
    await write('zapbird.yaml', 'app:\n  # name: Commented\n');
    expect((await readAppInfo(project)).name, 'Demo');
  });
}
