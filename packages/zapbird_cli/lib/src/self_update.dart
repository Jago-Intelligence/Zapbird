import 'dart:convert';
import 'dart:ffi' show Abi;
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:zapbird_server/zapbird_server.dart';

import 'help.dart' show cliVersion;

/// Where the published programs and their list live.
const defaultCliUrl = 'https://get.zapbird.dev/cli';

/// Reads [url] and returns its bytes, or throws.
typedef Fetch = Future<List<int>> Function(Uri url, Duration timeout);

Future<List<int>> httpFetch(Uri url, Duration timeout) async {
  final client = HttpClient()..connectionTimeout = timeout;
  try {
    final request = await client.getUrl(url).timeout(timeout);
    request.headers.set('User-Agent', 'zapbird-cli');
    request.headers.set('Cache-Control', 'no-cache');
    final response = await request.close().timeout(timeout);
    if (response.statusCode != 200) {
      await response.drain<void>();
      throw HttpException('${response.statusCode} from $url');
    }
    final bytes = <int>[];
    await for (final chunk in response.timeout(const Duration(seconds: 120))) {
      bytes.addAll(chunk);
    }
    return bytes;
  } finally {
    client.close(force: true);
  }
}

/// One published zapbird program, from `releases.json`.
final class CliRelease {
  const CliRelease({required this.url, required this.sha256, this.version});
  final Uri url;
  final String sha256;

  /// Null for a release published before versions were listed.
  final String? version;
}

/// `macos-arm64`, `windows-x64` and so on: the name a program is published under.
String platformKey([Abi? abi]) =>
    (abi ?? Abi.current()).toString().replaceAll('_', '-');

