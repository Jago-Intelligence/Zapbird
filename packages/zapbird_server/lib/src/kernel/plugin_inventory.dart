import 'dart:convert';
import 'dart:io';

import 'package:yaml/yaml.dart';
import 'package:zapbird_protocol/zapbird_protocol.dart';

import 'project_files.dart';

Future<YamlMap> _pubspec(Directory directory) async {
  final file = File('${directory.path}/pubspec.yaml');
  if (await file.length() > 1024 * 1024)
    throw StateError('Pubspec is too large');
  final Object? yaml = loadYaml(await file.readAsString());
  if (yaml is! YamlMap) throw StateError('Invalid plugin pubspec');
  return yaml;
}

/// A package in a project's production dependency closure.
final class ClosurePackage {
  ClosurePackage(this.name, this.directory, this.pubspec);
  final String name;
  final Directory directory;
  final YamlMap pubspec;

  /// The packages in the closure that depend on this one.
  final Set<String> requiredBy = {};

  /// What the package declares for [platform] under `flutter.plugin.platforms`,
  /// or null when it is not a plugin there.
  YamlMap? pluginFor(String platform) {
    final flutter = pubspec['flutter'];
    final plugin = flutter is YamlMap ? flutter['plugin'] : null;
    final platforms = plugin is YamlMap ? plugin['platforms'] : null;
    final spec = platforms is YamlMap ? platforms[platform] : null;
    return spec is YamlMap ? spec : null;
  }

  /// Whether the package has a native part on [platform].
  bool isNativeOn(String platform) {
    final flutter = pubspec['flutter'];
    final plugin = flutter is YamlMap ? flutter['plugin'] : null;
    final platforms = plugin is YamlMap ? plugin['platforms'] : null;
    final spec = pluginFor(platform);
    final legacy =
        plugin is YamlMap &&
        platforms == null &&
        plugin['pluginClass'] is String;
    return legacy ||
        (spec != null &&
            (spec['pluginClass'] is String ||
                spec['dartPluginClass'] is String ||
                spec['ffiPlugin'] == true));
  }
}

/// The packages a project needs at run time: its own, and the production
/// dependencies of each, without development dependencies or other workspace
/// members.
Future<List<ClosurePackage>> projectClosure(Directory project) async {
  final config = await findPackageConfig(project);
  if (config == null)
    throw StateError('Run flutter pub get before checking plugins');
  if (await config.length() > 4 * 1024 * 1024)
    throw StateError('Package config is too large');
  final Object? json = jsonDecode(await config.readAsString());
  if (json is! Map<String, Object?> || json['packages'] is! List<Object?>) {
    throw StateError('Invalid package config');
  }
  final packages = <String, Directory>{};
  for (final entry in json['packages'] as List<Object?>) {
    if (entry is! Map<String, Object?> ||
        entry['name'] is! String ||
        entry['rootUri'] is! String) {
      throw StateError('Invalid package config entry');
    }
    final uri = config.parent.uri.resolve(entry['rootUri'] as String);
    if (!uri.isScheme('file'))
      throw StateError('Packages must resolve to local files');
    final name = entry['name'] as String;
    if (packages.containsKey(name))
      throw StateError('Duplicate resolved package');
    packages[name] = Directory.fromUri(uri);
  }
  final result = <ClosurePackage>[];
  final parents = <String, Set<String>>{};
  final pending = <Directory>[project];
  final seen = <String>{};
  while (pending.isNotEmpty) {
    final directory = pending.removeLast();
    final yaml = await _pubspec(directory);
    final name = yaml['name'];
    if (name is! String) throw StateError('Package name missing');
    if (!seen.add(name)) continue;
    if (seen.length > 512) throw StateError('Too many resolved dependencies');
    result.add(ClosurePackage(name, directory, yaml));
    final dependencies = yaml['dependencies'];
    if (dependencies is! YamlMap) continue;
    for (final dependency in dependencies.entries) {
      final spec = dependency.value;
      if (spec is YamlMap && spec['sdk'] is String) continue;
      final resolved = packages[dependency.key];
      if (resolved == null)
        throw StateError(
          'Unresolved dependency ${dependency.key}. Run flutter pub get.',
        );
      pending.add(resolved);
      parents.putIfAbsent(dependency.key as String, () => {}).add(name);
    }
  }
  for (final package in result) {
    package.requiredBy.addAll(parents[package.name] ?? const {});
  }
  return result;
}

