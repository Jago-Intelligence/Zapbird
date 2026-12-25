import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:zapbird_runner/bytecode/project_lifetime.dart';

void main() {
  test(
    'disposing cancels entrypoint timers without cancelling host timers',
    () async {
      final lifetime = ProjectLifetime();
      late Timer periodic;
      late Timer once;
      var calls = 0;
      await lifetime.run(() async {
        periodic = Timer.periodic(
          const Duration(milliseconds: 5),
          (_) => calls++,
        );
        once = Timer(const Duration(milliseconds: 10), () => calls++);
      });
      lifetime.dispose();
      lifetime.dispose();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(periodic.isActive, isFalse);
      expect(once.isActive, isFalse);
      expect(calls, 0);
    },
  );

  test(
    'async descendants cannot create active timers after disposal',
    () async {
      final lifetime = ProjectLifetime();
      final release = Completer<void>();
      late Timer timer;
      final work = lifetime.run(() async {
        await release.future;
        timer = Timer.periodic(const Duration(seconds: 1), (_) {});
      });
      lifetime.dispose();
      release.complete();
      await work;
      expect(timer.isActive, isFalse);
    },
  );
}
