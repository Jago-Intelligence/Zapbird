import 'dart:convert';
import 'dart:io';

import '../portable_path.dart';
import 'bytecode_compiler.dart';
import 'dart_defines.dart';

/// Something in a project that looks like a secret.
///
/// Only where it is and what it looks like are kept, never the value, so that
/// reporting it does not copy it into a terminal or log.
final class SecretFinding {
  const SecretFinding(this.where, this.kind);
  final String where;
  final String kind;
  @override
  String toString() => '$where: $kind';
}

/// Keys that belong on a server, not in an app. A project is sent to a phone, and an
/// app can be taken apart, so these must never be in it. Keys that are meant to be
/// public (a Stripe publishable key, a Google Maps key, a Sentry DSN, a Firebase
/// API key) are not matched.
final _patterns = <(String, RegExp)>[
  (
    'a Stripe secret or restricted key',
    RegExp(r'\b[sr]k_(?:live|test)_[0-9A-Za-z]{16,}'),
  ),
  (
    'a private key',
    RegExp(
      r'-----BEGIN (?:RSA |EC |DSA |OPENSSH |PGP |ENCRYPTED )?PRIVATE KEY',
    ),
  ),
  ('an AWS access key', RegExp(r'\b(?:AKIA|ASIA)[0-9A-Z]{16}\b')),
  ('a GitHub token', RegExp(r'\bgh[pousr]_[A-Za-z0-9]{30,}')),
  ('a Slack token', RegExp(r'\bxox[abprs]-[0-9A-Za-z-]{10,}')),
  ('a SendGrid key', RegExp(r'\bSG\.[A-Za-z0-9_-]{16,}\.[A-Za-z0-9_-]{16,}')),
  ('a Sentry auth token', RegExp(r'\bsntry[su]_[A-Za-z0-9+/=_-]{30,}')),
  (
    'an OpenAI or Anthropic key',
    RegExp(r'\bsk-(?:ant-|proj-)?[A-Za-z0-9_-]{32,}'),
  ),
  ('a Google service account', RegExp(r'"type"\s*:\s*"service_account"')),
  ('a Twilio API key', RegExp(r'\bSK[0-9a-f]{32}\b')),
];

final _jwt = RegExp(
  r'\beyJ[A-Za-z0-9_-]{8,}\.(eyJ[A-Za-z0-9_-]{8,})\.[A-Za-z0-9_-]{8,}',
);

String? _kindOf(String line) {
  for (final (kind, pattern) in _patterns) {
    if (pattern.hasMatch(line)) return kind;
  }
  for (final match in _jwt.allMatches(line)) {
    try {
      final payload = utf8.decode(
        base64Url.decode(base64Url.normalize(match.group(1)!)),
      );
      if (payload.contains('"service_role"')) {
        return 'a Supabase service_role key';
      }
    } on FormatException {
      continue;
    }
  }
  return null;
}

const _textFiles = {
  '.dart',
  '.json',
  '.yaml',
  '.yml',
  '.env',
  '.txt',
  '.plist',
  '.xml',
  '.properties',
  '.toml',
  '.ini',
  '.cfg',
  '.conf',
  '.js',
  '.html',
  '.csv',
  '.pem',
  '.key',
};
const _skipped = {
  'build',
  '.dart_tool',
  '.git',
  'ios',
  'android',
  'macos',
  'windows',
  'linux',
  'web',
  'test',
};

/// Looks through the files a project sends to the phone: its Dart code, its assets
/// and any `.env` file at its root, and through the values it defines.
Future<List<SecretFinding>> scanForSecrets(
  Directory project, {
  DartDefines defines = DartDefines.none,
}) async {
  final findings = <SecretFinding>[];
  final root = project.absolute.path;
  Future<void> scan(File file) async {
    final name = baseName(file.path);
    final extension = name.contains('.')
        ? '.${name.split('.').last.toLowerCase()}'
        : '';
    if (!_textFiles.contains(extension) && !name.startsWith('.env')) return;
    if (await file.length() > 1024 * 1024) return;
    final String text;
    try {
      text = await file.readAsString();
    } on FormatException {
      return;
    }
    final lines = const LineSplitter().convert(text);
    final relative = relativeTo(file.path, root) ?? portablePath(file.path);
    for (var i = 0; i < lines.length; i++) {
      final kind = _kindOf(lines[i]);
      if (kind != null) findings.add(SecretFinding('$relative:${i + 1}', kind));
    }
  }

  for (final folder in ['lib', 'assets']) {
    final directory = Directory('$root/$folder');
    if (!await directory.exists()) continue;
    await for (final entity in directory.list(
      recursive: true,
      followLinks: false,
    )) {
      if (entity is File) await scan(entity);
    }
  }
  await for (final entity in project.list(followLinks: false)) {
    final name = baseName(entity.path);
    if (entity is File && name.startsWith('.env') && !_skipped.contains(name)) {
      await scan(entity);
    }
  }
  for (final entry in defines.values.entries) {
    final kind = _kindOf(entry.value);
    if (kind != null) findings.add(SecretFinding('define ${entry.key}', kind));
  }
  return findings;
}

/// A project that would send server-side secrets to a phone.
final class SecretsInProject extends BytecodeCompileException {
  SecretsInProject(this.findings) : super(_message(findings));
  final List<SecretFinding> findings;

  static String _message(List<SecretFinding> findings) =>
      'This project contains keys that must stay on a server, and it is about to be sent '
      'to a phone:\n${findings.take(10).map((f) => '  $f').join('\n')}'
      '${findings.length > 10 ? '\n  and ${findings.length - 10} more' : ''}\n'
      'Move them to your backend. Keys meant for apps, such as a publishable or restricted '
      'client key, can stay. To send the project anyway, start with --allow-secrets.';
}
