import 'dart:convert';
import 'contract_exception.dart';
import 'json_fields.dart';
import 'secret_redactor.dart';

/// One line of output from a project running on the phone.
final class ProjectLogEntry {
  const ProjectLogEntry(this.level, this.text);
  final ProjectLogLevel level;
  final String text;
}

enum ProjectLogLevel { log, error }

/// What the phone tells the computer about a project's output. The computer
/// prints it, so the text is bounded and stripped of control characters.
final class ProjectLogBatch {
  ProjectLogBatch._(this.entries);
  static const maxEntries = 50;
  static const maxTextLength = 1000;
  static const maxBytes = 64 * 1024;

  final List<ProjectLogEntry> entries;

  /// Makes a batch from output, cutting what is too long and dropping the
  /// oldest lines past the limit.
  factory ProjectLogBatch.of(Iterable<ProjectLogEntry> source) {
    final all = source.toList();
    final kept = all.length > maxEntries
        ? all.sublist(all.length - maxEntries)
        : all;
    return ProjectLogBatch._([
      for (final entry in kept)
        ProjectLogEntry(entry.level, _clean(entry.text)),
    ]);
  }

  factory ProjectLogBatch.fromJson(Object? value) {
    final json = objectFields(value, {'schemaVersion', 'entries'});
    schemaVersion(json['schemaVersion']);
    final list = json['entries'];
    if (list is! List<Object?> || list.length > maxEntries) {
      throw const ContractException(ContractError.limitExceeded);
    }
    return ProjectLogBatch._([
      for (final item in list)
        () {
          final fields = objectFields(item, {'level', 'text'});
          final level = fields['level'];
          final text = fields['text'];
          if (text is! String || text.length > maxTextLength) {
            throw const ContractException(ContractError.invalidValue);
          }
          return ProjectLogEntry(
            ProjectLogLevel.values.firstWhere(
              (candidate) => candidate.name == level,
              orElse: () =>
                  throw const ContractException(ContractError.invalidValue),
            ),
            _clean(text),
          );
        }(),
    ]);
  }

  factory ProjectLogBatch.decode(List<int> bytes) {
    if (bytes.isEmpty || bytes.length > maxBytes) {
      throw const ContractException(ContractError.limitExceeded);
    }
    try {
      return ProjectLogBatch.fromJson(jsonDecode(utf8.decode(bytes)));
    } on FormatException {
      throw const ContractException(ContractError.invalidJson);
    }
  }

  Map<String, Object?> toJson() => {
    'schemaVersion': 1,
    'entries': [
      for (final entry in entries)
        {'level': entry.level.name, 'text': entry.text},
    ],
  };

  static String _clean(String text) {
    final plain = SecretRedactor.redact(
      text,
    ).replaceAll(RegExp(r'[\x00-\x08\x0b-\x1f\x7f-\x9f]'), ' ');
    return plain.length > maxTextLength
        ? plain.substring(0, maxTextLength)
        : plain;
  }
}
