import 'dart:typed_data';

import 'package:test/test.dart';
import 'package:zapbird_protocol/zapbird_protocol.dart';
import 'package:zapbird_runtime/zapbird_runtime.dart';

/// What a [PatchTarget] must do whatever it runs on. The same cases are run
/// against the real engine when one is available; until then a table-backed
/// channel stands in, so these show the contract and the wrapper, not the VM.
abstract interface class ConformanceHarness {
  PatchTarget get target;

  /// What `Owner.name` returns now, as called through code that existed before.
  Object? call(String member);

  /// Stages replacement bodies and returns a patch for them.
  ReloadPatch stage(Map<String, Object?> bodies);

  /// Makes `Owner.name` run, so replacing it must be refused.
  void markRunning(String member);
}

String _hex(String s) => s.padRight(64, '0');

PatchMember member(String name, Set<String> features) => PatchMember(
  library: 'package:app/main.dart',
  owner: name.split('.').first,
  name: name.split('.').last,
  kind: PatchMemberKind.method,
  signature: _hex('e'),
  body: _hex('c'),
  features: features,
);

ReloadPatch patch(Iterable<String> names, Set<String> features) => ReloadPatch(
  base: _hex('a'),
  target: _hex('b'),
  baseModule: 'm1',
  targetModule: 'm2',
  members: [for (final n in names) member(n, features)],
);

void conformance(ConformanceHarness Function() make) {
  late ConformanceHarness h;
  final literal = {PatchFeature.literalReturn};
  setUp(() => h = make());
  Uint8List bytes() => Uint8List(1);

  test('prepare alone changes nothing', () async {
    final p = h.stage({'A.x': 'new'});
    await h.target.prepare(p, bytes());
    expect(h.call('A.x'), 'old');
  });

  test('apply replaces every member and revert restores them', () async {
    final p = h.stage({'A.x': 'new x', 'B.y': 'new y'});
    final applied = await (await h.target.prepare(p, bytes())).apply();
    expect([h.call('A.x'), h.call('B.y')], ['new x', 'new y']);
    await applied.revert();
    expect([h.call('A.x'), h.call('B.y')], ['old', 'old']);
  });

  test(
    'one bad member rejects the whole patch before anything changes',
    () async {
      h.stage({'A.x': 'new x'});
      final p = patch(['A.x', 'Missing.m'], literal);
      await expectLater(
        h.target.prepare(p, bytes()),
        throwsA(isA<PatchRejected>()),
      );
      expect(h.call('A.x'), 'old');
      // A rejected prepare leaves the target usable.
      final ok = h.stage({'A.x': 'again'});
      await (await h.target.prepare(ok, bytes())).apply();
      expect(h.call('A.x'), 'again');
    },
  );

  test('a method that is running is refused', () async {
    final p = h.stage({'A.x': 'new'});
    h.markRunning('A.x');
    await expectLater(
      h.target.prepare(p, bytes()),
      throwsA(isA<PatchRejected>()),
    );
    expect(h.call('A.x'), 'old');
  });

  test('features the target does not list are refused, not applied', () async {
    h.stage({'A.x': 'new'});
    final p = patch(['A.x'], {PatchFeature.generator});
    expect(h.target.features.contains(PatchFeature.generator), isFalse);
    await expectLater(
      h.target.prepare(p, bytes()),
      throwsA(isA<PatchRejected>()),
    );
    expect(h.call('A.x'), 'old');
  });

  test('a discarded patch changes nothing and frees the target', () async {
    final p = h.stage({'A.x': 'new'});
    await (await h.target.prepare(p, bytes())).discard();
    expect(h.call('A.x'), 'old');
    await (await h.target.prepare(p, bytes())).apply();
    expect(h.call('A.x'), 'new');
  });

  test('a handle works once and only one patch is pending', () async {
    final p = h.stage({'A.x': 'new'});
    final first = await h.target.prepare(p, bytes());
    await expectLater(
      h.target.prepare(p, bytes()),
      throwsA(isA<PatchRejected>()),
    );
    final applied = await first.apply();
    await expectLater(first.apply(), throwsStateError);
    await applied.revert();
    await expectLater(applied.revert(), throwsStateError);
  });

  test(
    'through the coordinator a failed redraw puts the old body back',
    () async {
      final p = h.stage({'A.x': 'new'});
      var draws = 0;
      final coordinator = PatchCoordinator(
        target: h.target,
        digest: p.base,
        reassemble: () async {
          if (draws++ == 0) throw StateError('build failed');
        },
      );
      final result = await coordinator.apply(PatchAvailable(p), bytes);
      expect(result.outcome, PatchOutcome.failed);
      expect(h.call('A.x'), 'old');
      expect(draws, 2);
    },
  );
}
