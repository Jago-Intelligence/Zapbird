import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zapbird_runner/bytecode/runner_binding.dart';

// These tests use the runner's own binding, so they cannot use testWidgets,
// which brings its own.
void main() {
  late RunnerBinding binding;
  setUpAll(() => binding = RunnerBinding.ensureInitialized());

  test('the binding is created once', () {
    expect(RunnerBinding.ensureInitialized(), same(binding));
  });

  test(
    'what a project passes to runApp is handed over, not attached',
    () async {
      const app = Text('project', textDirection: TextDirection.ltr);
      final captured = await binding.capturing(() async {
        // runApp attaches on a later turn.
        Future<void>.delayed(
          Duration.zero,
          () => binding.attachRootWidget(app),
        );
        return 'zapbird:application-started';
      });
      expect(captured.root, same(app));
      expect(captured.result, 'zapbird:application-started');
      expect(binding.rootElement, isNull);
    },
  );

  test('a widget the entry returns is used without waiting', () async {
    const widget = SizedBox();
    final captured = await binding.capturing(() async => widget);
    expect(captured.root, same(widget));
  });

  test('a project that never calls runApp ends the wait', () async {
    final captured = await binding.capturing(
      () async => 'done',
      wait: const Duration(milliseconds: 20),
    );
    expect(captured.root, isNull);
    expect(captured.result, 'done');
  });

  test('a failing load does not leave capture on', () async {
    await expectLater(
      binding.capturing(() async => throw StateError('boom')),
      throwsStateError,
    );
    // Capture is off again, so a second load can start.
    final captured = await binding.capturing(
      () async => 'ok',
      wait: const Duration(milliseconds: 10),
    );
    expect(captured.result, 'ok');
  });

  test('an entrypoint that never completes times out', () async {
    await expectLater(
      binding.capturing(
        () => Completer<Object?>().future,
        wait: const Duration(milliseconds: 10),
      ),
      throwsA(isA<TimeoutException>()),
    );
    final next = await binding.capturing(() async => const SizedBox());
    expect(next.root, isA<SizedBox>());
    next.lifetime.dispose();
  });

  test(
    'late roots from a timed-out load cannot enter a later capture',
    () async {
      final release = Completer<void>();
      final lateRoot = Completer<void>();
      await expectLater(
        binding.capturing(() async {
          await release.future;
          binding.attachRootWidget(const Text('old'));
          lateRoot.complete();
          return null;
        }, wait: const Duration(milliseconds: 10)),
        throwsA(isA<TimeoutException>()),
      );
      final next = binding.capturing(() async {
        release.complete();
        await lateRoot.future;
        binding.attachRootWidget(const SizedBox());
        return null;
      });
      expect((await next).root, isA<SizedBox>());
      expect(binding.rootElement, isNull);
    },
  );

  test('two loads at once are refused', () async {
    final first = binding.capturing(
      () async => 'one',
      wait: const Duration(milliseconds: 50),
    );
    await expectLater(binding.capturing(() async => 'two'), throwsStateError);
    await first;
  });
}
