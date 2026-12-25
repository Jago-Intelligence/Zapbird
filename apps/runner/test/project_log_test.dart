import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zapbird_protocol/zapbird_protocol.dart';
import 'package:zapbird_runner/bytecode/project_error.dart';
import 'package:zapbird_runner/bytecode/project_log.dart';

void main() {
  test(
    'output goes to the sink in batches and never grows without bound',
    () async {
      final log = ProjectLog(
        capacity: 3,
        interval: const Duration(milliseconds: 10),
      );
      final batches = <ProjectLogBatch>[];
      log.sink = (batch) async => batches.add(batch);
      for (var i = 0; i < 10; i++) {
        log.print('line $i');
      }
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(batches, hasLength(1));
      expect(batches.single.entries.map((e) => e.text), [
        'line 7',
        'line 8',
        'line 9',
      ]);
      log.dispose();
    },
  );

  test('nothing is held while no computer is connected', () async {
    final log = ProjectLog(interval: const Duration(milliseconds: 10));
    log.print('lost');
    final batches = <ProjectLogBatch>[];
    log.sink = (batch) async => batches.add(batch);
    await Future<void>.delayed(const Duration(milliseconds: 40));
    expect(batches, isEmpty);
    log.dispose();
  });

  test('a failing sink does not stop later output', () async {
    final log = ProjectLog(interval: const Duration(milliseconds: 10));
    var calls = 0;
    final got = <String>[];
    log.sink = (batch) async {
      if (calls++ == 0) throw StateError('offline');
      got.addAll(batch.entries.map((e) => e.text));
    };
    log.print('one');
    await Future<void>.delayed(const Duration(milliseconds: 40));
    log.print('two');
    await Future<void>.delayed(const Duration(milliseconds: 40));
    expect(got, ['two']);
    log.dispose();
  });

  test('an error is kept for the page and sent in full as errors', () async {
    final log = ProjectLog(interval: const Duration(milliseconds: 10));
    final batches = <ProjectLogBatch>[];
    log.sink = (batch) async => batches.add(batch);
    final stack = StackTrace.fromString(
      List.generate(
        60,
        (i) => '#$i      Widget$i.build (package:demo/w$i.dart:$i:1)',
      ).join('\n'),
    );
    log.error(StateError('boom'), stack);
    expect(log.latestError!.summary, contains('boom'));
    expect(log.latestError!.frames, hasLength(60));
    await Future<void>.delayed(const Duration(milliseconds: 40));
    final text = batches.expand((b) => b.entries).map((e) => e.text).join('\n');
    expect(text, contains('boom'));
    expect(text, contains('package:demo/w0.dart:0:1'));
    expect(text, contains('package:demo/w59.dart:59:1'));
    expect(
      batches
          .expand((b) => b.entries)
          .every((e) => e.level == ProjectLogLevel.error),
      isTrue,
    );
    log.dismiss();
    expect(log.latestError, isNull);
    expect(log.lastError, isNotNull);
    log.dispose();
  });

  test('the same error repeated every frame is reported once', () async {
    final log = ProjectLog(interval: const Duration(milliseconds: 10));
    final batches = <ProjectLogBatch>[];
    log.sink = (batch) async => batches.add(batch);
    for (var i = 0; i < 5; i++) {
      log.error(StateError('again'));
    }
    await Future<void>.delayed(const Duration(milliseconds: 40));
    expect(batches.expand((b) => b.entries), hasLength(1));
    log.dispose();
  });

  test('a dismissed error can be opened again, a cleared one cannot', () {
    final log = ProjectLog();
    log.error(StateError('x'));
    log.dismiss();
    log.reopen();
    expect(log.latestError, isNotNull);
    log.clear();
    log.reopen();
    expect(log.latestError, isNull);
    log.dispose();
  });

  test('a failed build is an error of its own kind', () {
    final log = ProjectLog();
    log.buildFailed('lib/a.dart:1:1: Error: nope\nint x = ;');
    expect(log.latestError!.kind, ProjectErrorKind.build);
    expect(log.latestError!.title, 'Build failed');
    expect(log.latestError!.summary, contains('Error: nope'));
    log.dispose();
  });

  test('Flutter errors keep their context and stack', () {
    final log = ProjectLog();
    log.flutterError(
      FlutterErrorDetails(
        exception: StateError('bad state'),
        stack: StackTrace.fromString(
          '#0      AuthForm.build (package:demoapp/ui/auth_form.dart:42:7)\n'
          '#1      StatelessElement.build (package:flutter/src/widgets/framework.dart:5889:12)',
        ),
        library: 'widgets library',
        context: ErrorDescription('while building AuthForm'),
      ),
    );
    final error = log.latestError!;
    expect(error.details, contains('while building AuthForm'));
    expect(error.details, contains('widgets library'));
    expect(
      error.projectFrames('demoapp').single.location,
      'package:demoapp/ui/auth_form.dart:42:7',
    );
    log.dispose();
  });
}
