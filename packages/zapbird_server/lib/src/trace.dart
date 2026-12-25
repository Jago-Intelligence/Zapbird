import 'dart:io';

/// Set ZAPBIRD_TRACE=1 to see how long each step of a start takes.
final _on = Platform.environment['ZAPBIRD_TRACE'] == '1';
final _clock = Stopwatch();

/// Starts counting from now.
void traceStart() => _clock
  ..reset()
  ..start();

/// Says that [step] is done, and how long into the start that was.
void traceStep(String step) {
  if (_on) stdout.writeln('[start] $step at ${_clock.elapsedMilliseconds} ms');
}
