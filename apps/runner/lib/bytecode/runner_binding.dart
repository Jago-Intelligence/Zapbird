import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'project_assets.dart';
import 'project_lifetime.dart';

/// What loading a project produced: whatever its entry returned, and the widget
/// it gave to `runApp`, if it did.
typedef CapturedProject = ({
  Object? result,
  Widget? root,
  ProjectLifetime lifetime,
});

/// Flutter's binding, with one change: a project's `runApp` can be caught.
///
/// `runApp` replaces the whole app, which would take the runner's screens away
/// together with the connection that delivers updates. While a project loads,
/// the widget it passes to `runApp` is handed to the runner instead, which shows
/// it inside its own tree. Outside a load this is the standard binding, so the
/// runner's own `runApp` works as usual.
final class RunnerBinding extends BindingBase
    with
        GestureBinding,
        SchedulerBinding,
        ServicesBinding,
        PaintingBinding,
        SemanticsBinding,
        RendererBinding,
        WidgetsBinding {
  static RunnerBinding? _current;

  static RunnerBinding ensureInitialized() => _current ??= RunnerBinding();

  static final _captureKey = Object();
  bool _capturing = false;

  /// Lets code that reads `rootBundle` find the running project's assets.
  @override
  BinaryMessenger createBinaryMessenger() =>
      AssetOverlayMessenger(super.createBinaryMessenger());

  @override
  void attachRootWidget(Widget rootWidget) {
    final capture = Zone.current[_captureKey] as _RootCapture?;
    if (capture == null) {
      super.attachRootWidget(rootWidget);
      return;
    }
    if (capture.active && !capture.root.isCompleted) {
      capture.root.complete(unwrapView(rootWidget));
    }
  }

  /// Runs [load] and collects what it passes to `runApp`. A widget returned from
  /// [load] is used as it is. Only one load can be collected at a time.
  Future<CapturedProject> capturing(
    Future<Object?> Function() load, {
    Duration wait = const Duration(seconds: 30),
  }) async {
    if (_capturing) throw StateError('A project is already loading');
    _capturing = true;
    final clock = Stopwatch()..start();
    final capture = _RootCapture();
    final lifetime = ProjectLifetime();
    try {
      final result = await runZoned(
        () => lifetime.run(load),
        zoneValues: {_captureKey: capture},
      ).timeout(wait);
      final widget = result is Widget
          ? result
          : await capture.root.future.timeout(
              wait > clock.elapsed ? wait - clock.elapsed : Duration.zero,
              onTimeout: () => null,
            );
      if (widget == null) {
        lifetime.dispose();
      }
      return (result: result, root: widget, lifetime: lifetime);
    } catch (_) {
      lifetime.dispose();
      rethrow;
    } finally {
      capture.active = false;
      _capturing = false;
    }
  }
}

/// `runApp` wraps the app in a view, which can only be at the top of a tree.
/// Inside the runner, only what it wraps is wanted.
Widget unwrapView(Widget widget) => widget is View ? widget.child : widget;

final class _RootCapture {
  final root = Completer<Widget?>();
  bool active = true;
}
