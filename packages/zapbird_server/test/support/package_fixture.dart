import 'dart:convert';
import 'dart:io';
import 'project_fixture.dart';

Future<Directory> packageFixture({
  String metadata = '',
  String source = "String label() => 'Package label';",
}) async {
  final root = await projectFixture({
    'pubspec.yaml':
        'name: demo\ndependencies:\n  labels:\n    path: packages/labels\n',
    'lib/main.dart':
        "import 'package:flutter/widgets.dart'; import 'package:labels/labels.dart'; Widget createPreview() => Text(label());",
    'packages/labels/pubspec.yaml': 'name: labels\nversion: 1.0.0\n$metadata',
    'packages/labels/lib/labels.dart': source,
  });
  await writePackageConfig(root, {
    'demo': '../',
    'labels': '../packages/labels/',
  });
  return root;
}

Future<void> writePackageConfig(
  Directory root,
  Map<String, String> roots,
) async {
  final file = File('${root.path}/.dart_tool/package_config.json');
  await file.parent.create(recursive: true);
  await file.writeAsString(
    jsonEncode({
      'configVersion': 2,
      'packages': [
        for (final entry in roots.entries)
          {
            'name': entry.key,
            'rootUri': entry.value,
            'packageUri': 'lib/',
            'languageVersion': '3.11',
          },
      ],
    }),
  );
}
