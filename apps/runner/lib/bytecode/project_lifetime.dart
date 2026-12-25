import 'dart:async';

/// Owns timers created while a project's entrypoint runs.
/// Native resources and subscriptions still need the project's own disposal.
final class ProjectLifetime {
  final Set<Timer> _timers = {};
  bool _closed = false;
  bool get closed => _closed;

  Future<T> run<T>(Future<T> Function() body) => runZoned(
    body,
    zoneSpecification: ZoneSpecification(
      createTimer: (self, parent, zone, duration, callback) {
        late _OwnedTimer timer;
        timer = _OwnedTimer(
          parent.createTimer(zone, duration, () {
            _timers.remove(timer);
            if (!_closed) callback();
          }),
          () => _timers.remove(timer),
        );
        if (_closed) {
          timer.cancel();
        } else {
          _timers.add(timer);
        }
        return timer;
      },
      createPeriodicTimer: (self, parent, zone, duration, callback) {
        late _OwnedTimer timer;
        timer = _OwnedTimer(
          parent.createPeriodicTimer(zone, duration, (_) {
            if (!_closed) callback(timer);
          }),
          () => _timers.remove(timer),
        );
        if (_closed) {
          timer.cancel();
        } else {
          _timers.add(timer);
        }
        return timer;
      },
    ),
  );

  void dispose() {
    if (_closed) return;
    _closed = true;
    for (final timer in _timers.toList()) {
      timer.cancel();
    }
    _timers.clear();
  }
}

final class _OwnedTimer implements Timer {
  _OwnedTimer(this._timer, this._onCancel);
  final Timer _timer;
  final void Function() _onCancel;
  @override
  bool get isActive => _timer.isActive;
  @override
  int get tick => _timer.tick;
  @override
  void cancel() {
    _timer.cancel();
    _onCancel();
  }
}
