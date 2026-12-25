import 'dart:io';

/// The OpenSSL command to run. Other systems have it on the path. Windows does
/// not ship one, but Git for Windows does, so a few usual places are tried.
/// ZAPBIRD_OPENSSL names one explicitly.
String opensslCommand({
  Map<String, String>? environment,
  bool Function(String path)? exists,
  bool? windows,
}) {
  final env = environment ?? Platform.environment;
  final isWindows = windows ?? Platform.isWindows;
  final found = exists ?? (String path) => File(path).existsSync();
  final given = env['ZAPBIRD_OPENSSL'];
  if (given != null && given.isNotEmpty) return given;
  if (!isWindows) return 'openssl';
  final roots = <String>[
    for (final name in ['ProgramFiles', 'ProgramFiles(x86)', 'LOCALAPPDATA'])
      if (env[name] case final value? when value.isNotEmpty)
        name == 'LOCALAPPDATA' ? '$value\\Programs' : value,
  ];
  final scoop = env['SCOOP'] ?? '${env['USERPROFILE'] ?? ''}\\scoop';
  final candidates = [
    '$scoop\\apps\\openssl\\current\\bin\\openssl.exe',
    '$scoop\\apps\\git\\current\\mingw64\\bin\\openssl.exe',
    for (final root in roots) ...[
      '$root\\Git\\mingw64\\bin\\openssl.exe',
      '$root\\Git\\usr\\bin\\openssl.exe',
      '$root\\OpenSSL-Win64\\bin\\openssl.exe',
    ],
  ];
  for (final candidate in candidates) {
    if (found(candidate)) return candidate;
  }
  return 'openssl';
}

/// Said when OpenSSL cannot be started.
String opensslMissing() => Platform.isWindows
    ? 'OpenSSL was not found. Install Git for Windows (git-scm.com), which '
          'includes it, or set ZAPBIRD_OPENSSL to the full path of openssl.exe.'
    : 'OpenSSL was not found. Install it and make sure "openssl" runs.';
