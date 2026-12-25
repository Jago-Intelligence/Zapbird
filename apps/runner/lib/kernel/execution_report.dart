import 'dart:async';
import 'dart:developer' as developer;
import 'dart:io';
import 'package:flutter/foundation.dart';

/// Lets a screen stop a pending report when it goes away, so no timer outlives it.
final class ReportCancel {
  final _listeners = <void Function()>[];
  var _cancelled = false;
  bool get cancelled => _cancelled;
  void onCancel(void Function() listener) {
    if (_cancelled) {
      listener();
    } else {
      _listeners.add(listener);
    }
  }

  void cancel() {
    if (_cancelled) return;
    _cancelled = true;
    for (final listener in _listeners) {
      listener();
    }
    _listeners.clear();
  }
}

final class ExecutionReport {
  const ExecutionReport({
    required this.platform,
    required this.osVersion,
    required this.mode,
    required this.flutterVersion,
    required this.dartVersion,
    required this.engineRevision,
    required this.vmServiceAvailable,
  });

  final String platform, osVersion, mode;
  final String flutterVersion, dartVersion, engineRevision;
  final bool? vmServiceAvailable;

  static Future<ExecutionReport> capture({ReportCancel? cancel}) async {
    // Asking the VM service can hang, so the answer is given up after two seconds.
    // The timer is stopped as soon as there is an answer or the screen is gone.
    final answer = Completer<bool?>();
    final timer = Timer(const Duration(seconds: 2), () {
      if (!answer.isCompleted) answer.complete(null);
    });
    void finish(bool? value) {
      timer.cancel();
      if (!answer.isCompleted) answer.complete(value);
    }

    cancel?.onCancel(() => finish(null));
    unawaited(
      developer.Service.getInfo().then(
        (info) => finish(info.serverUri != null),
        onError: (Object _) => finish(null),
      ),
    );
    final bool? available = await answer.future;
    return ExecutionReport(
      platform: Platform.operatingSystem,
      osVersion: Platform.operatingSystemVersion,
      mode: kDebugMode ? 'debug' : (kProfileMode ? 'profile' : 'release'),
      flutterVersion: const String.fromEnvironment('FLUTTER_VERSION'),
      dartVersion: Platform.version.split(' ').first,
      engineRevision: const String.fromEnvironment('FLUTTER_ENGINE_REVISION'),
      vmServiceAvailable: available,
    );
  }

  String get text => [
    'Platform: $platform',
    'OS: $osVersion',
    'Build mode: $mode',
    'Flutter: ${_known(flutterVersion)}',
    'Dart: ${_known(dartVersion)}',
    'Engine: ${_known(engineRevision)}',
    'VM service: ${switch (vmServiceAvailable) {
      true => 'available',
      false => 'not available',
      null => 'unknown',
    }}',
    'Debugger attachment: not measured',
    mode == 'debug'
        ? 'Kernel execution: requires device validation for this launch state'
        : 'Kernel execution: unsupported in $mode mode',
  ].join('\n');

  static String _known(String value) => value.isEmpty ? 'unknown' : value;
}
