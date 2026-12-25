import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';

final class DefinesException implements Exception {
  const DefinesException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Values compiled into a project as `String.fromEnvironment`, from `--dart-define`
/// and `--dart-define-from-file`, the way `flutter run` takes them.
///
/// This is how a project keeps API keys out of its source: the keys live in a file
/// that is not committed, and they are compiled into the bytecode that goes to the
/// paired phone. They are never put on a command line, printed or written anywhere
/// but a private temporary file that is removed after the compile.
final class DartDefines {
  const DartDefines(this.values);
  static const none = DartDefines({});
  final Map<String, String> values;

  static final _name = RegExp(r'^[A-Za-z_][A-Za-z0-9_]{0,63}$');
  static const _maxEntries = 256;
  static const _maxValue = 4096;

  bool get isEmpty => values.isEmpty;

  /// Changes whenever a name or value does, so a new key is compiled in.
  String get digest => sha256
      .convert(
        utf8.encode(
          jsonEncode([
            for (final key in values.keys.toList()..sort()) [key, values[key]],
          ]),
        ),
      )
      .toString();

  /// Reads `NAME=value` pairs and a JSON or `.env` file. Later values win.
  static Future<DartDefines> read({
    List<String> pairs = const [],
    String? file,
  }) async {
    final result = <String, String>{};
    if (file != null) {
      final source = File(file);
      if (!await source.exists()) {
        throw DefinesException('The defines file does not exist: $file');
      }
      if (await source.length() > 1024 * 1024) {
        throw const DefinesException('The defines file is too large.');
      }
      final text = await source.readAsString();
      result.addAll(
        file.toLowerCase().endsWith('.json') ? _json(text) : _env(text),
      );
    }
    for (final pair in pairs) {
      final split = pair.indexOf('=');
      if (split < 1) {
        throw DefinesException('Use --dart-define NAME=value, not "$pair".');
      }
      result[pair.substring(0, split)] = pair.substring(split + 1);
    }
    return DartDefines(Map.unmodifiable(_checked(result)));
  }

  static Map<String, String> _json(String text) {
    final Object? json;
    try {
      json = jsonDecode(text);
    } on FormatException {
      throw const DefinesException('The defines file is not valid JSON.');
    }
    if (json is! Map<String, Object?>) {
      throw const DefinesException(
        'The defines file must be one JSON object of names and values.',
      );
    }
    return {
      for (final entry in json.entries)
        entry.key: switch (entry.value) {
          final String value => value,
          final num value => '$value',
          final bool value => '$value',
          _ => throw DefinesException(
            'The value of ${entry.key} must be a string, number or boolean.',
          ),
        },
    };
  }

  static Map<String, String> _env(String text) {
    final result = <String, String>{};
    for (final raw in const LineSplitter().convert(text)) {
      final line = raw.trim();
      if (line.isEmpty || line.startsWith('#')) continue;
      final split = line.indexOf('=');
      if (split < 1) {
        throw const DefinesException(
          'Each line of a defines file is NAME=value.',
        );
      }
      var value = line.substring(split + 1).trim();
      if (value.length >= 2 &&
          (value.startsWith('"') && value.endsWith('"') ||
              value.startsWith("'") && value.endsWith("'"))) {
        value = value.substring(1, value.length - 1);
      }
      result[line.substring(0, split).trim()] = value;
    }
    return result;
  }

  static Map<String, String> _checked(Map<String, String> values) {
    if (values.length > _maxEntries) {
      throw const DefinesException('Too many defines.');
    }
    for (final entry in values.entries) {
      if (!_name.hasMatch(entry.key)) {
        throw DefinesException(
          '"${entry.key}" is not a valid define name. Use letters, digits and _.',
        );
      }
      if (entry.value.length > _maxValue ||
          RegExp(r'[\x00-\x08\x0b-\x1f\x7f]').hasMatch(entry.value)) {
        throw DefinesException('The value of ${entry.key} is not allowed.');
      }
    }
    return values;
  }

  /// A warning when [file] sits inside a git project and git would commit it.
  static Future<String?> commitWarning(String file, Directory project) async {
    final path = File(file).absolute.path;
    final root = project.absolute.path;
    if (!path.startsWith(root)) return null;
    try {
      final result = await Process.run('git', [
        'check-ignore',
        '-q',
        path,
      ], workingDirectory: root);
      // 0: ignored. 1: not ignored. Anything else: not a git project.
      if (result.exitCode == 1) {
        return 'The defines file $file is inside the project and git does not ignore it. '
            'Add it to .gitignore so the keys in it are not committed.';
      }
    } on ProcessException {
      return null;
    }
    return null;
  }
}
