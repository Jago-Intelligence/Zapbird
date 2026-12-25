import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

import '../portable_path.dart';
import 'bytecode_host.dart';

/// An installed host SDK: the pinned compiler and the description of one runner
/// build, kept where every project on this computer can use it.
final class InstalledSdk {
  const InstalledSdk(this.name, this.directory, this.version, this.host);
  final String name;
  final Directory directory;
  final String version;

  /// The runner build this SDK compiles for.
  final String host;
}

final class SdkException implements Exception {
  const SdkException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Installs and finds host SDKs under one folder (`~/.zapbird/sdk` by default).
final class SdkStore {
  SdkStore(
    this.root, {
    this.maxUnpackedBytes = defaultMaxUnpackedBytes,
    this.maxEntries = defaultMaxEntries,
  });

  /// The folder SDKs are installed under: `$ZAPBIRD_HOME/sdk`, else
  /// `~/.zapbird/sdk`.
  factory SdkStore.standard([Map<String, String>? environment]) {
    final env = environment ?? Platform.environment;
    final home = env['ZAPBIRD_HOME'];
    final user = env['HOME'] ?? env['USERPROFILE'];
    if ((home == null || home.isEmpty) && (user == null || user.isEmpty)) {
      throw const SdkException(
        'Cannot find a home folder. Set ZAPBIRD_HOME to where SDKs should live.',
      );
    }
    return SdkStore(
      Directory(
        '${home != null && home.isNotEmpty ? home : '$user/.zapbird'}/sdk',
      ),
    );
  }

  final Directory root;

  /// How much an archive may unpack to, and how many files it may hold. A small
  /// download can unpack to far more than it is, so these are checked from the
  /// archive's listing before anything is written.
  final int maxUnpackedBytes;
  final int maxEntries;
  static const defaultMaxUnpackedBytes = 4 * 1024 * 1024 * 1024;
  static const defaultMaxEntries = 200000;

  /// Largest archive that is accepted. A real one is a few hundred megabytes.
  static const maxArchiveBytes = 2 * 1024 * 1024 * 1024;

  /// Unpacks [archive], checks every file against the hashes it lists, and moves
  /// it into place. Nothing is kept if anything does not match.
  Future<InstalledSdk> install(File archive) async {
    if (!await archive.exists()) {
      throw SdkException('No such file: ${archive.path}');
    }
    if (await archive.length() > maxArchiveBytes) {
      throw const SdkException('The archive is larger than any SDK should be.');
    }
    await _checkEntries(archive);
    await root.create(recursive: true);
    final staging = await root.createTemp('.unpack-');
    try {
      final result = await Process.run('tar', [
        '-xzf',
        _name(archive),
        '-C',
        staging.path.replaceAll('\\', '/'),
      ], workingDirectory: archive.parent.path);
      if (result.exitCode != 0) {
        throw SdkException(
          'Could not unpack the archive: ${result.stderr}'.trim(),
        );
      }
      final entries = await staging.list().toList();
      final folders = entries.whereType<Directory>().toList();
      if (entries.length != 1 || folders.length != 1) {
        throw const SdkException(
          'The archive should hold exactly one SDK folder.',
        );
      }
      final unpacked = folders.single;
      final manifest = await _readManifest(unpacked);
      await _verifyFiles(unpacked, manifest);
      final name = manifest.name;
      final target = Directory('${root.path}/$name');
      if (await target.exists()) await target.delete(recursive: true);
      await unpacked.rename(target.path);
      await _makeExecutable(target);
      return InstalledSdk(name, target, manifest.version, manifest.host);
    } finally {
      if (await staging.exists()) await staging.delete(recursive: true);
    }
  }

  /// The installed SDKs, newest name last.
  Future<List<InstalledSdk>> list() async {
    if (!await root.exists()) return const [];
    final found = <InstalledSdk>[];
    await for (final entry in root.list()) {
      if (entry is! Directory ||
          entry.uri.pathSegments
              .lastWhere((part) => part.isNotEmpty, orElse: () => '.')
              .startsWith('.')) {
        continue;
      }
      try {
        final manifest = await _readManifest(entry);
        found.add(
          InstalledSdk(manifest.name, entry, manifest.version, manifest.host),
        );
      } on SdkException {
        // A folder that is not an SDK is not listed.
      }
    }
    found.sort((a, b) => a.name.compareTo(b.name));
    return found;
  }

