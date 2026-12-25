import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'package:crypto/crypto.dart';
import 'package:zapbird_protocol/zapbird_protocol.dart';
import '../portable_path.dart';

final class BytecodeHostException implements Exception {
  const BytecodeHostException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// The runner build that bytecode is compiled for.
///
/// Bytecode calls into the runner's Flutter and its bundled packages, so it
/// only runs on the build it was compiled against. This is that build as the
/// computer sees it: the pinned compiler, the compiled description of the host,
/// and the interface that lists what project code may call. It is read from the
/// folder the host preparation step writes, and every file is checked against
/// the hashes recorded there before anything is compiled.
final class BytecodeHost {
  BytecodeHost._({
    required this.digest,
    required this.runtime,
    required this.moduleCompiler,
    this.moduleCheck,
    this.renewsFields = false,
    required this.residentCompiler,
    required this.targetPlatform,
    required this.platform,
    required this.kernel,
    required this.interface,
    required this.packages,
    required this.bundled,
    required this.nativePackages,
    required this.plugins,
    required this.shared,
    this.sdkVersion,
  });

  /// The version of the installed SDK this host came from, if it came from one.
  final String? sdkVersion;

  /// Names this build. It changes whenever the host or its interface does.
  final String digest;
  final File runtime;

  /// The bytecode compiler, which marks each module's libraries with an id so
  /// that every edit of a project can be loaded next to the earlier ones.
  final File moduleCompiler;

  /// What it takes to try a module in a throwaway process before it is offered
  /// as an in-place patch. Absent in a host prepared without it, which then
  /// never patches.
  final ModuleCheck? moduleCheck;

  /// The patch compiler can give an existing field a new value.
  final bool renewsFields;

  /// The system this runner build is for: `ios` or `android`. Bytecode is built
  /// against one runner build, so a computer serves one platform at a time.
  final String targetPlatform;

  /// The compiler that stays running between saves and recompiles only what
  /// changed. It produces the same bytecode as [moduleCompiler].
  final File residentCompiler;
  final File platform;
  final File kernel;
  final File interface;

  /// The host's package configuration.
  final File packages;

  /// Bundled packages and the version compiled into the runner.
  final Map<String, String> bundled;

  /// The bundled packages that have native code in the runner, which a project
  /// may use.
  final List<String> nativePackages;

  /// The native plugins compiled into the runner, by platform.
  final NativePluginManifest plugins;

  /// Packages the runner already contains, which a project must use as they are
  /// there: Flutter, the bundled packages and what they pulled in.
  final Set<String> shared;

