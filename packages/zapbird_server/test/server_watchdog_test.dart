import 'package:test/test.dart';
import 'package:zapbird_server/src/startup/server_watchdog.dart';

void main() {
  late DateTime now;
  late List<String> addresses;
  late List<String> notices;
  late List<String> problems;
  late ServerWatchdog watchdog;

  setUp(() {
    now = DateTime.utc(2026, 1, 1, 12);
    addresses = ['192.168.1.20', '127.0.0.1'];
    notices = [];
    problems = [];
    watchdog = ServerWatchdog(
      address: '192.168.1.20',
      certificateExpires: DateTime.utc(2026, 1, 4, 12),
      notice: notices.add,
      onProblem: problems.add,
      now: () => now,
      addresses: () async => addresses,
    );
  });

  test('a healthy server says nothing', () async {
    await watchdog.check();
    expect(notices, isEmpty);
    expect(problems, isEmpty);
  });

  test(
    'the certificate running out is announced once, ahead of time',
    () async {
      now = DateTime.utc(2026, 1, 4, 11, 40);
      await watchdog.check();
      await watchdog.check();
      expect(notices, hasLength(1));
      expect(notices.single, contains('20 minutes'));
      expect(problems, isEmpty);
    },
  );

  test('an expired certificate stops the server with a reason', () async {
    now = DateTime.utc(2026, 1, 4, 12, 1);
    await watchdog.check();
    await watchdog.check();
    expect(problems, hasLength(1));
    expect(problems.single, contains('expired'));
    expect(problems.single, contains('new QR'));
  });

  test('a changed address is reported after it stays gone', () async {
    addresses = ['10.0.0.9'];
    await watchdog.check();
    await watchdog.check();
    expect(problems, isEmpty, reason: 'a network coming back is not a change');
    await watchdog.check();
    expect(problems.single, contains('192.168.1.20'));
  });

  test('an address that comes back is forgiven', () async {
    addresses = [];
    await watchdog.check();
    await watchdog.check();
    addresses = ['192.168.1.20'];
    await watchdog.check();
    addresses = [];
    await watchdog.check();
    await watchdog.check();
    expect(problems, isEmpty);
  });
}
