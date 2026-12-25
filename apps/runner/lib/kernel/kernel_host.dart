import 'dart:io';
import 'package:flutter/services.dart';

/// The native side that runs a compiled project in its own Flutter engine,
/// full screen above the runner.
abstract interface class KernelHost {
  /// Starts the project in [bundle]. Asking for the bundle that already runs
  /// does not restart it. A different bundle replaces the running one. With
  /// [present] false the project starts without taking over the screen. With
  /// [force] the project starts again even if this bundle already runs.
  Future<void> launch(
    Directory bundle, {
    bool present = true,
    bool force = false,
  });

  /// Brings the running project back on screen as it was. Returns false when
  /// no project is running.
  Future<bool> show();

  /// Stops the running project and returns to the runner.
  Future<void> close();

  /// Shows a build error over the project until [hideError] is called.
  Future<void> showError(String message);

  Future<void> hideError();

  /// Called when the person taps the restart button over the project.
  set onRestart(void Function()? callback);

  /// Shows a short message over the running project, such as the result of a
  /// hot reload.
  Future<void> notify(String message);

  /// Called when the user leaves the project from the native side.
  set onClosed(void Function()? callback);
}

final class MethodChannelKernelHost implements KernelHost {
  MethodChannelKernelHost([MethodChannel? channel])
    : _channel = channel ?? const MethodChannel('dev.zapbird/kernel_host') {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'closed') _onClosed?.call();
      if (call.method == 'restart') _onRestart?.call();
    });
  }
  final MethodChannel _channel;
  void Function()? _onClosed;
  void Function()? _onRestart;

  @override
  set onRestart(void Function()? callback) => _onRestart = callback;

  @override
  set onClosed(void Function()? callback) => _onClosed = callback;

  @override
  Future<void> launch(
    Directory bundle, {
    bool present = true,
    bool force = false,
  }) => _channel.invokeMethod<void>('launch', {
    'path': bundle.path,
    'present': present,
    'force': force,
  });

  @override
  Future<void> showError(String message) async {
    try {
      await _channel.invokeMethod<void>('showError', {'message': message});
    } on PlatformException {}
  }

  @override
  Future<void> hideError() async {
    try {
      await _channel.invokeMethod<void>('hideError');
    } on PlatformException {}
  }

  @override
  Future<bool> show() async {
    try {
      await _channel.invokeMethod<void>('show');
      return true;
    } on PlatformException {
      return false;
    }
  }

  @override
  Future<void> close() => _channel.invokeMethod<void>('close');

  @override
  Future<void> notify(String message) async {
    try {
      await _channel.invokeMethod<void>('notify', {'message': message});
    } on PlatformException {}
  }
}
