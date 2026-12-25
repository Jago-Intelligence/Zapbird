import 'dart:convert';
import 'dart:math';
import 'package:crypto/crypto.dart';
import 'package:zapbird_protocol/zapbird_protocol.dart';
import 'server_exception.dart';

final class PairingStore {
  PairingStore({
    required this.runtime,
    int Function()? ticks,
    DateTime Function()? now,
    this.sessionLifetime = const Duration(minutes: 15),
    this.pairingLifetime = defaultPairingLifetime,
    this.singleUse = false,
    this.hardExpiry,
  }) {
    if (pairingLifetime <= Duration.zero ||
        pairingLifetime > maxPairingLifetime) {
      throw ArgumentError.value(pairingLifetime, 'pairingLifetime');
    }
    if (sessionLifetime <= Duration.zero ||
        sessionLifetime > const Duration(minutes: 15)) {
      throw ArgumentError.value(sessionLifetime, 'sessionLifetime');
    }
    _ticks = ticks ?? elapsedClock();
    _now = now ?? () => DateTime.now().toUtc();
    rotate();
  }
  final RuntimeDescriptor runtime;
  final Duration sessionLifetime;

  /// How long the QR code and link stay good. They can be used again and again
  /// in that time, for example when the runner app is closed and opened, unless
  /// [singleUse] is set. Stopping the server ends them, and so does a new QR.
  final Duration pairingLifetime;
  final bool singleUse;

  /// A QR code never outlives this, such as the server's certificate.
  final DateTime? hardExpiry;
  static const defaultPairingLifetime = Duration(hours: 24);
  static const maxPairingLifetime = Duration(hours: 24);
  late final int Function() _ticks;

  /// Milliseconds since it was made, for deadlines. A stopwatch alone stops
  /// while the computer sleeps, which would make a "24 hour" QR code last
  /// longer. So the wall clock counts too, and whichever is ahead wins. The
  /// value never goes back, so setting the clock back gains nothing.
  static int Function() elapsedClock({
    int Function()? monotonic,
    int Function()? wall,
  }) {
    final stopwatch = Stopwatch()..start();
    final readMonotonic = monotonic ?? () => stopwatch.elapsedMilliseconds;
    final readWall = wall ?? () => DateTime.now().millisecondsSinceEpoch;
    final startedWall = readWall();
    var last = 0;
    return () {
      final value = [
        readMonotonic(),
        readWall() - startedWall,
        last,
      ].reduce((a, b) => a > b ? a : b);
      return last = value;
    };
  }

  late final DateTime Function() _now;
  final _random = Random.secure();
  late String _secret;
  late List<int> _secretHash;
  late int _pairDeadline;
  bool _consumed = false;

  /// The phones that are paired. Several can share one QR code, so two people on
  /// one team do not take the session from each other.
  final List<_Session> _sessions = [];
  static const maxSessions = 8;

  /// Wrong guesses and resume attempts in the last minute, for each address and
  /// for everyone. One address that guesses cannot lock out the others.
  final Map<String, List<int>> _failures = {};
  final List<int> _allFailures = [];
  final Map<String, List<int>> _resumes = {};
  final List<int> _allResumes = [];
  static const _failuresPerAddress = 5;
  static const _failuresInTotal = 40;
  static const _resumesPerAddress = 30;
  static const _resumesInTotal = 120;

  /// How long a session can be kept going by renewing it or resuming it.
  static const maxSessionAge = Duration(hours: 12);
  String get secret => _secret;
  late DateTime pairingExpiresAt;

  String _credential() => base64UrlEncode(
    List.generate(32, (_) => _random.nextInt(256)),
  ).replaceAll('=', '');
  List<int> _hash(String value) => sha256.convert(utf8.encode(value)).bytes;
  bool _equal(List<int> a, List<int> b) {
    var difference = 0;
    for (var i = 0; i < a.length; i++) {
      difference |= a[i] ^ b[i];
    }
    return difference == 0;
  }

  void rotate() {
    _secret = _credential();
    _secretHash = _hash(_secret);
    var life = pairingLifetime;
    final limit = hardExpiry?.difference(_now());
    if (limit != null && limit < life) {
      life = limit.isNegative ? Duration.zero : limit;
    }
    _pairDeadline = _ticks() + life.inMilliseconds;
    pairingExpiresAt = _now().add(life);
    _consumed = false;
    _sessions.clear();
  }

  /// True when [times] already holds [limit] entries from the last minute.
  static bool _full(List<int> times, int now, int limit) {
    times.removeWhere((time) => now - time >= 60000);
    return times.length >= limit;
  }