/// Compares dotted version numbers such as `0.2.0`; a non-number counts as 0.
int compareVersions(String a, String b) {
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

/// Why this copy of zapbird cannot replace itself, or null when it can.
/// A copy that a package manager owns is updated by that package manager.
String? managedElsewhere(String executablePath) {
  final path = executablePath.replaceAll('\\', '/').toLowerCase();
  final name = path.split('/').last;
  if (path.contains('/cellar/') || path.contains('/homebrew/')) {
    return 'This copy was installed with Homebrew. Run brew upgrade zapbird.';
  }
  if (path.contains('/scoop/')) {
    return 'This copy was installed with Scoop. Run scoop update zapbird.';
  }
  if (!name.startsWith('zapbird')) {
    return 'This is not an installed zapbird program, so it cannot replace '
        'itself. Install it with the install line from zapbird.dev.';
  }
  return null;
}

final class SelfUpdateException implements Exception {
  const SelfUpdateException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Finds a newer zapbird, and replaces this program with it.
final class SelfUpdate {
  SelfUpdate({
    Fetch? fetch,
    String? baseUrl,
    String? platform,
    String? executable,
    String? version,
    List<String>? publicKeys,
    Future<bool> Function(List<int> message, List<int> signature, String key)?
    verify,
  }) : _fetch = fetch ?? httpFetch,
       baseUrl = (baseUrl ?? defaultCliUrl).replaceAll(RegExp(r'/+$'), ''),
       platform = platform ?? platformKey(),
       executable = executable ?? Platform.resolvedExecutable,
       version = version ?? cliVersion,
       _keys = publicKeys ?? [sdkPublicKeyPem, ...sdkBackupPublicKeysPem],
       _verify =
           verify ??
           ((message, signature, key) => verifySignature(
             message: message,
             signature: signature,
             publicKeyPem: key,
           ));

  final Fetch _fetch;
  final String baseUrl;
  final String platform;
  final String executable;
  final String version;
  final List<String> _keys;
  final Future<bool> Function(List<int>, List<int>, String) _verify;

  /// What is published for this computer, or null when nothing is.
  Future<CliRelease?> latest({
    Duration timeout = const Duration(seconds: 15),
  }) async {
    final bytes = await _fetch(Uri.parse('$baseUrl/releases.json'), timeout);
    final json = jsonDecode(utf8.decode(bytes));
    if (json is! Map || json[platform] is! Map) return null;
    final entry = json[platform] as Map;
    final url = entry['url'];
    final sum = entry['sha256'];
    if (url is! String || sum is! String || !url.startsWith('https://')) {
      return null;
    }
    final v = entry['version'];
    return CliRelease(
      url: Uri.parse(url),
      sha256: sum.toLowerCase(),
      version: v is String ? v : null,
    );
  }

  /// Whether [release] is newer than this program. A release with no version
  /// listed is compared by its checksum, so an unchanged program is not replaced.
  bool isNewer(CliRelease release, {String? ownDigest}) {
    final v = release.version;
    if (v != null) return compareVersions(version, v) < 0;
    return ownDigest != null && ownDigest != release.sha256;
  }

  Future<String> ownDigest() async =>
      (await sha256.bind(File(executable).openRead()).first).toString();

  /// Downloads [release], checks its checksum and the publisher's signature, and
  /// puts it in place of this program. Nothing changes unless both checks pass.
  Future<void> install(CliRelease release) async {
    final blocked = managedElsewhere(executable);
    if (blocked != null) throw SelfUpdateException(blocked);
    final bytes = await _fetch(release.url, const Duration(seconds: 120));
    final actual = sha256.convert(bytes).toString();
    if (actual != release.sha256) {
      throw const SelfUpdateException(
        'The download does not match its checksum. Nothing was changed.',
      );
    }
    final List<int> signature;
    try {
      final text = utf8.decode(
        await _fetch(
          Uri.parse('${release.url}.sig'),
          const Duration(seconds: 30),
        ),
      );
      signature = base64.decode(text.trim());
    } on Object {
      throw const SelfUpdateException(
        'Could not read the download signature. Nothing was changed.',
      );
    }
    var signed = false;
    for (final key in _keys) {
      if (await _verify(bytes, signature, key)) {
        signed = true;
        break;
      }
    }
    if (!signed) {
      throw const SelfUpdateException(
        'The download is not signed by the publisher. Nothing was changed.',
      );
    }
    final staged = File('$executable.new');
    try {
      await staged.writeAsBytes(bytes, flush: true);
      if (!Platform.isWindows) await Process.run('chmod', ['755', staged.path]);
      if (Platform.isWindows) {
        // A running program cannot be overwritten on Windows, but it can be
        // renamed. The renamed copy is deleted by the next run.
        final old = File('$executable.old');
        if (await old.exists()) await old.delete();
        await File(executable).rename(old.path);
        try {
          await staged.rename(executable);
        } on FileSystemException {
          await old.rename(executable);
          rethrow;
        }
      } else {
        await staged.rename(executable);
      }
    } on FileSystemException catch (error) {
      if (await staged.exists()) await staged.delete();
      throw SelfUpdateException(
        'Could not replace $executable (${error.osError?.message ?? error.message}). '
        'Run the command again with permission to write there.',
      );
    }
  }

  /// Removes the copy a Windows upgrade left behind.
  static void cleanUp([String? executable]) {
    try {
      final old = File('${executable ?? Platform.resolvedExecutable}.old');
      if (old.existsSync()) old.deleteSync();
    } on Object {
      // It is removed on a later run.
    }
  }
}

/// Tells people, at most once a day, that a newer zapbird is available.
final class UpdateNotice {
  UpdateNotice({
    required this.update,
    required this.stateFile,
    this.now,
    this.every = const Duration(hours: 24),
    this.timeout = const Duration(milliseconds: 1500),
  });
  final SelfUpdate update;
  final File stateFile;
  final DateTime Function()? now;
  final Duration every;
  final Duration timeout;

  DateTime get _now => (now ?? DateTime.now)();

  /// The note to show, or null when there is nothing to say. Never throws and
  /// never waits longer than [timeout] on the network.
  Future<String?> message() async {
    try {
      var latest = await _cached();
      if (latest == null) {
        final release = await update.latest(timeout: timeout);
        latest = release?.version ?? '';
        await _save(latest);
      }
      if (latest.isEmpty || compareVersions(update.version, latest) >= 0) {
        return null;
      }
      return 'A newer zapbird is available: ${update.version} -> $latest\n'
          'Run zapbird upgrade to update it and the runner SDK.';
    } on Object {
      // Offline or the list is not reachable: try again in an hour.
      await _save('', retryIn: const Duration(hours: 1)).catchError((_) {});
      return null;
    }
  }

  Future<String?> _cached() async {
    if (!await stateFile.exists()) return null;
    final json = jsonDecode(await stateFile.readAsString());
    if (json is! Map || json['checkedAt'] is! int) return null;
    final at = DateTime.fromMillisecondsSinceEpoch(json['checkedAt'] as int);
    if (_now.difference(at) >= every) return null;
    final v = json['version'];
    return v is String ? v : '';
  }

  Future<void> _save(String version, {Duration? retryIn}) async {
    final at = retryIn == null ? _now : _now.subtract(every - retryIn);
    await stateFile.parent.create(recursive: true);
    await stateFile.writeAsString(
      jsonEncode({'checkedAt': at.millisecondsSinceEpoch, 'version': version}),
    );
  }
}
