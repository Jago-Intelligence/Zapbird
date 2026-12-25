import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import '../portable_path.dart';

/// What changed between two reads of the project.
final class ProjectChanges {
  const ProjectChanges(this.dart, this.structuralPaths);

  /// Dart files that were added or edited, as absolute paths.
  final List<String> dart;

  /// Files that changed in a way that needs a new build: one was removed, or
  /// a pubspec or asset changed.
  final List<String> structuralPaths;
  bool get structural => structuralPaths.isNotEmpty;
  bool get isEmpty => dart.isEmpty && !structural;
}

/// A cheap summary of the files that decide what the compiler produces. It
/// uses paths, sizes and modification times, so it can run every couple of
/// seconds.
final class ProjectFiles {
  ProjectFiles._(this._stamps);
  final Map<String, String> _stamps;

  static Future<ProjectFiles> read(Directory project) async {
    final root = _canonical(project);
    final stamps = <String, String>{};
    // The project itself: everything that can change the program, assets
    // included, apart from build output and platform folders.
    await for (final entity in root.list(recursive: false)) {
      await _visit(entity, stamps, topLevel: true);
    }
    // Other packages on disk, such as workspace members. Only their source
    // matters. The workspace folder itself is one of these and holds the whole
    // repository, so nothing but `lib` and the pubspec is looked at.
    for (final package in await _localPackages(root)) {
      final lib = Directory('${package.path}/lib');
      if (await lib.exists()) await _visit(lib, stamps, topLevel: false);
      final pubspec = File('${package.path}/pubspec.yaml');
      if (await pubspec.exists())
        await _visit(pubspec, stamps, topLevel: false);
    }
    final config = await findPackageConfig(root);
    if (config != null) {
      await _visit(config, stamps, topLevel: false);
      final lock = File('${config.parent.parent.path}/pubspec.lock');
      if (await lock.exists()) await _visit(lock, stamps, topLevel: false);
    }
    return ProjectFiles._(stamps);
  }

  static Directory _canonical(Directory directory) =>
      Directory(directory.absolute.uri.normalizePath().toFilePath());

  /// Every Dart file in the summary, as absolute paths.
  Iterable<String> get dartPaths =>
      _stamps.keys.where((path) => path.endsWith('.dart'));

  String get fingerprint {
    final paths = _stamps.keys.toList()..sort();
    return sha256
        .convert(utf8.encode(paths.map((p) => '$p|${_stamps[p]}').join('\n')))
        .toString();
  }

  /// A fingerprint of every summarized file outside [root]: the local packages
  /// the project is built with.
  String outsideFingerprint(String root) {
    final base = portablePath(root);
    final prefix = base.endsWith('/') ? base : '$base/';
    final paths = _stamps.keys.where((p) => !p.startsWith(prefix)).toList()
      ..sort();
    return sha256
        .convert(utf8.encode(paths.map((p) => '$p|${_stamps[p]}').join('\n')))
        .toString();
  }

  /// What differs from [accepted], the last state the program was built from.
  ProjectChanges changesSince(ProjectFiles accepted) {
    final dart = <String>[];
    final structural = <String>[];
    for (final entry in _stamps.entries) {
      if (accepted._stamps[entry.key] == entry.value) continue;
      if (entry.key.endsWith('.dart')) {
        dart.add(entry.key);
      } else if (!_ignorable(entry.key)) {
        structural.add(entry.key);
      }
    }
    for (final path in accepted._stamps.keys) {
      if (!_stamps.containsKey(path) && !_ignorable(path)) structural.add(path);
    }
    dart.sort();
    structural.sort();
    return ProjectChanges(dart, structural);
  }

  /// Files that never change the program.
  static bool _ignorable(String path) {
    final name = path.substring(path.lastIndexOf('/') + 1);
    return const {'.md', '.txt', '.iml', '.log'}.any(name.endsWith) ||
        name == 'analysis_options.yaml' ||
        name == '.gitignore' ||
        name == '.metadata' ||
        name == 'LICENSE';
  }
}

