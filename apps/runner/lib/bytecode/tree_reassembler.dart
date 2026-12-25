import 'dart:async';
import 'package:flutter/widgets.dart';

/// A rebuild after a patch drew an error where the project had a screen.
final class ReassembleFailed implements Exception {
  const ReassembleFailed(this.details);
  final FlutterErrorDetails details;
  @override
  String toString() => 'ReassembleFailed: ${details.exceptionAsString()}';
}

/// Rebuilds the running tree in place, as hot reload does, and reports whether
/// it drew.
///
/// Flutter turns an exception in `build` into an error widget and carries on,
/// so the rebuild itself never fails. This listens while it runs and throws if
/// anything was reported, which lets the caller put the previous code back
/// before the screen is left showing an error. State objects, controllers,
/// routes and scroll positions are not touched.
///
/// `reassembleApplication` completes once the rebuilding frame has been drawn.
/// [settle] runs while it waits and exists so a test, whose clock is manual,
/// can draw frames.
Future<void> reassembleTree(
  WidgetsBinding binding, {
  Future<void> Function()? settle,
}) async {
  final failures = <FlutterErrorDetails>[];
  final previous = FlutterError.onError;
  FlutterError.onError = failures.add;
  try {
    final done = binding.reassembleApplication();
    await settle?.call();
    await done;
  } finally {
    FlutterError.onError = previous;
  }
  if (failures.isNotEmpty) throw ReassembleFailed(failures.first);
}
