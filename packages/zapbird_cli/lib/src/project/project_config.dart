import 'dart:convert';
import 'dart:io';
import 'package:yaml/yaml.dart';
import 'package:yaml_edit/yaml_edit.dart';
import 'permission_catalog.dart';
import 'platform_files.dart';

/// The file name in the project root.
const configFileName = 'zapbird.yaml';

/// Starts every reason Zapbird writes, so one nobody replaced is found.
const reasonPlaceholder = 'TODO:';

final class ConfigException implements Exception {
  const ConfigException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// One permission as `zapbird.yaml` lists it.
final class ConfiguredPermission {
  const ConfiguredPermission(this.spec, {this.reason, this.usedBy = const []});
  final PermissionSpec spec;
  final String? reason;
  final List<String> usedBy;
  bool get placeholder =>
      spec.needsReason &&
      (reason == null ||
          reason!.trim().isEmpty ||
          reason!.trim().startsWith(reasonPlaceholder));
}

/// `zapbird.yaml`, read.
final class ProjectConfig {
  const ProjectConfig({
    this.name,
    this.permissions = const {},
    this.iosExtra = const {},
    this.androidExtra = const [],
    this.unknown = const [],
  });

  /// The name under the app icon, when the file sets one.
  final String? name;
  final Map<String, ConfiguredPermission> permissions;

  /// Extra Info.plist entries: strings, booleans or lists of strings.
  final Map<String, Object> iosExtra;

  /// Extra `android.permission.*` names.
  final List<String> androidExtra;

  /// Permission names the file lists that Zapbird does not know.
  final List<String> unknown;

  static Future<ProjectConfig?> read(Directory project) async {
    final file = File('${project.path}/$configFileName');
    if (!await file.exists()) return null;
    return parse(await file.readAsString());
  }

