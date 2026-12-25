import 'dart:convert';
import 'dart:io';
import 'package:yaml/yaml.dart';
import 'project_file.dart';
import 'project_issue.dart';

final class PackageSource {
  PackageSource(this.name, this.root, this.dependencies);
  final String name;
  final String root;
  final Set<String> dependencies;
}

final class ResolvedPackages {
  ResolvedPackages(this.project);
  final PackageSource project;
  final _loaded = <String, PackageSource>{};
  Map<String, String>? _roots;

  static Future<ResolvedPackages> open(String root, String name) async {
    final canonical = await Directory(root).resolveSymbolicLinks();
    final metadata = await _metadata(canonical, name, optional: true);
    return ResolvedPackages(
      PackageSource(name, canonical, _dependencies(metadata)),
    );
  }

  Future<PackageSource> dependency(String name, PackageSource importer) async {
    if ({'flutter', 'flutter_eval', 'dart_eval'}.contains(name))
      throw ProjectIssue(
        '$name is supplied by the runner and cannot be loaded as source.',
      );
    if (!importer.dependencies.contains(name)) {
      throw ProjectIssue(
        'Declare $name under dependencies in ${importer.name}/pubspec.yaml.',
      );
    }
    if (_loaded.containsKey(name)) return _loaded[name]!;
    if (_loaded.length >= 15)
      throw const ProjectIssue('Use at most 15 source dependencies.');
    final roots = _roots ??= await _readConfig();
    final root = roots[name];
    if (root == null)
      throw ProjectIssue(
        'Package $name is unresolved. Run flutter pub get in the project first.',
      );
    final metadata = await _metadata(root, name);
    final flutter = metadata['flutter'];
    if ((flutter is YamlMap &&
            (flutter['plugin'] != null ||
                flutter['assets'] != null ||
                flutter['fonts'] != null)) ||
        metadata['hooks'] != null ||
        await File('$root/hook/build.dart').exists() ||
        await File('$root/hook/link.dart').exists()) {
      throw ProjectIssue(
        '$name needs native code, build hooks or package assets. It needs a runner integration before use.',
      );
    }
    return _loaded[name] = PackageSource(name, root, _dependencies(metadata));
  }

  Future<Map<String, String>> _readConfig() async {
    var directory = Directory(project.root);
    File? config;
    for (var i = 0; i < 8; i++) {
      final candidate = File(
        '${directory.path}/.dart_tool/package_config.json',
      );
      if (await candidate.exists()) {
        config = candidate;
        break;
      }
      final parent = directory.parent;
      if (parent.path == directory.path) break;
      directory = parent;
    }
    if (config == null)
      throw const ProjectIssue(
        'Resolve dependencies with flutter pub get before starting Zapbird.',
      );
    final bytes = await readProjectFile(
      '${directory.path}/.dart_tool',
      'package_config.json',
      262144,
    );
    final data = jsonDecode(utf8.decode(bytes));
    if (data is! Map ||
        data['configVersion'] != 2 ||
        data['packages'] is! List) {
      throw const ProjectIssue(
        'Invalid package configuration. Run flutter pub get again.',
      );
    }
    final roots = <String, String>{};
    for (final value in data['packages'] as List) {
      if (value is! Map ||
          value['name'] is! String ||
          value['rootUri'] is! String ||
          value['packageUri'] != 'lib/') {
        throw const ProjectIssue(
          'Only packages with a lib/ source directory are supported.',
        );
      }
      final uri = config.uri.resolve(value['rootUri'] as String);
      if (uri.scheme != 'file' || uri.hasQuery || uri.hasFragment) {
        throw const ProjectIssue(
          'Package roots must be local resolved directories.',
        );
      }
      final name = value['name'] as String;
      if (roots.containsKey(name))
        throw const ProjectIssue('Duplicate resolved package.');
      roots[name] = await Directory.fromUri(uri).resolveSymbolicLinks();
    }
    if (roots[project.name] != project.root) {
      throw const ProjectIssue(
        'Package configuration does not match this project. Run flutter pub get.',
      );
    }
    return roots;
  }
}

Future<YamlMap> _metadata(
  String root,
  String name, {
  bool optional = false,
}) async {
  if (optional && !await File('$root/pubspec.yaml').exists()) return YamlMap();
  final value = loadYaml(
    utf8.decode(await readProjectFile(root, 'pubspec.yaml', 65536)),
  );
  if (value is! YamlMap || value['name'] != name) {
    throw ProjectIssue(
      'Package metadata does not match $name. Run flutter pub get.',
    );
  }
  return value;
}

Set<String> _dependencies(YamlMap metadata) {
  final value = metadata['dependencies'];
  if (value == null) return {};
  if (value is! YamlMap || value.keys.any((key) => key is! String)) {
    throw const ProjectIssue('Check the dependencies section in pubspec.yaml.');
  }
  return value.keys.cast<String>().toSet();
}
