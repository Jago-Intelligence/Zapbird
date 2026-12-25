import 'dart:async';
import 'package:zapbird_transport/zapbird_transport.dart';

/// The parts of a connection that keeping a session alive needs.
abstract interface class SessionLink {
  bool get isClosed;
  bool get canResume;
  bool get canRepair;
  DateTime? get expiresAt;
  Future<void> renew();
  Future<void> resume();
  Future<void> repair();
}

/// Keeps a paired session going: renews it before it ends, and rejoins it with
/// the saved credential when it is lost, for example after a network drop.
final class SessionKeeper {
  SessionKeeper(
    this._link, {
    DateTime Function()? now,
    Future<void> Function(Duration)? delay,
    this.onStatus,
    this.onResumed,
    this.giveUpAfter = const Duration(minutes: 10),
  }) : _now = now ?? DateTime.now,
       _delay = delay ?? Future<void>.delayed;

  final _cancelled = Completer<void>();
  bool get cancelled => _cancelled.isCompleted;
  void cancel() {
    if (!cancelled) _cancelled.complete();
  }

  final SessionLink _link;
  final DateTime Function() _now;
  final Future<void> Function(Duration) _delay;

  /// Short text for the person looking at the phone.
  final void Function(String message)? onStatus;

  /// Called after a session was re-established.
  final Future<void> Function()? onResumed;

  /// How long to keep trying while the computer cannot be reached.
  final Duration giveUpAfter;

  /// Call it regularly. It renews a session that is half over and recovers a
  /// lost one. Returns false when the session is gone for good and only a new
  /// QR code helps.
  Future<bool> keepAlive() async {
    if (cancelled) return false;
    if (_link.isClosed) return _recover();
    final expires = _link.expiresAt;
    if (expires != null && expires.difference(_now()) < _halfLife(expires)) {
      try {
        await _link.renew();
      } on Object catch (error) {
        if (_isFinal(error)) return _recover();
        // A hiccup. The session may still be good, so try again next time.
        if (_link.isClosed) return _recover();
      }
    }
    return !cancelled;
  }

  Duration? _seen;

  /// Half the session's length, measured the first time it is seen.
  Duration _halfLife(DateTime expires) {
    _seen ??= expires.difference(_now());
    return _seen! ~/ 2;
  }

  bool _isFinal(Object error) =>
      error is TransportException &&
      {
        'http_401',
        'http_409',
        'session_expired',
        'cannot_resume',
      }.contains(error.code);

  Future<bool> _recover() async {
    if (cancelled || !(_link.canResume || _link.canRepair)) return false;
    final started = _now();
    var wait = const Duration(milliseconds: 500);
    while (!cancelled) {
      onStatus?.call('Reconnecting…');
      try {
        await _rejoin();
        if (cancelled) return false;
        _seen = null;
        onStatus?.call('Reconnected');
        await onResumed?.call();
        return true;
      } on TransportException catch (error) {
        // The computer no longer knows this runner, or the QR code is no good.
        if (error.code == 'http_401' ||
            error.code == 'http_409' ||
            error.code == 'cannot_repair') {
          return false;
        }
        if (!(_link.canResume || _link.canRepair)) return false;
      } on Object {
        // The computer cannot be reached yet.
      }
      if (_now().difference(started) > giveUpAfter) return false;
      await Future.any<void>([_delay(wait), _cancelled.future]);
      wait = wait * 2 > const Duration(seconds: 10)
          ? const Duration(seconds: 10)
          : wait * 2;
    }
    return false;
  }

  /// Joins again with the saved credential, or, when the computer no longer
  /// knows it, with the same QR code, which stays good for a day.
  Future<void> _rejoin() async {
    if (_link.canResume) {
      try {
        await _link.resume();
        return;
      } on TransportException catch (error) {
        final refused = error.code == 'http_401' || error.code == 'http_409';
        if (!refused || !_link.canRepair) rethrow;
      }
    }
    await _link.repair();
  }
}
