import 'dart:async';
import 'dart:io';

/// Keeps an eye on what a running server depends on and says so when it stops
/// being true, instead of leaving phones to fail without a reason.
///
/// The session certificate is good for a few days, and it names the computer's
/// address. When either runs out, every phone is turned away, and only a new
/// start (with a new QR code) helps.
final class ServerWatchdog {
  ServerWatchdog({
    required this.address,
    required this.certificateExpires,
    required this.notice,
    required this.onProblem,
    DateTime Function()? now,
    Future<List<String>> Function()? addresses,
    this.interval = const Duration(seconds: 30),
    this.warnBefore = const Duration(minutes: 30),
    this.missesAllowed = 3,
  }) : _now = now ?? DateTime.now,
       _addresses = addresses ?? _localAddresses;

  final String address;
  final DateTime certificateExpires;
  final void Function(String line) notice;
  final void Function(String message) onProblem;
  final Duration interval;
  final Duration warnBefore;

  /// How many checks in a row may miss the address before it counts. A network
  /// that is coming back after sleep is not a changed address.
  final int missesAllowed;
  final DateTime Function() _now;
  final Future<List<String>> Function() _addresses;
  Timer? _timer;
  var _warned = false;
  var _misses = 0;
  var _reported = false;

  void start() {
    _timer ??= Timer.periodic(interval, (_) => unawaited(check()));
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
  }

  /// One look. Public so a test can drive it.
  Future<void> check() async {
    if (_reported) return;
    final left = certificateExpires.difference(_now());
    if (left <= Duration.zero) {
      _problem(
        'The certificate of this session has expired, so phones can no longer '
        'connect. Stop and run zapbird start again, then scan the new QR code.',
      );
      return;
    }
    if (!_warned && left <= warnBefore) {
      _warned = true;
      notice(
        'The certificate of this session expires in ${left.inMinutes} minutes. '
        'Restart zapbird start before then, and scan the new QR code.',
      );
    }
    final List<String> current;
    try {
      current = await _addresses();
    } on Object {
      return;
    }
    if (current.contains(address)) {
      _misses = 0;
      return;
    }
    if (++_misses >= missesAllowed) {
      _problem(
        'This computer no longer has the address $address (the network '
        'changed). Phones cannot reach the server. Stop and run zapbird '
        'start again, then scan the new QR code.',
      );
    }
  }

  void _problem(String message) {
    _reported = true;
    stop();
    onProblem(message);
  }
}

Future<List<String>> _localAddresses() async => [
  for (final device in await NetworkInterface.list(
    type: InternetAddressType.IPv4,
    includeLoopback: true,
  ))
    for (final address in device.addresses) address.address,
];
