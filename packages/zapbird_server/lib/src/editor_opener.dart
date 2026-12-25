import 'dart:io';

import 'portable_path.dart';

/// Runs a program, without a shell. Kept apart so tests need no editor.
typedef StartProcess =
    Future<void> Function(String executable, List<String> arguments);

Future<void> _start(String executable, List<String> arguments) async {
  final process = await Process.start(
    executable,
    arguments,
    mode: ProcessStartMode.detached,
    // Windows starts VS Code's code.cmd and the like only through its shell.
    runInShell: needsShell(executable),
  );
  process.pid;
}

/// Opens a file of the project in the developer's editor, at a line, when the
/// phone asks from an error.
///
/// Only files inside the project are opened, and only by an editor found on
/// this computer: `ZAPBIRD_EDITOR` when it is set (a command where `{file}`,
/// `{line}` and `{column}` are filled in), else the first of Cursor, VS Code,
/// Zed, Sublime Text, Android Studio and IntelliJ IDEA on PATH, else the file's
/// default app. No shell runs, so a file name cannot become a command.
final class EditorOpener {
  EditorOpener(
    this.root, {
    this.package,
    Map<String, String>? environment,
    StartProcess? start,
    String? Function(String name)? which,
    DateTime Function()? now,
  }) : _environment = environment ?? Platform.environment,
       _start_ = start ?? _start,
       _which = which ?? _onPath,
       _now = now ?? DateTime.now;

  final Directory root;

  /// The project's package name, for `package:` paths.
  final String? package;
  final Map<String, String> _environment;
  final StartProcess _start_;
  final String? Function(String name) _which;
  final DateTime Function() _now;
  DateTime? _last;

  static const _editors = [
    ('cursor', 'Cursor'),
    ('code', 'VS Code'),
    ('zed', 'Zed'),
    ('subl', 'Sublime Text'),
    ('studio', 'Android Studio'),
    ('idea', 'IntelliJ IDEA'),
  ];

  /// The project file [file] names, or null when it is not one.
  File? resolve(String file) {
    String? relative;
    if (package != null && file.startsWith('package:$package/')) {
      relative = 'lib/${file.substring('package:$package/'.length)}';
    } else if (file.startsWith('lib/')) {
      relative = file;
    } else if (file.startsWith('file://')) {
      final path = Uri.parse(file).toFilePath();
      // The project may be reached through a link, as macOS's temporary folder
      // is; either spelling of it counts.
      for (final base in {
        root.absolute.path,
        root.resolveSymbolicLinksSync(),
      }) {
        relative = relativeTo(path, base);
        if (relative != null) break;
      }
    }
    if (relative == null || portablePath(relative).split('/').contains('..')) {
      return null;
    }
    final candidate = File('${root.absolute.path}/$relative');
    if (!candidate.existsSync()) return null;
    // A link must not lead out of the project.
    final real = candidate.resolveSymbolicLinksSync();
    if (relativeTo(real, root.resolveSymbolicLinksSync()) == null) return null;
    return File(real);
  }

  /// Opens [file] at [line] and [column]. Returns what happened, in words, or
  /// throws [EditorOpenException].
  Future<String> open(String file, {int? line, int? column}) async {
    final now = _now();
    final last = _last;
    if (last != null &&
        now.difference(last) < const Duration(milliseconds: 700)) {
      throw const EditorOpenException(EditorOpenProblem.tooSoon);
    }
    final target = resolve(file);
    if (target == null)
      throw const EditorOpenException(EditorOpenProblem.notInProject);
    _last = now;
    final where = line == null
        ? target.path
        : '${target.path}:$line${column == null ? '' : ':$column'}';
    final shown =
        relativeTo(target.path, root.resolveSymbolicLinksSync()) ??
        baseName(target.path);
    final custom = _environment['ZAPBIRD_EDITOR'];
    if (custom != null && custom.trim().isNotEmpty) {
      final parts = custom.trim().split(RegExp(r'\s+'));
      final arguments = [
        for (final part in parts.skip(1))
          part
              .replaceAll('{file}', target.path)
              .replaceAll('{line}', '${line ?? 1}')
              .replaceAll('{column}', '${column ?? 1}'),
      ];
      await _start_(parts.first, arguments);
      return 'Opened $shown${line == null ? '' : ':$line'} on your computer.';
    }
    for (final (command, name) in _editors) {
      final path = _which(command);
      if (path == null) continue;
      final arguments = switch (command) {
        'cursor' || 'code' => ['-g', where],
        'studio' || 'idea' => [
          if (line != null) ...['--line', '$line'],
          target.path,
        ],
        _ => [where],
      };
      await _start_(path, arguments);
      return 'Opened $shown${line == null ? '' : ':$line'} in $name.';
    }
    // The file's default app. No shell runs, so the path stays a path.
    if (Platform.isWindows) {
      await _start_('explorer.exe', [target.path]);
    } else if (Platform.isMacOS) {
      await _start_('/usr/bin/open', [target.path]);
    } else {
      await _start_('xdg-open', [target.path]);
    }
    return 'Opened $shown on your computer.';
  }

  static String? _onPath(String name) => findOnPath(name);
}

enum EditorOpenProblem { notInProject, tooSoon }

final class EditorOpenException implements Exception {
  const EditorOpenException(this.problem);
  final EditorOpenProblem problem;
  @override
  String toString() => 'EditorOpenException: ${problem.name}';
}