/// The packages the project itself lists that lead to [name], so that a missing
/// plugin can be traced to something the developer chose.
Set<String> directDependenciesLeadingTo(
  String name,
  List<ClosurePackage> closure,
) {
  final byName = {for (final package in closure) package.name: package};
  final root = closure.isEmpty ? null : closure.first;
  if (root == null) return {};
  final found = <String>{};
  final seen = <String>{};
  final pending = [name];
  while (pending.isNotEmpty) {
    final current = pending.removeLast();
    if (!seen.add(current)) continue;
    for (final parent in byName[current]?.requiredBy ?? const <String>{}) {
      if (parent == root.name) {
        found.add(current);
      } else {
        pending.add(parent);
      }
    }
  }
  return found;
}

/// Reads only the project's production dependency closure, not every workspace member.
Future<NativePluginManifest> projectPlugins(Directory project) async {
  final targets = <String, Map<String, String>>{'ios': {}, 'android': {}};
  for (final package in await projectClosure(project)) {
    for (final target in targets.keys) {
      if (!package.isNativeOn(target)) continue;
      final version = package.pubspec['version'];
      if (version is! String)
        throw StateError('Plugin ${package.name} needs a resolved version');
      targets[target]![package.name] = version;
    }
  }
  return NativePluginManifest.fromJson({
    'schemaVersion': 1,
    'platforms': targets,
  });
}

/// A plugin whose Dart part has to be registered when the app starts.
final class DartPlugin {
  const DartPlugin(this.package, this.className);
  final String package;
  final String className;
}

/// The plugins of [project] on [platform] that register a Dart class, in a
/// fixed order. The Flutter tool registers these from a generated file when it
/// builds an app; a host compiled another way has to do the same itself.
Future<List<DartPlugin>> dartPlugins(Directory project, String platform) async {
  final result = <DartPlugin>[];
  for (final package in await projectClosure(project)) {
    final className = package.pluginFor(platform)?['dartPluginClass'];
    if (className is! String) continue;
    if (!RegExp(r'^[A-Za-z_][A-Za-z0-9_]*$').hasMatch(className)) {
      throw StateError('Invalid plugin class in ${package.name}');
    }
    if (!File(
      '${package.directory.path}/lib/${package.name}.dart',
    ).existsSync()) {
      throw StateError(
        '${package.name} has no lib/${package.name}.dart to register',
      );
    }
    result.add(DartPlugin(package.name, className));
  }
  result.sort((a, b) => a.package.compareTo(b.package));
  return result;
}

/// Dart source that registers every Dart plugin of [plugins], as the Flutter
/// tool's generated registrant does. A plugin that fails to register is
/// reported and the others still register.
String registrantSource(List<DartPlugin> plugins) {
  final out = StringBuffer(
    '// Generated by runner_plugins.dart. Do not edit.\n'
    "import 'package:flutter/foundation.dart' show debugPrint;\n",
  );
  for (var i = 0; i < plugins.length; i++) {
    out.writeln(
      "import 'package:${plugins[i].package}/${plugins[i].package}.dart' as plugin$i;",
    );
  }
  out.writeln('\n/// Registers the Dart side of the runner\'s plugins.');
  out.writeln('void registerRunnerPlugins() {');
  for (var i = 0; i < plugins.length; i++) {
    final plugin = plugins[i];
    out.writeln('  try {');
    out.writeln('    plugin$i.${plugin.className}.registerWith();');
    out.writeln('  } catch (error) {');
    out.writeln(
      "    debugPrint('Could not register ${plugin.package}: \$error');",
    );
    out.writeln('  }');
  }
  out.writeln('}');
  return out.toString();
}
