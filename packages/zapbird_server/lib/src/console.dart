import 'dart:io';

/// What kind of line this is, which decides its colour.
enum LogLevel { debug, info, success, warning, error }

/// Prints to the terminal with a colour for the kind of line: green for a
/// success, yellow for a warning, red for an error, grey for detail, and the
/// terminal's own colour for the rest. The words are never changed, so output
/// that is copied or piped reads the same.
///
/// Colour is used only when the stream is a terminal that understands it.
/// `NO_COLOR` turns it off and `FORCE_COLOR` turns it on, as in other tools.
final class Console {
  Console({
    StringSink? out,
    StringSink? err,
    Map<String, String>? environment,
    bool? colorOut,
    bool? colorErr,
  }) : out = out ?? stdout,
       err = err ?? stderr,
       _environment = environment ?? Platform.environment,
       _colorOut = colorOut,
       _colorErr = colorErr;

  /// The console the server prints to.
  static Console shared = Console();

  final StringSink out;
  final StringSink err;
  final Map<String, String> _environment;
  final bool? _colorOut;
  final bool? _colorErr;

  static const _reset = '\x1b[0m';
  static const _codes = {
    LogLevel.debug: '\x1b[90m',
    LogLevel.success: '\x1b[32m',
    LogLevel.warning: '\x1b[33m',
    LogLevel.error: '\x1b[31m',
  };

  bool _useColor(bool toErr) {
    final forced = _toggle(_environment);
    if (forced != null) return forced;
    final fixed = toErr ? _colorErr : _colorOut;
    if (fixed != null) return fixed;
    final stream = toErr ? err : out;
    final terminal = toErr ? stderr : stdout;
    return identical(stream, terminal) &&
        terminal.hasTerminal &&
        terminal.supportsAnsiEscapes;
  }

  static bool? _toggle(Map<String, String> environment) {
    if ((environment['NO_COLOR'] ?? '').isNotEmpty) return false;
    final force = environment['FORCE_COLOR'] ?? '';
    if (force.isNotEmpty) return force != '0';
    return null;
  }

  /// [text] in the colour of [level], when colour is on. Each line is coloured
  /// on its own, so a colour never runs on into the next thing printed.
  String paint(LogLevel level, String text, {bool toErr = false}) {
    final code = _codes[level];
    if (code == null || !_useColor(toErr)) return text;
    return text
        .split('\n')
        .map((line) => line.isEmpty ? line : '$code$line$_reset')
        .join('\n');
  }

  void _write(LogLevel level, String text, bool toErr) =>
      (toErr ? err : out).writeln(paint(level, text, toErr: toErr));

  /// A line with no particular meaning.
  void info(String text) => _write(LogLevel.info, text, false);

  /// Something worked: a build finished, a phone connected.
  void success(String text) => _write(LogLevel.success, text, false);

  /// Something to know about that does not stop the work.
  void warning(String text, {bool toErr = true}) =>
      _write(LogLevel.warning, text, toErr);

  /// Something failed.
  void error(String text) => _write(LogLevel.error, text, true);

  /// Detail for when something is being traced.
  void debug(String text) => _write(LogLevel.debug, text, false);

  /// A line the phone sent: what the running project printed. The `[phone]` tag
  /// is grey and the words take the colour of how serious they are. The phone
  /// says only "log" or "error", so a log line that starts like a warning is
  /// shown as one.
  void phone(String text, {required bool isError}) {
    final level = isError
        ? LogLevel.error
        : _looksLikeWarning(text)
        ? LogLevel.warning
        : _looksLikeError(text)
        ? LogLevel.error
        : LogLevel.info;
    final toErr = level == LogLevel.error;
    final tag = paint(LogLevel.debug, '[phone]', toErr: toErr);
    (toErr ? err : out).writeln('$tag ${paint(level, text, toErr: toErr)}');
  }

  static final _warning = RegExp(
    r'^\s*(?:\[?(?:warning|warn)\b|W/|⚠)',
    caseSensitive: false,
  );
  static final _error = RegExp(
    r'^\s*(?:\[?(?:error|exception|fatal)\b|E/|══╡ EXCEPTION)',
    caseSensitive: false,
  );

  static bool _looksLikeWarning(String text) => _warning.hasMatch(text);

  static bool _looksLikeError(String text) => _error.hasMatch(text);

  /// A line from the build or the server, coloured by what it says it did.
  void report(String text) {
    final level = reportLevel(text);
    _write(level, text, level == LogLevel.error);
  }

  /// The colour a build or server line gets from its words. Words that say it
  /// worked are green, "failed" is red, and a note that something may be wrong
  /// is yellow.
  static LogLevel reportLevel(String text) {
    final head = text.trimLeft();
    if (RegExp(
      r'^(?:Patched |Compiled |Hot reload ready|Hot reloaded|Built |Allowed)',
    ).hasMatch(head)) {
      return LogLevel.success;
    }
    if (RegExp(
          r'(?:failed|Could not|could not|Cannot|cannot)',
        ).hasMatch(head) &&
        !head.startsWith('[')) {
      return LogLevel.error;
    }
    if (RegExp(
      r'^(?:Full reload needed|Kept your app|Still building|Warning|Your phone runs)',
    ).hasMatch(head)) {
      return LogLevel.warning;
    }
    if (head.startsWith('No code change')) return LogLevel.debug;
    return LogLevel.info;
  }
}
