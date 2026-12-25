import 'package:flutter/foundation.dart';

enum ProjectErrorKind { runtime, build }

final class StackLine {
  const StackLine({
    required this.raw,
    this.function,
    this.file,
    this.line,
    this.column,
  });

  final String raw;
  final String? function;
  final String? file;
  final int? line;
  final int? column;

  String get location {
    final where = file ?? '';
    if (line == null) return where;
    return column == null ? '$where:$line' : '$where:$line:$column';
  }

  bool inProject(String package) {
    final path = file ?? '';
    return path.startsWith('package:$package/') ||
        path.startsWith('lib/') ||
        (path.startsWith('file:') && !path.contains('/flutter/packages/'));
  }

  /// It names a line of a file, so it can be opened there.
  bool get canOpen => file != null && line != null;
}

/// What went wrong, with enough to find it: the message, the files and lines it
/// passed through, and everything Flutter reports.
final class ProjectError {
  const ProjectError({
    required this.kind,
    required this.summary,
    required this.details,
  });

  final ProjectErrorKind kind;
  final String summary;
  final String details;

  String get title =>
      kind == ProjectErrorKind.build ? 'Build failed' : 'Exception caught';

  static final _frame = RegExp(
    r'^\s*#\d+\s+(.*?)\s+\(((?:package|file|dart|org-dartlang-[a-z]+):[^\s)]*?)(?::(\d+))?(?::(\d+))?\)\s*$',
  );

  /// Where the compiler puts a problem: `lib/main.dart:12:5: Error: …`.
  static final _place = RegExp(
    r'^\s*((?:package:|file://|lib/)[^\s:]*\.dart):(\d+):(\d+):\s*(.*)$',
  );

  List<StackLine> get frames {
    final lines = <StackLine>[];
    for (final text in details.split('\n')) {
      final place = _place.firstMatch(text);
      if (place != null) {
        lines.add(
          StackLine(
            raw: text.trim(),
            function: place.group(4),
            file: place.group(1),
            line: int.tryParse(place.group(2)!),
            column: int.tryParse(place.group(3)!),
          ),
        );
        continue;
      }
      final match = _frame.firstMatch(text);
      if (match == null) continue;
      final uri = match.group(2)!;
      final hash = uri.indexOf('#');
      lines.add(
        StackLine(
          raw: text.trim(),
          function: match.group(1),
          file: hash < 0 ? uri : uri.substring(0, hash),
          line: int.tryParse(match.group(3) ?? ''),
          column: int.tryParse(match.group(4) ?? ''),
        ),
      );
    }
    return lines;
  }

  List<StackLine> projectFrames(String package) {
    return [
      for (final frame in frames)
        if (frame.inProject(package)) frame,
    ];
  }

  static ProjectError fromFlutter(FlutterErrorDetails details) {
    String text;
    try {
      text = details.toString();
    } on Object {
      text = '${details.exceptionAsString()}\n\n${details.stack ?? ''}';
    }
    return ProjectError(
      kind: ProjectErrorKind.runtime,
      summary: _first(details.exceptionAsString()),
      details: _tidy(text),
    );
  }

  static ProjectError fromObject(Object error, [StackTrace? stack]) {
    final message = '$error';
    final trace = stack == null ? '' : '\n\nStack trace:\n$stack';
    return ProjectError(
      kind: ProjectErrorKind.runtime,
      summary: _first(message),
      details: _tidy('$message$trace'),
    );
  }

  static ProjectError build(String text) {
    final lines = text.split('\n');
    final first = lines.firstWhere(
      (line) => line.contains('Error:'),
      orElse: () => lines.first,
    );
    return ProjectError(
      kind: ProjectErrorKind.build,
      summary: _first(first),
      details: text.trim(),
    );
  }

  static String _sentence(String upper) {
    final lower = upper.toLowerCase();
    return lower.isEmpty
        ? lower
        : '${lower[0].toUpperCase()}${lower.substring(1)}';
  }

  static String _first(String text) {
    final line = text.trim().split('\n').first.trim();
    return line.length > 300 ? '${line.substring(0, 300)}...' : line;
  }

  static String _tidy(String text) {
    final trimmed = text
        .replaceAllMapped(
          RegExp(r'═+╡\s*(.*?)\s*╞═*\n?'),
          (match) => '${_sentence(match.group(1)!)}\n',
        )
        .replaceAll(RegExp(r'^═+\s*$', multiLine: true), '')
        .trim();
    return trimmed.length > 24000 ? trimmed.substring(0, 24000) : trimmed;
  }
}
