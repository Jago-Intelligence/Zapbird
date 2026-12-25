import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:yaml/yaml.dart';

/// A fingerprint of the Dart source of every `path:` dependency of [root].
///
/// Their libraries are compiled into the project's module but are not among the
/// files the patch analyzer compares, so any edit to them has to be treated as
/// a change a patch cannot express. Null when the dependencies cannot be read,
/// which callers must treat as different from every earlier value.
Future<String?> pathDependencyKey(Directory root) async {
  try {
    final lock = File('${root.path}/pubspec.lock');
    if (!await lock.exists()) return 'no lock';
    final yaml = loadYaml(await lock.readAsString());
    final packages = yaml is YamlMap ? yaml['packages'] : null;
    final lines = <String>[];
    if (packages is YamlMap) {
      for (final entry in packages.entries) {
        final package = entry.value;
        if (package is! YamlMap || package['source'] != 'path') continue;
        final description = package['description'];
        final path = description is YamlMap ? description['path'] : null;
        if (path is! String) return null;
        final base = Directory(
          Uri.directory(
            root.path,
          ).resolve(path.replaceAll('\\\\', '/')).toFilePath(),
        );
        if (!await base.exists()) return null;
        await for (final item in base.list(
          recursive: true,
          followLinks: false,
        )) {
          if (item is! File || !_isSource(item.path)) continue;
          final stat = await item.stat();
          lines.add(
            '${item.path}|${stat.modified.microsecondsSinceEpoch}|${stat.size}',
          );
        }
      }
    }
    lines.sort();
    return sha256.convert(utf8.encode(lines.join('\n'))).toString();
  } on Object {
    return null;
  }
}

bool _isSource(String path) =>
    path.endsWith('.dart') &&
    !path.contains('/.dart_tool/') &&
    !path.contains('/build/');