  static Future<BytecodeHost> open(Directory directory) async {
    final report = File('${directory.path}/report.json');
    if (!await report.exists()) {
      throw const BytecodeHostException(
        'The runner host folder has no report.json. Pass the folder written by the host preparation step.',
      );
    }
    final Object? json;
    try {
      json = jsonDecode(await report.readAsString());
    } on FormatException {
      throw const BytecodeHostException('The host report is not valid JSON.');
    }
    if (json is! Map<String, Object?> ||
        json['applicationCompatibilityProfile'] != true ||
        json['paths'] is! Map ||
        json['compilerArtifacts'] is! Map) {
      throw const BytecodeHostException(
        'This host was not prepared with the compatibility profile.',
      );
    }
    // A host prepared in place names files by absolute path. One packed for
    // installing names them from its own folder, so it can be moved.
    final base = directory.absolute.path;
    String place(String path) => isAbsolutePath(path) ? path : '$base/$path';
    final paths = (json['paths'] as Map).cast<String, Object?>();
    final dartBuild = place(_string(paths['dartBuild']));
    final engineBuild = place(_string(paths['engineBuild']));
    final expected = {
      for (final entry
          in (json['compilerArtifacts'] as Map).cast<String, Object?>().entries)
        place(entry.key): entry.value,
    };
    final host = File('${directory.path}/host-no-aot.dill');
    final interface = File('${directory.path}/sources/dynamic_interface.yaml');
    final packages = File('${directory.path}/packages.json');
    // The files are checked at once, and a file seen unchanged since it last
    // matched is not read again.
    final cache = await VerifiedFiles.load();
    await Future.wait([
      for (final entry in expected.entries)
        _verify(File(entry.key), entry.value, 'compiler file', cache),
      _verify(host, json['hostImportHash'], 'host description', cache),
      _verify(interface, json['dynamicInterfaceHash'], 'interface', cache),
      _verify(
        packages,
        json['packageConfigHash'],
        'package configuration',
        cache,
      ),
    ]);
    await cache.save();
    // A Windows build names it with .exe; an SDK packed elsewhere does not.
    final plainRuntime = '$dartBuild/dartaotruntime_product';
    final runtime = File(
      Platform.isWindows && File('$plainRuntime.exe').existsSync()
          ? '$plainRuntime.exe'
          : plainRuntime,
    );
    final moduleCompiler = File(place(_string(json['moduleCompiler'])));
    if (json['residentCompiler'] == null) {
      throw const BytecodeHostException(
        'This host has no resident compiler. Prepare the host again with the current tooling.',
      );
    }
    final residentCompiler = File(place(_string(json['residentCompiler'])));
    final check = json['moduleValidator'];
    final moduleCheck = check is Map
        ? ModuleCheck(
            host: File(place(_string(check['host']))),
            engine: File(place(_string(check['engine']))),
            icu: File(place(_string(check['icu']))),
            snapshot: File(place(_string(check['snapshot']))),
            assets: Directory(
              place(_string(check['assets'] ?? check['snapshot'])),
            ).parent,
          )
        : null;
    final platform = File(
      '$engineBuild/flutter_patched_sdk/platform_strong.dill',
    );
    // Compared with the same slashes, as Windows mixes both.
    final pinned = {for (final key in expected.keys) portablePath(key)};
    for (final file in [
      runtime,
      moduleCompiler,
      residentCompiler,
      platform,
      ...?moduleCheck?.files,
    ]) {
      if (!pinned.contains(portablePath(file.path))) {
        throw BytecodeHostException(
          'The host report does not pin ${baseName(file.path)}.',
        );
      }
    }
    final bundled = <String, String>{};
    final nativePackages = <String>[];
    final packagesReport = json['bundledPackages'];
    if (packagesReport is Map) {
      for (final entry in packagesReport.entries) {
        final value = entry.value;
        final version = value is Map ? value['version'] : null;
        if (entry.key is String && version is String) {
          bundled[entry.key as String] = version;
          if (value is Map && value['kind'] == 'native') {
            nativePackages.add(entry.key as String);
          }
        }
      }
    }
    final target = json['targetPlatform'] ?? 'ios';
    if (target is! String || !const {'ios', 'android'}.contains(target)) {
      throw const BytecodeHostException(
        'The host report names a platform that is not ios or android.',
      );
    }
    final targetPlatform = target;
    final NativePluginManifest plugins;
    try {
      plugins = NativePluginManifest.fromJson(json['nativePlugins']);
    } on ContractException {
      throw const BytecodeHostException(
        'The host report has no list of native plugins. Prepare the host again.',
      );
    }
    final shared = <String>{...bundled.keys};
    final extra = json['transitiveLibraries'];
    if (extra is List) {
      for (final library in extra) {
        final match = library is String
            ? RegExp(r'^package:([a-z0-9_]+)/').firstMatch(library)
            : null;
        if (match != null) shared.add(match.group(1)!);
      }
    }
    return BytecodeHost._(
      digest: sha256
          .convert(
            utf8.encode(
              '${json['hostImportHash']}:${json['dynamicInterfaceHash']}',
            ),
          )
          .toString(),
      runtime: runtime,
      moduleCompiler: moduleCompiler,
      moduleCheck: moduleCheck,
      renewsFields: json['patchFieldValues'] == true,
      residentCompiler: residentCompiler,
      targetPlatform: targetPlatform,
      platform: platform,
      kernel: host,
      interface: interface,
      packages: packages,
      bundled: Map.unmodifiable(bundled),
      nativePackages: List.unmodifiable(nativePackages),
      plugins: plugins,
      shared: Set.unmodifiable(shared),
      sdkVersion: await _sdkVersion(directory),
    );
  }

