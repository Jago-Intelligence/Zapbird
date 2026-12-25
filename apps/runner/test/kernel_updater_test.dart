import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:zapbird_protocol/zapbird_protocol.dart';
import 'package:zapbird_runner/kernel/kernel_hot_reloader.dart';
import 'package:zapbird_runner/kernel/kernel_updater.dart';
import 'package:zapbird_runtime/zapbird_runtime.dart';

String hash(List<int> bytes) => (StreamingDigest()..add(bytes)).close();

KernelUpdate update(int sequence, String content) => KernelUpdate.fromJson({
  'sequence': sequence,
  'digest': hash(utf8.encode(content)),
  'size': utf8.encode(content).length,
});

final class FakeSource implements KernelUpdateSource {
  String base = 'a' * 64;
  String? error;
  String? errorMessage;
  int epoch = 0;
  final updates = <KernelUpdate>[];
  final contents = <String, String>{};
  var rebases = 0;
  String? corrupt;

  void add(String content) {
    final next = update(updates.length + 1, content);
    updates.add(next);
    contents[next.digest] = content;
  }

  @override
  Future<KernelUpdateList> updateList() async => KernelUpdateList.fromJson({
    'schemaVersion': 1,
    'base': base,
    'error': error,
    'errorMessage': errorMessage,
    'epoch': epoch,
    'updates': [for (final u in updates) u.toJson()],
  });

  @override
  Future<KernelUpdateList> waitForUpdates({
    required String base,
    required int after,
    required bool failed,
    required int epoch,
  }) => updateList();

  @override
  Stream<List<int>> updateFile(KernelUpdate update) =>
      Stream.value(utf8.encode(corrupt ?? contents[update.digest]!));

  @override
  Future<void> requestRebase() async => rebases++;
}

final class FakeReloader implements HotReloader {
  final applied = <String>[];
  var succeeds = true;
  var throwsOnApply = false;
  @override
  Future<HotReloadResult> apply(File update) async {
    applied.add(update.readAsStringSync());
    if (throwsOnApply) throw StateError('lost reload connection');
    return succeeds
        ? const HotReloadResult.success()
        : const HotReloadResult.failure('the VM refused the change');
  }
}

void main() {
  late Directory directory;
  late FakeSource source;
  late FakeReloader reloader;
  late KernelUpdater updater;
  final messages = <String>[];
  final errors = <String>[];
  var cleared = 0;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('zapbird_updater_');
    source = FakeSource();
    reloader = FakeReloader();
    messages.clear();
    errors.clear();
    cleared = 0;
    updater = KernelUpdater(
      source,
      reloader,
      Directory('${directory.path}/updates'),
      onMessage: messages.add,
      onBuildError: errors.add,
      onBuildErrorCleared: () => cleared++,
    )..started(source.base);
  });
  tearDown(() => directory.delete(recursive: true));

  test('it can act on a list it was handed by a wait', () async {
    source.add('one');
    final list = await updater.wait();
    expect(await updater.poll(list), KernelPoll.reloaded);
    expect(reloader.applied, ['one']);
  });

  test('with nothing new it does nothing', () async {
    expect(await updater.poll(), KernelPoll.current);
    expect(reloader.applied, isEmpty);
  });

  test(
    'updates are applied in order, once, and the files are cleaned up',
    () async {
      source.add('one');
      source.add('two');
      expect(await updater.poll(), KernelPoll.reloaded);
      expect(reloader.applied, ['one', 'two']);
      expect(await updater.poll(), KernelPoll.current);
      source.add('three');
      expect(await updater.poll(), KernelPoll.reloaded);
      expect(reloader.applied, ['one', 'two', 'three']);
      expect(Directory('${directory.path}/updates').listSync(), isEmpty);
      expect(messages.last, startsWith('Hot reloaded in'));
    },
  );

  test('a different base means the whole bundle has to be fetched', () async {
    source.add('one');
    source.base = 'b' * 64;
    expect(await updater.poll(), KernelPoll.newBundle);
    expect(reloader.applied, isEmpty);
    updater.started(source.base);
    source.updates.clear();
    expect(await updater.poll(), KernelPoll.current);
  });

  test(
    'a failed reload pauses without requesting a replacement bundle',
    () async {
      source.add('one');
      source.add('two');
      reloader.succeeds = false;
      expect(await updater.poll(), KernelPoll.paused);
      expect(updater.paused, isTrue);
      expect(source.rebases, 0);
      expect(reloader.applied, ['one']);
      expect(Directory('${directory.path}/updates').listSync(), isEmpty);
      source.base = 'b' * 64;
      source.epoch++;
      expect(await updater.poll(), KernelPoll.paused);
      expect(source.rebases, 0);
      expect(reloader.applied, ['one']);
      expect(messages, [KernelUpdater.reconnectMessage]);
    },
  );

  test('an explicit new start clears the pause', () async {
    source.add('one');
    reloader.succeeds = false;
    expect(await updater.poll(), KernelPoll.paused);
    reloader.succeeds = true;
    updater.started(source.base);
    expect(updater.paused, isFalse);
    expect(await updater.poll(), KernelPoll.reloaded);
    expect(source.rebases, 0);
  });

  test('a thrown reload pauses and removes the temporary file', () async {
    source.add('one');
    reloader.throwsOnApply = true;
    expect(await updater.poll(), KernelPoll.paused);
    expect(source.rebases, 0);
    expect(Directory('${directory.path}/updates').listSync(), isEmpty);
  });

  test(
    'a build error is shown with its message, once, and nothing is applied',
    () async {
      source.error = 'compile_failed';
      source.errorMessage = 'lib/main.dart:3:1: Error: nope';
      source.add('one');
      expect(await updater.poll(), KernelPoll.buildFailed);
      expect(await updater.poll(), KernelPoll.buildFailed);
      expect(errors, ['lib/main.dart:3:1: Error: nope']);
      expect(reloader.applied, isEmpty);
      source.errorMessage = 'lib/main.dart:9:9: Error: another';
      expect(await updater.poll(), KernelPoll.buildFailed);
      expect(errors, hasLength(2));
      source.error = null;
      source.errorMessage = null;
      expect(await updater.poll(), KernelPoll.reloaded);
      expect(cleared, 1);
      expect(await updater.poll(), KernelPoll.current);
      expect(cleared, 1);
    },
  );

  test('a restart asked for on the computer is passed on once', () async {
    source.epoch = 1;
    expect(await updater.poll(), KernelPoll.restart);
    updater.started(source.base, epoch: 1);
    expect(await updater.poll(), KernelPoll.current);
  });

  test(
    'after a restart the updates are applied again from the start',
    () async {
      source.add('one');
      expect(await updater.poll(), KernelPoll.reloaded);
      source.epoch = 1;
      expect(await updater.poll(), KernelPoll.restart);
      updater.started(source.base, epoch: 1);
      expect(await updater.poll(), KernelPoll.reloaded);
      expect(reloader.applied, ['one', 'one']);
    },
  );

  test('a corrupted update is refused before it is applied', () async {
    source.add('one');
    source.corrupt = 'ONE';
    await expectLater(updater.poll(), throwsStateError);
    expect(reloader.applied, isEmpty);
    expect(Directory('${directory.path}/updates').listSync(), isEmpty);
  });

  test(
    'a gap in the sequence restarts instead of applying the wrong code',
    () async {
      source.add('one');
      source.add('two');
      source.updates.removeAt(0);
      expect(await updater.poll(), KernelPoll.restarting);
      expect(reloader.applied, isEmpty);
    },
  );
}