  /// The SDK to use when none was named: the only one installed, or the one named
  /// by [name] or its host.
  Future<InstalledSdk> resolve([String? name]) async {
    final all = await list();
    if (all.isEmpty) {
      throw SdkException(
        'No runner SDK is installed. Install the one for your runner with: zapbird sdk install <archive>',
      );
    }
    if (name != null) {
      final match = all.where(
        (sdk) => sdk.name == name || sdk.host.startsWith(name),
      );
      if (match.isEmpty) {
        throw SdkException(
          'No installed SDK is called $name. Installed: ${all.map((s) => s.name).join(', ')}',
        );
      }
      // A newer version of an SDK is installed next to the older one, and
      // serves the same runner build; the newer one is used.
      return _newestOfEach(match.toList()).first;
    }
    final current = _newestOfEach(all);
    if (current.length > 1) {
      throw SdkException(
        'Several SDKs are installed (${current.map((s) => s.name).join(', ')}). Choose one with --host-sdk or ZAPBIRD_HOST_SDK.',
      );
    }
    return current.single;
  }

  /// The SDKs left when, for each runner build, those of a lower version than
  /// another are dropped. Equal versions stay, so they still need a choice.
  static List<InstalledSdk> _newestOfEach(List<InstalledSdk> sdks) {
    final highest = <String, String>{};
    for (final sdk in sdks) {
      final other = highest[sdk.host];
      if (other == null || _compareVersions(sdk.version, other) > 0) {
        highest[sdk.host] = sdk.version;
      }
    }
    return [
      for (final sdk in sdks)
        if (_compareVersions(sdk.version, highest[sdk.host]!) == 0) sdk,
    ]..sort((a, b) => a.name.compareTo(b.name));
  }

  /// Compares dotted version numbers such as `1.0.1`; a part that is not a
  /// number counts as 0.
  static int _compareVersions(String a, String b) {
    List<int> parts(String v) => v
        .split(RegExp(r'[+-]'))
        .first
        .split('.')
        .map((p) => int.tryParse(p) ?? 0)
        .toList();
    final x = parts(a);
    final y = parts(b);
    for (var i = 0; i < (x.length > y.length ? x.length : y.length); i++) {
      final left = i < x.length ? x[i] : 0;
      final right = i < y.length ? y[i] : 0;
      if (left != right) return left < right ? -1 : 1;
    }
    return 0;
  }

  Future<void> remove(String name) async {
    final sdk = await resolve(name);
    await sdk.directory.delete(recursive: true);
  }

  /// Tar is given a bare file name from the archive's folder: a Windows path
  /// with a drive letter would be read by some tars as a remote host.
  static String _name(File archive) =>
      archive.uri.pathSegments.lastWhere((part) => part.isNotEmpty);

  /// The size on one line of `tar -tv`: the number just before the date, which
  /// GNU tar writes as `2026-01-31` and BSD tar as `Jan 31` or `31 Jan`.
  static int? listedSize(String line) {
    final found = _listedSize.firstMatch(line);
    return found == null ? null : int.tryParse(found.group(1)!);
  }

  // The year or time after the date keeps a group number from being read as
  // the day of the month.
  static final _listedSize = RegExp(
    r'\s(\d+)\s+(?:\d{4}-\d{2}-\d{2}\s'
    r'|(?:[A-Z][a-z]{2}\s+\d{1,2}|\d{1,2}\s+[A-Z][a-z]{2})'
    r'\s+(?:\d{4}|\d{1,2}:\d{2})\s)',
  );