  /// Whether [name] is one the runner already contains, which includes
  /// Flutter's own packages.
  bool isShared(String name) =>
      shared.contains(name) ||
      name == 'flutter' ||
      name.startsWith('flutter_') ||
      name == 'sky_engine' ||
      name == 'dynamic_modules';
}

String _string(Object? value) {
  if (value is! String || value.isEmpty) {
    throw const BytecodeHostException('The host report is incomplete.');
  }
  return value;
}

Future<void> _verify(
  File file,
  Object? expected,
  String what, [
  VerifiedFiles? cache,
]) async {
  if (expected is! String || !RegExp(r'^[a-f0-9]{64}$').hasMatch(expected)) {
    throw BytecodeHostException('The host report has no hash for the $what.');
  }
  final stat = await file.stat();
  if (stat.type == FileSystemEntityType.notFound) {
    throw BytecodeHostException('The $what is missing: ${file.path}');
  }
  // A file whose size, modification time and change time are as they were when
  // it last matched is not read again. On Windows the change time is the
  // creation time, which a program can set, so there a file swapped in place
  // with its size and time kept would pass. That takes write access to the SDK
  // folder, which could also replace zapbird itself. Reading about 225 MB
  // on every start cost seconds there, twice.
  if (cache != null && cache.matches(file.absolute.path, stat, expected)) {
    return;
  }
  final actual = await _hashOf(file.path);
  if (actual != expected) {
    throw BytecodeHostException(
      'The $what changed since the host was prepared. Prepare the host again.',
    );
  }
  cache?.remember(file.absolute.path, stat, expected);
}

/// The SHA-256 of a file, read on another isolate so that the files of a host
/// are hashed on as many cores as there are. One thread did them one after the
/// other, which was most of the time a first start took.
Future<String> _hashOf(String path) async {
  try {
    return await Isolate.run(
      () async => (await sha256.bind(File(path).openRead()).first).toString(),
    );
  } on Object {
    return (await sha256.bind(File(path).openRead()).first).toString();
  }
}

/// Files whose hash was checked, with what they looked like then.
///
/// A file is read again whenever its size, modification time or change time
/// differs, or it is checked against another hash. The change time is set by the
/// system on every write and cannot be put back by a program, so an edited file
/// is always hashed again. The list lives in `$ZAPBIRD_HOME/cache` (else
/// `~/.zapbird/cache`), next to the SDKs it describes.
final class VerifiedFiles {
  VerifiedFiles._(this._file, this._entries);
  final File? _file;
  final Map<String, String> _entries;
  bool _changed = false;

  /// Where the list is kept; null keeps it in memory only.
  static File? location([Map<String, String>? environment]) {
    final env = environment ?? Platform.environment;
    final home = env['ZAPBIRD_HOME'];
    final user = env['HOME'] ?? env['USERPROFILE'];
    final root = home != null && home.isNotEmpty
        ? home
        : user == null || user.isEmpty
        ? null
        : '$user/.zapbird';
    return root == null ? null : File('$root/cache/verified-files.json');
  }

  static final _memory = <String, String>{};

  /// Where [load] keeps the list. Tests point it somewhere temporary.
  static File? Function() storage = location;

  static Future<VerifiedFiles> load([File? file]) async {
    final where = file ?? storage();
    final entries = <String, String>{..._memory};
    if (where != null) {
      try {
        final json = jsonDecode(await where.readAsString());
        if (json is Map) {
          for (final entry in json.entries) {
            if (entry.key is String && entry.value is String) {
              entries[entry.key as String] = entry.value as String;
            }
          }
        }
      } on Object {
        // No list yet, or an unreadable one: every file is hashed.
      }
    }
    return VerifiedFiles._(where, entries);
  }

  static String _fingerprint(FileStat stat, String hash) =>
      '${stat.size}:${stat.modified.microsecondsSinceEpoch}:'
      '${stat.changed.microsecondsSinceEpoch}:$hash';

  bool matches(String path, FileStat stat, String hash) =>
      _entries[path] == _fingerprint(stat, hash);

  void remember(String path, FileStat stat, String hash) {
    final value = _fingerprint(stat, hash);
    _memory[path] = value;
    if (_entries[path] != value) {
      _entries[path] = value;
      _changed = true;
    }
  }

  Future<void> save() async {
    final where = _file;
    if (!_changed || where == null) return;
    try {
      await where.parent.create(recursive: true);
      // Only files kept next to the list, the installed SDKs, are written
      // down; anything else is remembered for this run only.
      final home = where.parent.parent.absolute.path;
      final kept = {
        for (final entry in _entries.entries)
          if (relativeTo(entry.key, home) != null) entry.key: entry.value,
      };
      final temporary = File('${where.path}.$pid.tmp');
      await temporary.writeAsString(jsonEncode(kept));
      await temporary.rename(where.path);
      _changed = false;
    } on Object {
      // Only speed is lost: the files are hashed again next time.
    }
  }
}

Future<String?> _sdkVersion(Directory directory) async {
  final file = File('${directory.path}/sdk.json');
  if (!await file.exists()) return null;
  try {
    final json = jsonDecode(await file.readAsString());
    final version = json is Map ? json['version'] : null;
    return version is String ? version : null;
  } on FormatException {
    return null;
  }
}

/// The files of the module check: a native host that starts an engine, the
/// engine, its data and the app it runs.
final class ModuleCheck {
  const ModuleCheck({
    required this.host,
    required this.engine,
    required this.icu,
    required this.snapshot,
    required this.assets,
  });
  final File host;
  final File engine;
  final File icu;
  final File snapshot;

  /// A folder for the engine's assets, which the check has none of.
  final Directory assets;

  Iterable<File> get files => [host, engine, icu, snapshot];

  /// The command line that loads the modules at [paths] in order.
  List<String> arguments(List<String> paths) => [
    engine.path,
    assets.path,
    icu.path,
    snapshot.path,
    ...paths,
  ];
}
