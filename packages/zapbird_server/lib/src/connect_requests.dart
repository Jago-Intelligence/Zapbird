import 'dart:async';
import 'package:zapbird_runtime/zapbird_runtime.dart';

enum ConnectOutcome { approved, refused, expired }

/// A phone asking to connect without a QR code, until the person at the
/// computer allows or refuses it.
final class PendingConnect {
  PendingConnect({
    required this.id,
    required this.address,
    required this.device,
    required this.code,
  });

  final int id;
  final String address;
  final String device;
  final String code;
  final _decision = Completer<ConnectOutcome>();

  String get shownCode => showPairingCode(code);
}

/// Holds the requests that are waiting for a decision.
///
/// Nothing is given to a phone before the person allows it, and the person
/// allows it after comparing the code on the phone with the one shown here, which
/// both come from the certificate the phone saw. There are few places, one per
/// address, and each waits only so long.
final class ConnectRequests {
  ConnectRequests({
    required this.certificate,
    this.onRequest,
    this.timeout = const Duration(minutes: 2),
    this.capacity = 3,
  });

  final List<int> certificate;
  final Duration timeout;
  final int capacity;
  void Function(PendingConnect)? onRequest;

  final _pending = <PendingConnect>[];
  var _next = 0;

  List<PendingConnect> get pending => List.unmodifiable(_pending);

  /// False when there is no room for another request.
  bool get hasRoom => _pending.length < capacity;

  Future<ConnectOutcome> submit({
    required String nonce,
    required String device,
    required String address,
  }) {
    final same = _pending.where((p) => p.address == address).toList();
    for (final old in same) {
      _finish(old, ConnectOutcome.refused);
    }
    final request = PendingConnect(
      id: ++_next,
      address: address,
      device: device,
      code: pairingCode(certificate, nonce),
    );
    _pending.add(request);
    onRequest?.call(request);
    return request._decision.future.timeout(
      timeout,
      onTimeout: () {
        _finish(request, ConnectOutcome.expired);
        return ConnectOutcome.expired;
      },
    );
  }

  /// Allows the oldest request, or the one with [id]. False if there was none.
  bool approve([int? id]) => _decide(id, ConnectOutcome.approved);

  bool refuse([int? id]) => _decide(id, ConnectOutcome.refused);

  /// Allows the request whose code is [typed], digits with or without a space.
  /// The person reads the code on the phone and types it here, so allowing
  /// someone means having compared the two. False when no waiting request has
  /// that code.
  bool approveCode(String typed) {
    final digits = typed.replaceAll(RegExp(r'\s'), '');
    if (!RegExp(r'^[0-9]{6}$').hasMatch(digits)) return false;
    final match = _pending.where((p) => p.code == digits).firstOrNull;
    if (match == null) return false;
    _finish(match, ConnectOutcome.approved);
    return true;
  }

  bool _decide(int? id, ConnectOutcome outcome) {
    final target = id == null
        ? _pending.firstOrNull
        : _pending.where((p) => p.id == id).firstOrNull;
    if (target == null) return false;
    _finish(target, outcome);
    return true;
  }

  void _finish(PendingConnect request, ConnectOutcome outcome) {
    _pending.remove(request);
    if (!request._decision.isCompleted) request._decision.complete(outcome);
  }
}
