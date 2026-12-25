import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:zapbird_protocol/zapbird_protocol.dart';
import 'detailed_error_widget.dart';
import 'project_error.dart';

/// Collects what a project prints and the errors it hits, shows the latest
/// error on the phone and passes everything on to the computer.
///
/// Output is held only while a computer can take it, and never more than
/// [capacity] lines, so a project that prints in a loop cannot fill memory.
final class ProjectLog extends ChangeNotifier {
  ProjectLog({this.capacity = 200, this.interval = const Duration(seconds: 1)});
  static final ProjectLog shared = ProjectLog();

  final int capacity;
  final Duration interval;
  final _pending = <ProjectLogEntry>[];
  Future<void> Function(ProjectLogBatch)? _sink;
  Timer? _timer;
  var _sending = false;
  ProjectError? _latestError;
  ProjectError? _lastError;

  /// The last error the running project reported, until it is dismissed or a
  /// new build replaces it.
  ProjectError? get latestError => _latestError;

  /// The last error, also after it was dismissed, so it can be opened again.
  ProjectError? get lastError => _lastError;

  void reopen() {
    if (_lastError == null || _latestError != null) return;
    _latestError = _lastError;
    notifyListeners();
  }

  /// Where output goes. Set when a project is connected, cleared on leaving.
  set sink(Future<void> Function(ProjectLogBatch)? value) {
    _sink = value;
    _timer?.cancel();
    _timer = null;
    if (value == null) {
      _pending.clear();
    } else if (_pending.isNotEmpty) {
      _schedule();
    }
  }

  void print(String text) => _add(ProjectLogLevel.log, text);

  void error(Object error, [StackTrace? stack]) {
    _report(ProjectError.fromObject(error, stack));
  }

  void flutterError(FlutterErrorDetails details) {
    _report(ProjectError.fromFlutter(details));
  }

  /// What the compiler said about a build that failed.
  void buildFailed(String text) {
    _latestError = _lastError = ProjectError.build(text);
    notifyListeners();
  }

  void _report(ProjectError error) {
    if (_latestError?.details == error.details) return;
    _chunks(
      error.details,
    ).forEach((chunk) => _add(ProjectLogLevel.error, chunk));
    _latestError = _lastError = error;
    notifyListeners();
  }

  static List<String> _chunks(String text) {
    final chunks = <String>[];
    var current = StringBuffer();
    for (final line in text.split('\n')) {
      if (current.length + line.length > 900 && current.isNotEmpty) {
        chunks.add(current.toString());
        current = StringBuffer();
      }
      if (current.isNotEmpty) current.write('\n');
      current.write(line.length > 900 ? line.substring(0, 900) : line);
    }
    if (current.isNotEmpty) chunks.add(current.toString());
    return chunks;
  }

  void dismiss() {
    if (_latestError == null) return;
    _latestError = null;
    notifyListeners();
  }

  /// A new project starts without the old one's error.
  void clear() {
    _pending.clear();
    _lastError = null;
    dismiss();
  }

  void _add(ProjectLogLevel level, String text) {
    if (_sink == null) return;
    _pending.add(ProjectLogEntry(level, text));
    if (_pending.length > capacity) {
      _pending.removeRange(0, _pending.length - capacity);
    }
    _schedule();
  }

  void _schedule() {
    _timer ??= Timer(interval, () {
      _timer = null;
      unawaited(flush());
    });
  }

  Future<void> flush() async {
    final sink = _sink;
    if (sink == null || _sending || _pending.isEmpty) return;
    _sending = true;
    final batch = ProjectLogBatch.of(_pending);
    _pending.clear();
    try {
      await sink(batch);
    } on Object {
      // The terminal is a convenience. A lost batch is not worth a retry loop.
    } finally {
      _sending = false;
      if (_pending.isNotEmpty && _sink != null) _schedule();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}

/// Sends the runner's own errors and prints to [log]. Errors are still shown by
/// the framework as before.
void captureProjectOutput(ProjectLog log) {
  ErrorWidget.builder = DetailedErrorWidget.new;
  final previous = FlutterError.onError;
  FlutterError.onError = (details) {
    log.flutterError(details);
    if (previous != null) {
      previous(details);
    } else {
      FlutterError.presentError(details);
    }
  };
  final dispatcher = PlatformDispatcher.instance;
  final before = dispatcher.onError;
  dispatcher.onError = (error, stack) {
    log.error(error, stack);
    return before?.call(error, stack) ?? false;
  };
  final printed = debugPrint;
  debugPrint = (message, {wrapWidth}) {
    if (message != null) log.print(message);
    printed(message, wrapWidth: wrapWidth);
  };
}

/// Runs [body] so that its `print` calls, and those of everything it starts,
/// are also sent to [log]. Start the binding inside [body], so the engine's
/// callbacks run in this zone too.
void runCapturingOutput(ProjectLog log, void Function() body) {
  captureProjectOutput(log);
  runZoned(
    body,
    zoneSpecification: ZoneSpecification(
      print: (self, parent, zone, line) {
        log.print(line);
        parent.print(zone, line);
      },
    ),
  );
}