const _skipTop = {
  'build',
  '.dart_tool',
  '.flutter-plugins',
  '.flutter-plugins-dependencies',
  '.git',
  '.idea',
  '.vscode',
  'ios',
  'android',
  'macos',
  'windows',
  'linux',
  'web',
  'test',
  'node_modules',
};

Future<void> _visit(
  FileSystemEntity entity,
  Map<String, String> stamps, {
  required bool topLevel,
}) async {
  final name = entity.uri.pathSegments.lastWhere(
    (part) => part.isNotEmpty,
    orElse: () => '',
  );
  if (topLevel && _skipTop.contains(name)) return;
  if (entity is Link) return;
  if (entity is Directory) {
    await for (final child in entity.list(followLinks: false)) {
      await _visit(child, stamps, topLevel: false);
    }
    return;
  }
  if (entity is File) {
    final stat = await entity.stat();
    stamps[portablePath(entity.path)] =
        '${stat.size}|${stat.modified.microsecondsSinceEpoch}';
  }
}

/// The `lib` folders of the local packages whose source is part of the summary,
/// for a watcher that wants to hear about their edits at once.
Future<List<String>> localPackageLibraries(Directory project) async => [
  for (final package in await _localPackages(
    Directory(project.absolute.uri.normalizePath().toFilePath()),
  ))
    '${package.path}/lib',
]..sort();

bool _samePath(String a, String b) =>
    Platform.isWindows ? a.toLowerCase() == b.toLowerCase() : a == b;

/// True for a package that pub or Flutter installed, which nobody edits: one in
/// the pub cache (`~/.pub-cache`, or `%LOCALAPPDATA%\Pub\Cache` on Windows)
/// or inside the Flutter SDK. [path] has `/` between its parts.
bool isInstalledPackage(String path, {String? pubCache}) {
  final lower = '${path.toLowerCase()}/';
  final cache = pubCache ?? Platform.environment['PUB_CACHE'];
  if (cache != null && cache.isNotEmpty) {
    final root = portablePath(cache, windows: true).toLowerCase();
    if (lower.startsWith(root.endsWith('/') ? root : '$root/')) return true;
  }
  return lower.contains('/.pub-cache/') ||
      lower.contains('/pub/cache/') ||
      lower.contains('/bin/cache/') ||
      lower.contains('/flutter/packages/');
}

/// Dependencies that live on disk next to the project, such as workspace
/// packages. Their source changes the program too.
Future<Iterable<Directory>> _localPackages(Directory project) async {
  final config = await findPackageConfig(project);
  if (config == null) return const [];
  final Object? json;
  try {
    json = jsonDecode(await config.readAsString());
  } on FormatException {
    return const [];
  }
  if (json is! Map || json['packages'] is! List) return const [];
  final base = config.parent.uri;
  final found = <Directory>[];
  for (final entry in json['packages'] as List) {
    if (entry is! Map || entry['rootUri'] is! String) continue;
    final uri = base.resolve(entry['rootUri'] as String);
    if (!uri.isScheme('file')) continue;
    final path = portablePath(uri.toFilePath());
    final normalized = path.endsWith('/')
        ? path.substring(0, path.length - 1)
        : path;
    if (_samePath(normalized, portablePath(project.path)) ||
        isInstalledPackage(normalized)) {
      continue;
    }
    final directory = Directory(normalized);
    if (await directory.exists()) found.add(directory);
  }
  return found;
}

/// The project's `.dart_tool/package_config.json`, looking in parent folders
/// too, since workspace projects keep it at the workspace root.
Future<File?> findPackageConfig(Directory project) async {
  var directory = project.absolute;
  while (true) {
    final file = File('${directory.path}/.dart_tool/package_config.json');
    if (await file.exists()) return file;
    final parent = directory.parent;
    if (parent.path == directory.path) return null;
    directory = parent;
  }
}