  static ProjectConfig parse(String text) {
    final Object? root;
    try {
      root = loadYaml(text);
    } on YamlException catch (error) {
      throw ConfigException(
        '$configFileName is not valid YAML: ${error.message}',
      );
    }
    if (root == null) return const ProjectConfig();
    if (root is! Map) {
      throw const ConfigException('$configFileName must be a map of settings.');
    }
    final version = root['version'];
    if (version != null && version != 1) {
      throw ConfigException(
        '$configFileName is version $version; this zapbird reads version 1.',
      );
    }
    String? name;
    final app = root['app'];
    if (app is Map && app['name'] != null) {
      if (app['name'] is! String) {
        throw const ConfigException('app.name must be text.');
      }
      name = (app['name'] as String).trim();
      if (name.isEmpty) name = null;
    }
    final permissions = <String, ConfiguredPermission>{};
    final unknown = <String>[];
    final listed = root['permissions'];
    if (listed != null && listed is! Map) {
      throw const ConfigException('permissions must be a map, one entry each.');
    }
    if (listed is Map) {
      for (final entry in listed.entries) {
        final id = '${entry.key}';
        final spec = PermissionCatalog.byId(id);
        if (spec == null) {
          unknown.add(id);
          continue;
        }
        final value = entry.value;
        String? reason;
        var usedBy = const <String>[];
        if (value is Map) {
          if (value['reason'] != null) reason = '${value['reason']}';
          final users = value['used_by'];
          if (users is List) usedBy = [for (final u in users) '$u'];
        } else if (value is String) {
          reason = value;
        } else if (value != null && value != true) {
          throw ConfigException(
            'permissions.$id must be a map with a reason, or true.',
          );
        }
        permissions[id] = ConfiguredPermission(
          spec,
          reason: reason,
          usedBy: usedBy,
        );
      }
    }
    final iosExtra = <String, Object>{};
    final ios = root['ios'];
    if (ios is Map && ios['info_plist'] is Map) {
      for (final entry in (ios['info_plist'] as Map).entries) {
        final value = entry.value;
        if (value is String || value is bool) {
          iosExtra['${entry.key}'] = value as Object;
        } else if (value is List && value.every((v) => v is String)) {
          iosExtra['${entry.key}'] = [for (final v in value) v as String];
        } else {
          throw ConfigException(
            'ios.info_plist.${entry.key} must be text, true/false or a list of text.',
          );
        }
      }
    }
    final androidExtra = <String>[];
    final android = root['android'];
    if (android is Map && android['permissions'] is List) {
      for (final p in android['permissions'] as List) {
        androidExtra.add('$p'.contains('.') ? '$p' : 'android.permission.$p');
      }
    }
    return ProjectConfig(
      name: name,
      permissions: permissions,
      iosExtra: iosExtra,
      androidExtra: androidExtra,
      unknown: unknown,
    );
  }
}

/// The packages the project's own code imports, among those it depends on.
Future<Set<String>> importedPackages(Directory project) async {
  final pubspec = File('${project.path}/pubspec.yaml');
  if (!await pubspec.exists()) return {};
  final Object? spec;
  try {
    spec = loadYaml(await pubspec.readAsString());
  } on YamlException {
    return {};
  }
  if (spec is! Map) return {};
  final own = spec['name'];
  final depends = <String>{
    if (spec['dependencies'] is Map)
      for (final key in (spec['dependencies'] as Map).keys) '$key',
  };
  final found = <String>{};
  final pattern = RegExp(
    r'''^\s*(?:import|export)\s+['"]package:([a-z0-9_]+)/''',
    multiLine: true,
  );
  for (final folder in ['lib', 'bin']) {
    final dir = Directory('${project.path}/$folder');
    if (!await dir.exists()) continue;
    await for (final entity in dir.list(recursive: true, followLinks: false)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      final String text;
      try {
        text = await entity.readAsString();
      } on Object {
        continue;
      }
      for (final match in pattern.allMatches(text)) {
        final name = match.group(1)!;
        if (name != own && depends.contains(name)) found.add(name);
      }
    }
  }
  return found;
}

/// The permissions [packages] need, each with the packages that need it.
Map<String, List<String>> neededPermissions(Set<String> packages) {
  final needed = <String, List<String>>{};
  for (final package in packages.toList()..sort()) {
    for (final id in PermissionCatalog.packages[package] ?? const <String>[]) {
      (needed[id] ??= []).add(package);
    }
  }
  return needed;
}

String _yamlString(String text) => jsonEncode(text);

String _placeholder(PermissionSpec spec) =>
    '$reasonPlaceholder say why your app uses ${spec.title}'
    '${spec.example == null ? '' : ', e.g. ${spec.example}'}';

/// The reason already in the project's Info.plist for [spec], if there is one.
String? _existingReason(InfoPlist? plist, PermissionSpec spec) {
  if (plist == null) return null;
  for (final key in spec.iosUsageKeys) {
    final value = plist.string(key);
    if (value != null && value.trim().isNotEmpty) return value;
  }
  return null;
}

/// What `init` and `start` did to `zapbird.yaml`.
final class ConfigUpdate {
  const ConfigUpdate({this.created = false, this.added = const []});
  final bool created;

