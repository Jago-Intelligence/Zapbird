import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:yaml/yaml.dart';
import 'package:zapbird_runtime/zapbird_runtime.dart';

import 'project_file.dart';
import 'project_issue.dart';

Future<Map<String, Uint8List>> readProjectAssets(
  String root,
  String name,
) async {
  if (!await File('$root/pubspec.yaml').exists()) return {};
  final yaml = loadYaml(
    utf8.decode(await readProjectFile(root, 'pubspec.yaml', 16384)),
  );
  if (yaml is! YamlMap)
    throw const ProjectIssue('pubspec.yaml must contain a YAML map.');
  if (yaml['name'] != name)
    throw const ProjectIssue(
      'Use the same project name in app.json and pubspec.yaml.',
    );
  final flutter = yaml['flutter'];
  if (flutter == null) return {};
  if (flutter is! YamlMap)
    throw const ProjectIssue('Check the flutter section in pubspec.yaml.');
  final declarations = flutter['assets'];
  if (declarations == null) return {};
  if (declarations is! YamlList || declarations.length > ProjectLimits.assets) {
    throw const ProjectIssue(
      'Declare at most 32 asset files or folders in pubspec.yaml.',
    );
  }
  final paths = <String>{};
  for (final value in declarations) {
    if (value is! String)
      throw const ProjectIssue('Use plain asset paths in pubspec.yaml.');
    final folder = value.endsWith('/');
    final path = folder ? value.substring(0, value.length - 1) : value;
    if (!safeProjectPath(path))
      throw ProjectIssue('Invalid asset path: $value.');
    if (!folder) {
      paths.add(path);
      continue;
    }
    final canonical = await Directory('$root/$path').resolveSymbolicLinks();
    if (!canonical.startsWith('$root${Platform.pathSeparator}')) {
      throw ProjectIssue('$value points outside this project.');
    }
    var entries = 0;
    await for (final entity in Directory(
      canonical,
    ).list(recursive: true, followLinks: false)) {
      if (++entries > 128)
        throw const ProjectIssue('This asset folder has too many entries.');
      if (entity is Link)
        throw const ProjectIssue(
          'Use regular files inside asset folders, not links.',
        );
      if (entity is! File ||
          entity.path.split(Platform.pathSeparator).last.startsWith('.'))
        continue;
      paths.add(
        '$value${entity.path.substring(canonical.length + 1).replaceAll(Platform.pathSeparator, '/')}',
      );
    }
  }
  if (paths.length > ProjectLimits.assets)
    throw const ProjectIssue('Use at most 32 PNG assets.');
  final result = <String, Uint8List>{};
  var total = 0, pixels = 0;
  for (final path in paths.toList()..sort()) {
    if (!path.endsWith('.png'))
      throw ProjectIssue('$path: Only PNG assets are supported for now.');
    final bytes = await readProjectFile(root, path, ProjectLimits.assetBytes);
    total += bytes.length;
    pixels += pngPixelCount(bytes);
    if (total > ProjectLimits.totalAssetBytes ||
        pixels > ProjectLimits.assetPixels) {
      throw const ProjectIssue(
        'The declared images exceed the preview size limits.',
      );
    }
    result[path] = bytes;
  }
  return Map.unmodifiable(result);
}