  /// An archive may only hold plain files and folders inside its own folder.
  Future<void> _checkEntries(File archive) async {
    // A Mac set to a language that writes the day first lists dates that way,
    // so the listing is asked for in the plain locale.
    final listing = await Process.run(
      'tar',
      ['-tvzf', _name(archive)],
      workingDirectory: archive.parent.path,
      environment: const {'LC_ALL': 'C'},
    );
    if (listing.exitCode != 0) {
      throw const SdkException('This is not a readable SDK archive.');
    }
    var total = 0;
    var entries = 0;
    for (final line in const LineSplitter().convert('${listing.stdout}')) {
      if (line.isEmpty) continue;
      final kind = line[0];
      if (kind != '-' && kind != 'd') {
        throw const SdkException(
          'The archive holds links or special files, which an SDK never needs.',
        );
      }
      if (++entries > maxEntries) {
        throw const SdkException('The archive holds more files than any SDK.');
      }
      if (kind == '-') {
        final size = listedSize(line);
        if (size == null) {
          throw const SdkException('The archive listing could not be read.');
        }
        total += size;
        if (total > maxUnpackedBytes) {
          throw const SdkException(
            'The archive would unpack to more than any SDK needs.',
          );
        }
      }
    }
    final names = await Process.run('tar', [
      '-tzf',
      _name(archive),
    ], workingDirectory: archive.parent.path);
    for (final name in const LineSplitter().convert('${names.stdout}')) {
      if (name.startsWith('/') ||
          name.split('/').contains('..') ||
          name.contains('\x00')) {
        throw const SdkException('The archive has a file outside its folder.');
      }
    }
  }

  Future<_Manifest> _readManifest(Directory directory) async {
    final file = File('${directory.path}/sdk.json');
    if (!await file.exists()) {
      throw const SdkException('The folder has no sdk.json.');
    }
    final Object? json;
    try {
      json = jsonDecode(await file.readAsString());
    } on FormatException {
      throw const SdkException('sdk.json is not valid JSON.');
    }
    if (json is! Map<String, Object?> ||
        json['schemaVersion'] != 1 ||
        json['name'] is! String ||
        !RegExp(
          r'^[a-z0-9][a-z0-9._-]{0,80}$',
        ).hasMatch(json['name'] as String) ||
        json['version'] is! String ||
        json['host'] is! String ||
        !RegExp(r'^[a-f0-9]{64}$').hasMatch(json['host'] as String) ||
        json['files'] is! Map) {
      throw const SdkException(
        'sdk.json is incomplete or from a newer version.',
      );
    }
    final files = <String, String>{};
    for (final entry in (json['files'] as Map).entries) {
      final path = entry.key;
      final hash = entry.value;
      if (path is! String ||
          path.startsWith('/') ||
          path.split('/').contains('..') ||
          hash is! String ||
          !RegExp(r'^[a-f0-9]{64}$').hasMatch(hash)) {
        throw const SdkException('sdk.json lists a file it should not.');
      }
      files[path] = hash;
    }
    return _Manifest(
      json['name'] as String,
      json['version'] as String,
      json['host'] as String,
      files,
    );
  }

  Future<void> _verifyFiles(Directory directory, _Manifest manifest) async {
    for (final entry in manifest.files.entries) {
      final file = File('${directory.path}/${entry.key}');
      if (!await file.exists()) {
        throw SdkException('The archive is missing ${entry.key}.');
      }
      final actual = (await sha256.bind(file.openRead()).first).toString();
      if (actual != entry.value) {
        throw SdkException('${entry.key} does not match its recorded hash.');
      }
    }
    // Nothing may be there that the manifest does not vouch for.
    final base = directory.absolute.path;
    await for (final entry in directory.list(recursive: true)) {
      if (entry is! File) continue;
      final relative = portablePath(
        entry.absolute.path.substring(base.length + 1),
      );
      if (relative != 'sdk.json' && !manifest.files.containsKey(relative)) {
        throw SdkException('The archive has an unlisted file: $relative.');
      }
    }
  }

  /// Opens the installed SDK as a host, which checks the compiler's own hashes
  /// once more.
  Future<BytecodeHost> open(InstalledSdk sdk) async {
    final host = await BytecodeHost.open(sdk.directory);
    if (host.digest != sdk.host) {
      throw const SdkException(
        'The SDK describes a different runner build than its manifest says.',
      );
    }
    return host;
  }

  Future<void> _makeExecutable(Directory target) async {
    if (Platform.isWindows) return;
    final dart = Directory('${target.path}/dart');
    if (!await dart.exists()) return;
    await for (final entry in dart.list()) {
      if (entry is File) await Process.run('chmod', ['755', entry.path]);
    }
  }
}

final class _Manifest {
  const _Manifest(this.name, this.version, this.host, this.files);
  final String name, version, host;
  final Map<String, String> files;
}
