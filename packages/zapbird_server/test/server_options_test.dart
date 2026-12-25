import 'dart:io';

import 'package:test/test.dart';
import 'package:zapbird_protocol/zapbird_protocol.dart';
import 'package:zapbird_runtime/zapbird_runtime.dart';
import 'package:zapbird_server/zapbird_server.dart';

void main() {
  test('start without project selects the caller directory', () {
    final options = ServerOptions.parse([]);
    expect(options.project.absolute.path, Directory('.').absolute.path);
    expect(options.kernel, isTrue);
  });
  test('an explicit project overrides the caller directory', () {
    const path = 'another app';
    expect(ServerOptions.parse(['--project', path]).project.path, path);
  });
  test('session duration defaults to fifteen minutes', () {
    expect(
      ServerOptions.parse([]).sessionLifetime,
      const Duration(minutes: 15),
    );
  });
  test(
    'short sessions are explicit and cannot extend the default lifetime',
    () {
      expect(
        ServerOptions.parse(['--session-seconds', '60']).sessionLifetime,
        const Duration(seconds: 60),
      );
      for (final value in ['0', '-1', '901', 'bad']) {
        expect(
          () => ServerOptions.parse(['--session-seconds', value]),
          throwsArgumentError,
        );
      }
    },
  );
  test('pairing store rejects invalid session lifetimes', () {
    for (final lifetime in [Duration.zero, const Duration(minutes: 16)]) {
      expect(
        () => PairingStore(runtime: widgetProfile, sessionLifetime: lifetime),
        throwsArgumentError,
      );
    }
  });
  test('short expiry is advertised and enforced at the boundary', () {
    var ticks = 0;
    final now = DateTime.utc(2030);
    final store = PairingStore(
      runtime: widgetProfile,
      ticks: () => ticks,
      now: () => now,
      sessionLifetime: const Duration(seconds: 60),
    );
    final response = store.redeem(
      PairRequest.fromJson({
        'schemaVersion': 1,
        'secret': store.secret,
        'runtime': widgetProfile.toJson(),
      }),
    );
    expect(response.expiresAt, now.add(const Duration(seconds: 60)));
    ticks = 59999;
    store.authorize('Bearer ${response.token}');
    ticks = 60000;
    expect(
      () => store.authorize('Bearer ${response.token}'),
      throwsA(isA<ServerException>()),
    );
  });
}
