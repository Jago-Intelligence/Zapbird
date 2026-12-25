import 'dart:typed_data';

import 'package:test/test.dart';
import 'package:zapbird_protocol/zapbird_protocol.dart';
import 'package:zapbird_runtime/zapbird_runtime.dart';

import 'support/fake_patch_target.dart';

String hex(String s) => s.padRight(64, '0');
Uint8List bytes() => Uint8List(1);

void main() {
  late FakeTarget target;
  late PatchCoordinator coordinator;
  var reassembles = 0;
  Future<void> Function() onReassemble = () async {};
  late String label;

  setUp(() {
    reassembles = 0;
    onReassemble = () async {};
    label = 'before';
    target = FakeTarget({keyOf('S', 'label'): () => label});
    target.modules['m2'] = {keyOf('S', 'label'): () => 'after'};
    coordinator = PatchCoordinator(
      target: target,
      reassemble: () async {
        reassembles++;
        await onReassemble();
      },
      digest: hex('a'),
      module: 'm1',
    );
  });

  PatchVerdict patch({
    String base = 'a',
    String to = 'b',
    String from = 'm1',
    String module = 'm2',
    Set<String> features = const {PatchFeature.generalBody},
  }) => PatchAvailable(
    patchFor(
      ['S.label'],
      base: base,
      target: to,
      baseModule: from,
      targetModule: module,
      features: features,
    ),
  );

  test('a compatible patch swaps the body once and reassembles once', () async {
    final result = await coordinator.apply(patch(), bytes);
    expect(result.outcome, PatchOutcome.applied);
    expect(target.bodies[keyOf('S', 'label')]!(), 'after');
    expect(reassembles, 1);
    expect(coordinator.digest, hex('b'));
  });

  test('unchanged and restart verdicts touch nothing', () async {
    expect(
      (await coordinator.apply(const PatchUnchanged(), bytes)).outcome,
      PatchOutcome.unchanged,
    );
    final restart = await coordinator.apply(
      RestartRequired([const RestartCause(RestartReason.members, 'X')]),
      bytes,
    );
    expect(restart.outcome, PatchOutcome.restartRequired);
    expect(restart.causes.single.reason, RestartReason.members);
    expect(reassembles, 0);
    expect(coordinator.digest, hex('a'));
  });

  test('a patch made against another build is stale', () async {
    final result = await coordinator.apply(patch(base: 'f'), bytes);
    expect(result.outcome, PatchOutcome.restartRequired);
    expect(result.causes.single.reason, RestartReason.staleBase);
    expect(target.bodies[keyOf('S', 'label')]!(), 'before');
    expect(reassembles, 0);
  });

  test('features the runtime lacks require a restart', () async {
    target = FakeTarget(target.bodies, features: {PatchFeature.literalReturn});
    coordinator = PatchCoordinator(
      target: target,
      reassemble: () async {},
      digest: hex('a'),
      module: 'm1',
    );
    final result = await coordinator.apply(patch(), bytes);
    expect(result.causes.single.reason, RestartReason.unsupportedBody);
  });

  test(
    'a rejection leaves code and tree untouched and asks for a restart',
    () async {
      target.active.add(keyOf('S', 'label'));
      final result = await coordinator.apply(patch(), bytes);
      expect(result.outcome, PatchOutcome.restartRequired);
      expect(result.causes.single.reason, RestartReason.runtimeRejected);
      expect(target.bodies[keyOf('S', 'label')]!(), 'before');
      expect(reassembles, 0);
      expect(coordinator.digest, hex('a'));
    },
  );

  test('a failed apply keeps the old build and the running preview', () async {
    target.applyFails = true;
    final result = await coordinator.apply(patch(), bytes);
    expect(result.outcome, PatchOutcome.failed);
    expect(target.bodies[keyOf('S', 'label')]!(), 'before');
    expect(coordinator.digest, hex('a'));
  });

  test('new code that throws while drawing is reverted and redrawn', () async {
    var draws = 0;
    onReassemble = () async {
      if (draws++ == 0) throw StateError('build failed');
    };
    final result = await coordinator.apply(patch(), bytes);
    expect(result.outcome, PatchOutcome.failed);
    expect(target.bodies[keyOf('S', 'label')]!(), 'before');
    expect(reassembles, 2);
    expect(coordinator.digest, hex('a'));
    expect(coordinator.patchesApplied, 0);
  });

  test(
    'if even the revert cannot draw, a restart is the only way out',
    () async {
      onReassemble = () async => throw StateError('still broken');
      final result = await coordinator.apply(patch(), bytes);
      expect(result.outcome, PatchOutcome.restartRequired);
      expect(result.causes.single.reason, RestartReason.unrecoverable);
    },
  );

  test('overlapping saves apply in order', () async {
    target.modules['m3'] = {keyOf('S', 'label'): () => 'third'};
    final order = <String>[];
    onReassemble = () async {
      await Future<void>.delayed(const Duration(milliseconds: 5));
      order.add(target.bodies[keyOf('S', 'label')]!() as String);
    };
    final first = coordinator.apply(patch(), bytes);
    final second = coordinator.apply(
      patch(base: 'b', to: 'c', from: 'm2', module: 'm3'),
      bytes,
    );
    expect((await first).outcome, PatchOutcome.applied);
    expect((await second).outcome, PatchOutcome.applied);
    expect(order, ['after', 'third']);
  });

  test(
    'a second patch against the old build is stale after the first',
    () async {
      await coordinator.apply(patch(), bytes);
      final again = await coordinator.apply(patch(), bytes);
      expect(again.causes.single.reason, RestartReason.staleBase);
    },
  );

  test('a failed save between good ones does not break the chain', () async {
    await coordinator.apply(patch(), bytes);
    target.modules['m3'] = {keyOf('S', 'label'): () => 'third'};
    expect(
      (await coordinator.apply(
        RestartRequired([const RestartCause(RestartReason.members, 'F')]),
        bytes,
      )).outcome,
      PatchOutcome.restartRequired,
    );
    final next = await coordinator.apply(
      patch(base: 'b', to: 'c', from: 'm2', module: 'm3'),
      bytes,
    );
    expect(next.outcome, PatchOutcome.applied);
    expect(coordinator.digest, hex('c'));
  });

  test('undo restores the previous body and redraws', () async {
    await coordinator.apply(patch(), bytes);
    expect(
      await coordinator.undo(previousDigest: hex('a'), previousModule: 'm1'),
      isTrue,
    );
    expect(target.bodies[keyOf('S', 'label')]!(), 'before');
    expect(coordinator.digest, hex('a'));
    expect(
      await coordinator.undo(previousDigest: hex('a'), previousModule: 'm1'),
      isFalse,
    );
  });

  test('many saves keep bounded state', () async {
    var digest = 'a';
    var module = 'm1';
    for (var i = 0; i < 300; i++) {
      final next = 'd$i';
      final nextModule = 'n$i';
      target.modules[nextModule] = {keyOf('S', 'label'): () => 'v$i'};
      final r = await coordinator.apply(
        patch(base: digest, to: next, from: module, module: nextModule),
        bytes,
      );
      expect(r.outcome, PatchOutcome.applied);
      target.modules.remove(module);
      digest = next;
      module = nextModule;
    }
    expect(target.bodies[keyOf('S', 'label')]!(), 'v299');
    expect(
      coordinator.patchesApplied,
      lessThanOrEqualTo(PatchCoordinator.maxHistory),
    );
  });

  test(
    'a later patch names the module the objects came from, not the last patch',
    () async {
      // The server says "base module" for the one whose classes are alive. After a
      // first patch that is still the first module, not the patch's own.
      target.modules['m3'] = {keyOf('S', 'label'): () => 'third'};
      final first = await coordinator.apply(patch(), bytes);
      expect(first.outcome, PatchOutcome.applied);
      final second = await coordinator.apply(
        patch(base: 'b', to: 'c', from: 'm1', module: 'm3'),
        bytes,
      );
      expect(second.outcome, PatchOutcome.applied, reason: '${second.causes}');
      expect(target.bodies[keyOf('S', 'label')]!(), 'third');
    },
  );
}