  /// Permissions that were added because new code needs them.
  final List<String> added;
  bool get changed => created || added.isNotEmpty;
}

/// Writes `zapbird.yaml` for a project that has none, from the packages its
/// code imports. Reasons already in its Info.plist are kept.
Future<ConfigUpdate> createConfig(
  Directory project, {
  bool force = false,
}) async {
  final file = File('${project.path}/$configFileName');
  if (await file.exists() && !force) {
    return updateConfig(project);
  }
  final needed = neededPermissions(await importedPackages(project));
  final plist = await _readPlist(project);
  final buffer = StringBuffer()
    ..writeln('# Zapbird settings for your own app build.')
    ..writeln('#')
    ..writeln(
      '# While you develop, the Zapbird runner already has every permission, so',
    )
    ..writeln(
      '# nothing here changes the preview. Before you build for the App Store or',
    )
    ..writeln('# Google Play, run:')
    ..writeln(
      '#   zapbird config apply   writes these into Info.plist and AndroidManifest.xml',
    )
    ..writeln('#   zapbird config check   lists what is still missing')
    ..writeln(
      '# zapbird start adds a permission here when your code starts using a',
    )
    ..writeln(
      '# package that needs one. Write each reason for your users: iOS shows it',
    )
    ..writeln('# when it asks, and Apple rejects vague ones.')
    ..writeln('version: 1')
    ..writeln()
    ..writeln('app:')
    ..writeln(
      '  # The name under the app icon. Leave it out to keep the one in the project.',
    )
    ..writeln('  # name: My App')
    ..writeln();
  if (needed.isEmpty) {
    buffer.writeln('permissions: {}');
  } else {
    buffer.writeln('permissions:');
    for (final id in needed.keys.toList()..sort()) {
      final spec = PermissionCatalog.byId(id)!;
      buffer
        ..writeln('  $id:')
        ..writeln('    used_by: [${needed[id]!.join(', ')}]');
      if (spec.needsReason) {
        final reason = _existingReason(plist, spec) ?? _placeholder(spec);
        buffer.writeln('    reason: ${_yamlString(reason)}');
      }
    }
  }
  buffer
    ..writeln()
    ..writeln('# Anything else, written into the files as it is:')
    ..writeln('# ios:')
    ..writeln('#   info_plist:')
    ..writeln('#     LSApplicationQueriesSchemes: [https]')
    ..writeln('# android:')
    ..writeln('#   permissions: [WAKE_LOCK]');
  await file.writeAsString(buffer.toString());
  return ConfigUpdate(created: true, added: needed.keys.toList()..sort());
}

/// Adds to `zapbird.yaml` the permissions newly imported packages need, and
/// keeps each entry's `used_by` current. Nothing is removed, and the file's
/// comments and layout stay.
Future<ConfigUpdate> updateConfig(Directory project) async {
  final file = File('${project.path}/$configFileName');
  if (!await file.exists()) return createConfig(project);
  final text = await file.readAsString();
  final config = ProjectConfig.parse(text);
  final needed = neededPermissions(await importedPackages(project));
  final editor = YamlEditor(text);
  final root = loadYaml(text);
  if (root is! Map) {
    throw const ConfigException('$configFileName must be a map of settings.');
  }
  final plist = await _readPlist(project);
  final added = <String>[];
  // yaml_edit cannot insert a one-line list inside a new block entry, so each
  // entry goes in as a block map first and its list is set after.
  for (final id in needed.keys.toList()..sort()) {
    final users = needed[id]!;
    final present = config.permissions[id];
    final listed = (loadYaml(editor.toString()) as Map)['permissions'];
    if (present == null) {
      final spec = PermissionCatalog.byId(id)!;
      if (listed is Map && listed.isNotEmpty) {
        editor.update(['permissions', id], {'used_by': ''});
      } else {
        editor.update(
          ['permissions'],
          wrapAsYamlNode({
            id: {'used_by': ''},
          }, collectionStyle: CollectionStyle.BLOCK),
        );
      }
      editor.update([
        'permissions',
        id,
        'used_by',
      ], wrapAsYamlNode(users, collectionStyle: CollectionStyle.FLOW));
      if (spec.needsReason) {
        editor.update([
          'permissions',
          id,
          'reason',
        ], _existingReason(plist, spec) ?? _placeholder(spec));
      }
      added.add(id);
    } else if (!present.usedBy.toSet().containsAll(users) &&
        listed is Map &&
        listed[id] is Map) {
      final merged = {...present.usedBy, ...users}.toList()..sort();
      editor.update([
        'permissions',
        id,
        'used_by',
      ], wrapAsYamlNode(merged, collectionStyle: CollectionStyle.FLOW));
    }
  }
  final updated = editor.toString();
  if (updated != text) await file.writeAsString(updated);
  return ConfigUpdate(added: added);
}

Future<InfoPlist?> _readPlist(Directory project) async {
  final file = File('${project.path}/$iosPlistPath');
  if (!await file.exists()) return null;
  return InfoPlist(await file.readAsString());
}

const iosPlistPath = 'ios/Runner/Info.plist';
const androidManifestPath = 'android/app/src/main/AndroidManifest.xml';
const _statePath = '.dart_tool/zapbird/applied.json';

/// What the platform files should hold for [config].
final class _Wanted {
  final strings = <String, String>{};
  final bools = <String, bool>{};
  final arrays = <String, Set<String>>{};
  final android = <String>{};
  String? label;
}

_Wanted _wanted(ProjectConfig config) {
  final wanted = _Wanted();
  for (final permission in config.permissions.values) {
    final spec = permission.spec;
    if (permission.reason != null && !permission.placeholder) {
      for (final key in spec.iosUsageKeys) {
        wanted.strings[key] = permission.reason!;
      }
    }
    if (spec.iosBackgroundModes.isNotEmpty) {
      (wanted.arrays['UIBackgroundModes'] ??= {}).addAll(
        spec.iosBackgroundModes,
      );
    }
    wanted.android.addAll(spec.android);
  }
  for (final entry in config.iosExtra.entries) {
    final value = entry.value;
    if (value is String) wanted.strings[entry.key] = value;
    if (value is bool) wanted.bools[entry.key] = value;
    if (value is List<String>) {
      (wanted.arrays[entry.key] ??= {}).addAll(value);
    }
  }
  wanted.android.addAll(config.androidExtra);
  if (config.name != null) {
    wanted.strings['CFBundleDisplayName'] = config.name!;
    wanted.label = config.name;
  }
  return wanted;
}

/// One line of what `apply` did or `check` found.
final class ConfigFinding {
  const ConfigFinding(this.level, this.message);
  final FindingLevel level;
  final String message;
}

enum FindingLevel { ok, changed, note, fail }

/// What apply wrote last time, so it can tell its own values from ones a
/// person typed, and take back only what it added.
final class _AppliedState {
  _AppliedState(
    this.strings,
    this.bools,
    this.arrays,
    this.android,
    this.label,
  );
  final Map<String, String> strings;
  final Map<String, bool> bools;
  final Map<String, Set<String>> arrays;
  final Set<String> android;
  String? label;

