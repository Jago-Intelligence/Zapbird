import 'package:test/test.dart';
import 'package:zapbird_protocol/zapbird_protocol.dart';
import 'package:zapbird_runtime/zapbird_runtime.dart';
import 'package:zapbird_server/zapbird_server.dart';

void main() {
  clockTests();
  var ticks = 0;
  PairingStore make({bool singleUse = false, Duration? lifetime}) {
    ticks = 0;
    return PairingStore(
      runtime: kernelProfile,
      ticks: () => ticks,
      singleUse: singleUse,
      pairingLifetime: lifetime ?? PairingStore.defaultPairingLifetime,
    );
  }

  PairRequest request(String secret) => PairRequest.fromJson({
    'schemaVersion': 1,
    'secret': secret,
    'runtime': kernelProfile.toJson(),
  });

  int status(void Function() call) {
    try {
      call();
      return 200;
    } on ServerException catch (e) {
      return e.status;
    }
  }

  test('the same QR works again after a runner restarts', () {
    final store = make();
    final secret = store.secret;
    final first = store.redeem(request(secret)).token;
    ticks += 60 * 60 * 1000;
    final second = store.redeem(request(secret)).token;
    expect(second, isNot(first));
    expect(store.secret, secret);
    // The first session ended with its own fifteen minutes, not with the second.
    expect(status(() => store.authorize('Bearer $first')), 401);
    expect(status(() => store.authorize('Bearer $second')), 200);
  });

  test('it lasts a day and not longer', () {
    final store = make();
    final secret = store.secret;
    ticks = 23 * 60 * 60 * 1000;
    expect(status(() => store.redeem(request(secret))), 200);
    ticks = 24 * 60 * 60 * 1000 + 1;
    expect(status(() => store.redeem(request(secret))), 401);
  });

  test('the expiry in the ticket is a day away', () {
    final store = make();
    final left = store.pairingExpiresAt.difference(DateTime.now().toUtc());
    expect(left, greaterThan(const Duration(hours: 23)));
    expect(left, lessThanOrEqualTo(const Duration(hours: 24)));
  });

  test('a single use QR works once', () {
    final store = make(singleUse: true);
    final secret = store.secret;
    expect(status(() => store.redeem(request(secret))), 200);
    expect(status(() => store.redeem(request(secret))), 401);
  });

  test('a new QR ends the old one', () {
    final store = make();
    final old = store.secret;
    store.rotate();
    expect(store.secret, isNot(old));
    expect(status(() => store.redeem(request(old))), 401);
  });

  test('guessing is slowed, but good rejoins are never counted', () {
    final store = make();
    final secret = store.secret;
    for (var i = 0; i < 20; i++) {
      expect(status(() => store.redeem(request(secret))), 200);
    }
    for (var i = 0; i < 5; i++) {
      expect(status(() => store.redeem(request('x' * 43))), 401);
    }
    expect(status(() => store.redeem(request(secret))), 429);
    ticks += 61000;
    expect(status(() => store.redeem(request(secret))), 200);
  });

  test('two phones can use the same QR without taking it from each other', () {
    final store = make();
    final secret = store.secret;
    final first = store.redeem(request(secret)).token;
    ticks += 60 * 1000;
    final second = store.redeem(request(secret)).token;
    expect(status(() => store.authorize('Bearer $first')), 200);
    expect(status(() => store.authorize('Bearer $second')), 200);
    store.revoke('Bearer $first');
    expect(status(() => store.authorize('Bearer $first')), 401);
    expect(status(() => store.authorize('Bearer $second')), 200);
  });

  test('the oldest phone is dropped after eight', () {
    final store = make();
    final secret = store.secret;
    final tokens = [
      for (var i = 0; i < PairingStore.maxSessions + 1; i++)
        store.redeem(request(secret)).token,
    ];
    expect(status(() => store.authorize('Bearer ${tokens.first}')), 401);
    expect(status(() => store.authorize('Bearer ${tokens.last}')), 200);
  });

  test('one address guessing cannot lock out the others', () {
    final store = make();
    final secret = store.secret;
    for (var i = 0; i < 5; i++) {
      expect(
        status(() => store.redeem(request('x' * 43), address: '10.0.0.66')),
        401,
      );
    }
    expect(
      status(() => store.redeem(request(secret), address: '10.0.0.66')),
      429,
    );
    expect(
      status(() => store.redeem(request(secret), address: '10.0.0.5')),
      200,
    );
  });

  test('guessing from many addresses is still limited as a whole', () {
    final store = make();
    final secret = store.secret;
    for (var i = 0; i < 40; i++) {
      status(() => store.redeem(request('x' * 43), address: '10.0.1.$i'));
    }
    expect(
      status(() => store.redeem(request(secret), address: '10.0.2.1')),
      429,
    );
    ticks += 61000;
    expect(
      status(() => store.redeem(request(secret), address: '10.0.2.1')),
      200,
    );
  });

  test('a lifetime over a day is refused', () {
    expect(
      () => make(lifetime: const Duration(hours: 25)),
      throwsArgumentError,
    );
  });

  test('--qr-hours and --single-use-qr are read', () {
    final options = ServerOptions.parse(['--qr-hours', '3', '--single-use-qr']);
    expect(options.qrLifetime, const Duration(hours: 3));
    expect(options.singleUseQr, isTrue);
    expect(ServerOptions.parse([]).qrLifetime, const Duration(hours: 24));
    expect(
      () => ServerOptions.parse(['--qr-hours', '25']),
      throwsArgumentError,
    );
    expect(() => ServerOptions.parse(['--qr-hours', '0']), throwsArgumentError);
  });
}

void clockTests() {
  group('the clock behind the deadlines', () {
    test('time asleep counts, although the stopwatch stood still', () {
      var monotonic = 0;
      var wall = 1000000;
      final clock = PairingStore.elapsedClock(
        monotonic: () => monotonic,
        wall: () => wall,
      );
      expect(clock(), 0);
      monotonic = 60000;
      wall += 60000;
      expect(clock(), 60000);
      wall += 8 * 60 * 60 * 1000;
      expect(clock(), 60000 + 8 * 60 * 60 * 1000);
    });

    test('setting the clock back gives no extra time', () {
      var monotonic = 0;
      var wall = 5000000;
      final clock = PairingStore.elapsedClock(
        monotonic: () => monotonic,
        wall: () => wall,
      );
      monotonic = 120000;
      wall += 120000;
      expect(clock(), 120000);
      wall -= 3 * 60 * 60 * 1000;
      monotonic = 130000;
      expect(clock(), 130000);
      monotonic = 140000;
      expect(clock(), 140000);
    });
  });
}