  static List<int> _of(Map<String, List<int>> map, String address, int now) {
    if (map.length > 1024) {
      map.removeWhere((_, times) {
        times.removeWhere((time) => now - time >= 60000);
        return times.isEmpty;
      });
    }
    return map.putIfAbsent(address, () => []);
  }

  PairResponse redeem(PairRequest request, {String address = ''}) {
    final now = _ticks();
    final mine = _of(_failures, address, now);
    if (_full(mine, now, _failuresPerAddress) ||
        _full(_allFailures, now, _failuresInTotal)) {
      throw const ServerException(429);
    }
    if (_consumed ||
        now >= _pairDeadline ||
        !_equal(_hash(request.secret), _secretHash)) {
      // Only wrong guesses count, so a runner that rejoins often is never locked out.
      mine.add(now);
      _allFailures.add(now);
      throw const ServerException(401);
    }
    if (!runtime.matches(request.runtime)) throw const ServerException(409);
    final token = _credential();
    _sessions.add(
      _Session(
        _hash(token),
        now + sessionLifetime.inMilliseconds,
        now + maxSessionAge.inMilliseconds,
      ),
    );
    while (_sessions.length > maxSessions) {
      _sessions.removeAt(0);
    }
    if (singleUse) {
      _consumed = true;
      _secret = '';
    }
    return PairResponse.fromJson({
      'schemaVersion': 1,
      'token': token,
      'expiresAt': _now().add(sessionLifetime).millisecondsSinceEpoch,
    });
  }

  /// The paired phone that [header] belongs to. Every session is compared, so
  /// the time it takes does not say which one matched.
  _Session _find(String? header) {
    final token = header?.startsWith('Bearer ') == true
        ? header!.substring(7)
        : '';
    if (token.length != 43 || !credentialPattern.hasMatch(token)) {
      throw const ServerException(401);
    }
    final hash = _hash(token);
    final now = _ticks();
    _Session? found;
    for (final session in _sessions) {
      if (_equal(hash, session.hash) && now < session.deadline) {
        found = session;
      }
    }
    if (found == null) throw const ServerException(401);
    return found;
  }

  void authorize(String? header) {
    _find(header);
  }

  void revoke(String? header) {
    _sessions.remove(_find(header));
  }

  /// Extends the session by its lifetime, up to [maxSessionAge] from pairing.
  PairResponse renew(String? header) {
    final session = _find(header);
    final now = _ticks();
    final deadline = now + sessionLifetime.inMilliseconds;
    session.deadline = deadline > session.hardDeadline
        ? session.hardDeadline
        : deadline;
    return PairResponse.fromJson({
      'schemaVersion': 1,
      'token': header!.substring(7),
      'expiresAt': _now()
          .add(Duration(milliseconds: session.deadline - now))
          .millisecondsSinceEpoch,
    });
  }

  /// A credential the runner keeps so it can rejoin after losing its session,
  /// for example when the network drops. It is good until the session's age
  /// limit, and only for this server run.
  ResumeGrant grantResume(String? header) {
    final session = _find(header);
    final credential = _credential();
    session.resumeHash = _hash(credential);
    session.resumeDeadline = session.hardDeadline;
    return ResumeGrant.fromJson({'schemaVersion': 1, 'resume': credential});
  }

  /// A new session for a runner that proves it held the old one.
  PairResponse redeemResume(ResumeRequest request, {String address = ''}) {
    final now = _ticks();
    final mine = _of(_resumes, address, now);
    if (_full(mine, now, _resumesPerAddress) ||
        _full(_allResumes, now, _resumesInTotal)) {
      throw const ServerException(429);
    }
    mine.add(now);
    _allResumes.add(now);
    final hash = _hash(request.resume);
    _Session? found;
    for (final session in _sessions) {
      final stored = session.resumeHash;
      if (stored != null &&
          _equal(hash, stored) &&
          now < session.resumeDeadline) {
        found = session;
      }
    }
    if (found == null) throw const ServerException(401);
    if (!runtime.matches(request.runtime)) throw const ServerException(409);
    final token = _credential();
    found.hash = _hash(token);
    final deadline = now + sessionLifetime.inMilliseconds;
    found.deadline = deadline > found.hardDeadline
        ? found.hardDeadline
        : deadline;
    return PairResponse.fromJson({
      'schemaVersion': 1,
      'token': token,
      'expiresAt': _now()
          .add(Duration(milliseconds: found.deadline - now))
          .millisecondsSinceEpoch,
    });
  }

  void clear() {
    _sessions.clear();
    _secret = '';
    _consumed = true;
  }
}

/// One paired phone.
final class _Session {
  _Session(this.hash, this.deadline, this.hardDeadline);
  List<int> hash;
  int deadline;
  final int hardDeadline;
  List<int>? resumeHash;
  int resumeDeadline = 0;
}