  static Future<_AppliedState> read(Directory project) async {
    try {
      final json = jsonDecode(
        await File('${project.path}/$_statePath').readAsString(),
      );
      if (json is Map) {
        return _AppliedState(
          {
            for (final e in (json['strings'] as Map? ?? {}).entries)
              '${e.key}': '${e.value}',
          },
          {
            for (final e in (json['bools'] as Map? ?? {}).entries)
              '${e.key}': e.value == true,
          },
          {
            for (final e in (json['arrays'] as Map? ?? {}).entries)
              '${e.key}': {for (final v in e.value as List) '$v'},
          },
          {for (final v in json['android'] as List? ?? []) '$v'},
          json['label'] as String?,
        );
      }
    } on Object {
      // Nothing applied yet.
    }
    return _AppliedState({}, {}, {}, {}, null);
  }

  Future<void> write(Directory project) async {
    final file = File('${project.path}/$_statePath');
    await file.parent.create(recursive: true);
    await file.writeAsString(
      const JsonEncoder.withIndent('  ').convert({
        'strings': strings,
        'bools': bools,
        'arrays': {
          for (final e in arrays.entries) e.key: e.value.toList()..sort(),
        },
        'android': android.toList()..sort(),
        'label': label,
      }),
    );
  }
}

/// Writes `zapbird.yaml` into the platform files, or with [dryRun] only
/// reports what it would change.
///
/// A value in a platform file that differs from both the YAML and what apply
/// wrote last time was typed by a person. It is left as it is and reported,
/// unless [force] is set.
Future<List<ConfigFinding>> applyConfig(
  Directory project, {
  bool force = false,
  bool dryRun = false,
}) async {
  final config = await ProjectConfig.read(project);
  if (config == null) {
    throw const ConfigException(
      'This project has no $configFileName. Create it with zapbird init.',
    );
  }
  final wanted = _wanted(config);
  final state = await _AppliedState.read(project);
  final findings = <ConfigFinding>[];
  void say(FindingLevel level, String message) =>
      findings.add(ConfigFinding(level, message));

  for (final permission in config.permissions.values) {
    if (permission.placeholder) {
      say(
        FindingLevel.fail,
        'permissions.${permission.spec.id}.reason is still a placeholder. Write why your app uses ${permission.spec.title}; it is left out of Info.plist until then.',
      );
    }
  }
  for (final id in config.unknown) {
    say(
      FindingLevel.note,
      'permissions.$id is not a permission zapbird knows; it is ignored. Use ios.info_plist or android.permissions for it.',
    );
  }

  final plistFile = File('${project.path}/$iosPlistPath');
  if (await plistFile.exists()) {
    final plist = InfoPlist(await plistFile.readAsString());
    final before = plist.text;
    for (final entry in wanted.strings.entries) {
      final current = plist.string(entry.key);
      if (current == entry.value) continue;
      final ours =
          current == null ||
          current == state.strings[entry.key] ||
          (entry.key == 'CFBundleDisplayName' &&
              _defaultNames(project).contains(current));
      if (!ours && !force) {
        say(
          FindingLevel.fail,
          'Info.plist ${entry.key} was changed by hand ("$current"). Put the text you want in $configFileName, or run zapbird config apply --force.',
        );
        continue;
      }
      plist.setString(entry.key, entry.value);
      state.strings[entry.key] = entry.value;
      say(FindingLevel.changed, 'Info.plist: set ${entry.key}');
    }
    for (final entry in wanted.bools.entries) {
      if (plist.boolean(entry.key) == entry.value) continue;
      plist.setBool(entry.key, entry.value);
      state.bools[entry.key] = entry.value;
      say(FindingLevel.changed, 'Info.plist: set ${entry.key}');
    }
    for (final entry in wanted.arrays.entries) {
      final current = plist.array(entry.key) ?? <String>[];
      final missing = entry.value.where((v) => !current.contains(v)).toList();
      if (missing.isEmpty) continue;
      plist.setArray(entry.key, [...current, ...missing]);
      (state.arrays[entry.key] ??= {}).addAll(missing);
      say(
        FindingLevel.changed,
        'Info.plist: added ${missing.join(', ')} to ${entry.key}',
      );
    }
    // Take back what apply added earlier and the YAML no longer asks for.
    for (final key in state.strings.keys.toList()) {
      if (wanted.strings.containsKey(key)) continue;
      if (plist.string(key) == state.strings[key]) {
        plist.remove(key);
        say(FindingLevel.changed, 'Info.plist: removed $key');
      }
      state.strings.remove(key);
    }
    for (final key in state.bools.keys.toList()) {
      if (wanted.bools.containsKey(key)) continue;
      if (plist.boolean(key) == state.bools[key]) {
        plist.remove(key);
        say(FindingLevel.changed, 'Info.plist: removed $key');
      }
      state.bools.remove(key);
    }
    for (final key in state.arrays.keys.toList()) {
      final keep = wanted.arrays[key] ?? {};
      final drop = state.arrays[key]!.where((v) => !keep.contains(v)).toSet();
      if (drop.isEmpty) continue;
      final current = plist.array(key) ?? [];
      final left = current.where((v) => !drop.contains(v)).toList();
      if (left.isEmpty) {
        plist.removeArray(key);
      } else {
        plist.setArray(key, left);
      }
      state.arrays[key]!.removeAll(drop);
      say(
        FindingLevel.changed,
        'Info.plist: removed ${drop.join(', ')} from $key',
      );
    }
    if (plist.text != before && !dryRun) {
      await plistFile.writeAsString(plist.text);
    }
  } else {
    say(FindingLevel.note, 'No $iosPlistPath, so iOS was skipped.');
  }

  final manifestFile = File('${project.path}/$androidManifestPath');
  if (await manifestFile.exists()) {
    final manifest = AndroidManifest(await manifestFile.readAsString());
    final before = manifest.text;
    final present = manifest.permissions;
    for (final name in wanted.android.toList()..sort()) {
      if (present.contains(name)) continue;
      manifest.addPermission(name);
      state.android.add(name);
      say(
        FindingLevel.changed,
        'AndroidManifest.xml: added ${name.split('.').last}',
      );
    }
    for (final name in state.android.toList()) {
      if (wanted.android.contains(name)) continue;
      manifest.removePermission(name);
      state.android.remove(name);
      say(
        FindingLevel.changed,
        'AndroidManifest.xml: removed ${name.split('.').last}',
      );
    }
    final label = wanted.label;
    if (label != null && manifest.label != label) {
      final ours = manifest.label == null || manifest.label == state.label;
      if (ours || force || manifest.label == _defaultLabel(project)) {
        manifest.setLabel(label);
        state.label = label;
        say(FindingLevel.changed, 'AndroidManifest.xml: set the app name');
      } else {
        say(
          FindingLevel.fail,
          'AndroidManifest.xml android:label was changed by hand ("${manifest.label}"). Set app.name in $configFileName, or run zapbird config apply --force.',
        );
      }
    }
    if (manifest.text != before && !dryRun) {
      await manifestFile.writeAsString(manifest.text);
    }
  } else {
    say(FindingLevel.note, 'No $androidManifestPath, so Android was skipped.');
  }
  if (!dryRun) await state.write(project);
  return findings;
}

/// The label `flutter create` writes, which is the package name.
/// The names `flutter create` gives an app: the package name, and on iOS the
/// same in title case, `my_app` as `My App`.
Set<String> _defaultNames(Directory project) {
  final name = _defaultLabel(project);
  if (name == null) return {};
  final title = name
      .split('_')
      .where((w) => w.isNotEmpty)
      .map((w) => '${w[0].toUpperCase()}${w.substring(1)}')
      .join(' ');
  return {name, title};
}

String? _defaultLabel(Directory project) {
  try {
    final spec = loadYaml(
      File('${project.path}/pubspec.yaml').readAsStringSync(),
    );
    final name = spec is Map ? spec['name'] : null;
    return name is String ? name : null;
  } on Object {
    return null;
  }
}

/// Everything a store build of the project still needs: platform files that do
/// not match `zapbird.yaml`, reasons nobody wrote, packages whose permissions
/// are not listed, and setup only the developer can do. Nothing is changed.
Future<List<ConfigFinding>> checkConfig(Directory project) async {
  final config = await ProjectConfig.read(project);
  if (config == null) {
    return const [
      ConfigFinding(
        FindingLevel.fail,
        'No $configFileName. Create it with zapbird init, then run zapbird config apply.',
      ),
    ];
  }
  final findings = <ConfigFinding>[];
  void say(FindingLevel level, String message) =>
      findings.add(ConfigFinding(level, message));
  final imported = await importedPackages(project);
  final needed = neededPermissions(imported);
  for (final entry in needed.entries) {
    if (!config.permissions.containsKey(entry.key)) {
      say(
        FindingLevel.fail,
        '${entry.value.join(', ')} needs ${entry.key}, which $configFileName does not list. Run zapbird init to add it.',
      );
    }
  }
  for (final permission in config.permissions.values) {
    final id = permission.spec.id;
    if (!needed.containsKey(id) && permission.usedBy.isNotEmpty) {
      say(
        FindingLevel.note,
        '$id is listed but no code imports ${permission.usedBy.join(' or ')} any more. Remove it if your app no longer needs it.',
      );
    }
  }
  // What apply would change is what is out of date.
  final pending = await applyConfig(project, dryRun: true);
  var outOfDate = false;
  for (final finding in pending) {
    if (finding.level == FindingLevel.changed) {
      outOfDate = true;
    } else {
      findings.add(finding);
    }
  }
  if (outOfDate) {
    say(
      FindingLevel.fail,
      'Info.plist or AndroidManifest.xml does not match $configFileName. Run zapbird config apply.',
    );
  }
  for (final permission in config.permissions.values) {
    for (final step in permission.spec.manual) {
      say(FindingLevel.note, step);
    }
  }
  for (final setup in PermissionCatalog.setup) {
    if (!imported.contains(setup.package)) continue;
    final missing = [
      for (final path in setup.files)
        if (!File('${project.path}/$path').existsSync()) path,
    ];
    if (missing.isNotEmpty) {
      say(
        FindingLevel.fail,
        '${setup.package}: missing ${missing.join(' and ')}. ${setup.steps.first}',
      );
    } else {
      for (final step in setup.steps) {
        say(FindingLevel.note, '${setup.package}: $step');
      }
    }
  }
  if (!findings.any((f) => f.level == FindingLevel.fail)) {
    findings.insert(
      0,
      ConfigFinding(
        FindingLevel.ok,
        'Info.plist and AndroidManifest.xml match $configFileName.',
      ),
    );
  }
  return findings;
}
