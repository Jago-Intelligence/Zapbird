import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:zapbird_runner/kernel/session_keeper.dart';
import 'package:zapbird_transport/zapbird_transport.dart';

final class FakeLink implements SessionLink {
  @override
  bool isClosed = false;
  @override
  bool canResume = true;
  @override
  bool canRepair = false;
  var repairs = 0;
  @override
  DateTime? expiresAt;
  final renewals = <int>[];
  var resumes = 0;
  Object? renewFailure;
  final resumeFailures = <Object>[];

  @override
  Future<void> renew() async {
    if (renewFailure != null) throw renewFailure!;
    renewals.add(1);
    expiresAt = clock.add(const Duration(minutes: 15));
  }

  @override
  Future<void> resume() async {
    resumes++;
    if (resumeFailures.isNotEmpty) throw resumeFailures.removeAt(0);
    isClosed = false;
    expiresAt = clock.add(const Duration(minutes: 15));
  }

  @override
  Future<void> repair() async {
    repairs++;
    isClosed = false;
    canResume = true;
    expiresAt = clock.add(const Duration(minutes: 15));
  }

  DateTime clock = DateTime.utc(2026, 1, 1);
}

void main() {
  late FakeLink link;
  late SessionKeeper keeper;
  final statuses = <String>[];
  var resumedCalls = 0;
  final delays = <Duration>[];

  setUp(() {
    link = FakeLink()..expiresAt = DateTime.utc(2026, 1, 1, 0, 15);
    statuses.clear();
    delays.clear();
    resumedCalls = 0;
    keeper = SessionKeeper(
      link,
      now: () => link.clock,
      delay: (duration) async {
        delays.add(duration);
        link.clock = link.clock.add(duration);
      },
      onStatus: statuses.add,
      onResumed: () async => resumedCalls++,
    );
  });

  test('a fresh session is left alone', () async {
    expect(await keeper.keepAlive(), isTrue);
    expect(link.renewals, isEmpty);
  });

  test('a session that is half over is renewed', () async {
    await keeper.keepAlive();
    link.clock = DateTime.utc(2026, 1, 1, 0, 8);
    expect(await keeper.keepAlive(), isTrue);
    expect(link.renewals, hasLength(1));
    // It is fresh again.
    expect(await keeper.keepAlive(), isTrue);
    expect(link.renewals, hasLength(1));
  });

  test('a lost connection is resumed and the app is told', () async {
    link.isClosed = true;
    expect(await keeper.keepAlive(), isTrue);
    expect(link.resumes, 1);
    expect(resumedCalls, 1);
    expect(statuses, ['Reconnecting…', 'Reconnected']);
  });

  test(
    'it keeps trying with a growing pause while the computer is away',
    () async {
      link
        ..isClosed = true
        ..resumeFailures.addAll([
          const TransportException('timeout'),
          const TransportException('timeout'),
          const TransportException('timeout'),
          const TransportException('timeout'),
          const TransportException('timeout'),
        ]);
      expect(await keeper.keepAlive(), isTrue);
      expect(link.resumes, 6);
      expect(delays, [
        const Duration(milliseconds: 500),
        const Duration(seconds: 1),
        const Duration(seconds: 2),
        const Duration(seconds: 4),
        const Duration(seconds: 8),
      ]);
    },
  );

  test('it gives up after a while', () async {
    link
      ..isClosed = true
      ..resumeFailures.addAll(
        List.filled(500, const TransportException('timeout')),
      );
    expect(await keeper.keepAlive(), isFalse);
    expect(
      link.clock.difference(DateTime.utc(2026, 1, 1)).inMinutes,
      greaterThanOrEqualTo(10),
    );
  });

  test('a server that forgot the runner ends it at once', () async {
    link
      ..isClosed = true
      ..resumeFailures.add(const TransportException('http_401'));
    expect(await keeper.keepAlive(), isFalse);
    expect(link.resumes, 1);
  });

  test(
    'a server that forgot the runner is joined again with the QR code',
    () async {
      link
        ..isClosed = true
        ..canRepair = true
        ..resumeFailures.add(const TransportException('http_401'));
      expect(await keeper.keepAlive(), isTrue);
      expect(link.resumes, 1);
      expect(link.repairs, 1);
      expect(statuses, contains('Reconnected'));
    },
  );

  test('with no credential the QR code is used straight away', () async {
    link
      ..isClosed = true
      ..canResume = false
      ..canRepair = true;
    expect(await keeper.keepAlive(), isTrue);
    expect(link.resumes, 0);
    expect(link.repairs, 1);
  });

  test('nothing to resume with and no usable QR code ends it', () async {
    link
      ..isClosed = true
      ..canResume = false
      ..canRepair = false;
    expect(await keeper.keepAlive(), isFalse);
    expect(link.repairs, 0);
  });

  test('without a credential nothing can be recovered', () async {
    link
      ..isClosed = true
      ..canResume = false;
    expect(await keeper.keepAlive(), isFalse);
    expect(link.resumes, 0);
  });

  test('a session the server ended is resumed instead of renewed', () async {
    await keeper.keepAlive();
    link.clock = DateTime.utc(2026, 1, 1, 0, 8);
    link.renewFailure = const TransportException('http_401');
    expect(await keeper.keepAlive(), isTrue);
    expect(link.resumes, 1);
  });

  test(
    'a failed renewal that leaves the session open is tried again',
    () async {
      await keeper.keepAlive();
      link.clock = DateTime.utc(2026, 1, 1, 0, 8);
      link.renewFailure = const TransportException('timeout');
      expect(await keeper.keepAlive(), isTrue);
      expect(link.resumes, 0);
      link.renewFailure = null;
      expect(await keeper.keepAlive(), isTrue);
      expect(link.renewals, hasLength(1));
    },
  );
  test(
    'cancelling reconnect interrupts backoff and prevents further resumes',
    () async {
      link
        ..isClosed = true
        ..resumeFailures.add(const TransportException('timeout'));
      final gate = Completer<void>();
      keeper = SessionKeeper(
        link,
        delay: (_) => gate.future,
        onStatus: statuses.add,
      );
      final pending = keeper.keepAlive();
      await Future<void>.delayed(Duration.zero);
      keeper.cancel();
      expect(await pending, isFalse);
      expect(link.resumes, 1);
      expect(await keeper.keepAlive(), isFalse);
      expect(link.resumes, 1);
      expect(statuses, ['Reconnecting…']);
    },
  );
  test(
    'a late resume response after cancellation cannot report reconnected',
    () async {
      final slow = _SlowLink()..isClosed = true;
      keeper = SessionKeeper(
        slow,
        onStatus: statuses.add,
        onResumed: () async => resumedCalls++,
      );
      final pending = keeper.keepAlive();
      await Future<void>.delayed(Duration.zero);
      keeper.cancel();
      slow.gate.complete();
      expect(await pending, isFalse);
      expect(statuses, ['Reconnecting…']);
      expect(resumedCalls, 0);
    },
  );
}

final class _SlowLink extends FakeLink {
  final gate = Completer<void>();
  @override
  Future<void> resume() async {
    resumes++;
    await gate.future;
    isClosed = false;
  }
}
