import 'dart:io';
import 'package:zapbird_server/zapbird_server.dart';

/// A stand-in for the Flutter tool that writes a fixed bundle and counts builds.
class FakeToolchain implements FlutterToolchain {
  FakeToolchain([Map<String, String>? files])
    : files = files ?? {'kernel_blob.bin': 'program'};
  Map<String, String> files;
  Object? failure;
  int builds = 0;
  FlutterBuild build = FlutterBuild(
    '3.41.7',
    'd' * 40,
    dartVersion: '3.11.5',
    root: '/opt/flutter',
  );

  @override
  Future<FlutterBuild> describe() async => build;

  @override
  Future<void> buildBundle(Directory project, Directory output) async {
    builds++;
    if (failure != null) throw failure!;
    for (final entry in files.entries) {
      final file = File('${output.path}/${entry.key}');
      await file.parent.create(recursive: true);
      await file.writeAsString(entry.value);
    }
    await File('${output.path}/.last_build_id').writeAsString('x');
  }
}

Future<Directory> flutterProject({String name = 'demo'}) async {
  final directory = await Directory.systemTemp.createTemp('zapbird_kernel_');
  await File(
    '${directory.path}/pubspec.yaml',
  ).writeAsString('name: $name\ndependencies:\n  flutter:\n    sdk: flutter\n');
  await Directory('${directory.path}/lib').create();
  await Directory('${directory.path}/.dart_tool').create();
  await File(
    '${directory.path}/.dart_tool/package_config.json',
  ).writeAsString('{"configVersion":2,"packages":[]}');
  await File('${directory.path}/lib/main.dart').writeAsString('void main() {}');
  return directory;
}
