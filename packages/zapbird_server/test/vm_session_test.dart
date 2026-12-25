import 'dart:convert';

import 'package:test/test.dart';
import 'package:zapbird_protocol/zapbird_protocol.dart';
import 'package:zapbird_server/zapbird_server.dart';

import 'support/fake_vm_service.dart';

void main() {
  late FakeVmService vm;
  late VmSession service;
  setUp(() async {
    vm = await FakeVmService.start();
    service = VmSession();
  });
  tearDown(() async {
    await service.close();
    await vm.close();
  });

  KernelReloadRequest request([String update = 'file:///phone/u.dill']) =>
      KernelReloadRequest.fromJson({
        'schemaVersion': 1,
        'vmService': vm.address,
        'update': update,
        'runnerIsolate': 'isolates/1',
      });

  int count(String method) =>
      vm.calls.where((c) => c['method'] == method).length;

  test('the connection and the isolate are reused', () async {
    expect((await service.reload(request())).ok, isTrue);
    final discovery = count('getVM') + count('getIsolate');
    expect((await service.reload(request('file:///phone/v.dill'))).ok, isTrue);
    expect((await service.reload(request('file:///phone/w.dill'))).ok, isTrue);
    expect(vm.connections, 1);
    expect(count('getVM') + count('getIsolate'), discovery);
    expect(count('reloadSources'), 3);
    expect(count('ext.flutter.reassemble'), 3);
  });

  test('a stale isolate is looked up again', () async {
    expect((await service.reload(request())).ok, isTrue);
    // The project restarted and now runs in a new isolate.
    vm.isolates
      ..remove('isolates/2')
      ..['isolates/3'] = 'file:///work/app/lib/main.dart';
    expect((await service.reload(request())).ok, isTrue);
    final last = vm.calls.lastWhere((c) => c['method'] == 'reloadSources');
    expect(last['isolateId'], 'isolates/3');
  });

  test(
    'a reload the VM refuses is reported and the next one still works',
    () async {
      vm.reloadSucceeds = false;
      final failed = await service.reload(request());
      expect(failed.ok, isFalse);
      expect(failed.reason, 'the VM refused the change');
      vm.reloadSucceeds = true;
      expect((await service.reload(request())).ok, isTrue);
    },
  );

  test('a lost connection is replaced', () async {
    expect((await service.reload(request())).ok, isTrue);
    await vm.dropConnections();
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect((await service.reload(request())).ok, isTrue);
    expect(vm.connections, 2);
  });

  test('a service that cannot be reached is reported', () async {
    final result = await service.reload(
      KernelReloadRequest.fromJson({
        'schemaVersion': 1,
        'vmService': 'http://127.0.0.1:9/x=/',
        'update': 'file:///phone/u.dill',
        'runnerIsolate': null,
      }),
    );
    expect(result.ok, isFalse);
    expect(result.reason, contains('could not reach'));
  });

  test('reloads for two saves in a row run one after the other', () async {
    final results = await Future.wait([
      service.reload(request('file:///phone/a.dill')),
      service.reload(request('file:///phone/b.dill')),
    ]);
    expect(results.every((r) => r.ok), isTrue);
    final order = vm.calls
        .where((c) => c['method'] == 'reloadSources')
        .map((c) => c['rootLibUri'])
        .toList();
    expect(order, ['file:///phone/a.dill', 'file:///phone/b.dill']);
  });

  group('output', () {
    late List<String> lines;
    setUp(() {
      lines = [];
      service = VmSession(onOutput: lines.add);
    });

    Future<void> attach() async {
      await service.attach(
        KernelAttachRequest.fromJson({
          'schemaVersion': 1,
          'vmService': vm.address,
          'runnerIsolate': 'isolates/1',
        }),
      );
      // Events sent before the streams are listened to are lost, as they
      // would be from a real VM; a slow machine takes a moment to listen.
      for (var i = 0; i < 150; i++) {
        if (vm.listening.toSet().containsAll([
          'Stdout',
          'Logging',
          'Extension',
        ])) {
          break;
        }
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
    }

    Future<void> settle() =>
        Future<void>.delayed(const Duration(milliseconds: 80));

    test('attaching subscribes to the output streams', () async {
      await attach();
      await settle();
      expect(
        vm.listening,
        containsAll(['Stdout', 'Stderr', 'Extension', 'Logging']),
      );
      expect(vm.connections, 1);
    });

    test('printed lines arrive whole, even when they come in pieces', () async {
      await attach();
      String b64(String text) => base64Encode(utf8.encode(text));
      vm.emit('Stdout', {'kind': 'WriteEvent', 'bytes': b64('hello wo')});
      vm.emit('Stdout', {
        'kind': 'WriteEvent',
        'bytes': b64('rld\nsecond\nthi'),
      });
      vm.emit('Stdout', {'kind': 'WriteEvent', 'bytes': b64('rd\n')});
      await settle();
      expect(lines, ['hello world', 'second', 'third']);
    });

    test('the runner\'s own lines are not shown', () async {
      await attach();
      vm.emit('Stdout', {
        'kind': 'WriteEvent',
        'bytes': base64Encode(utf8.encode('[Zapbird] update 1\nyours\n')),
      });
      await settle();
      expect(lines, ['yours']);
    });

    test('logs and Flutter errors are shown', () async {
      await attach();
      vm.emit('Logging', {
        'logRecord': {
          'message': {'valueAsString': 'from log()'},
          'loggerName': {'valueAsString': 'app'},
        },
      });
      vm.emit('Extension', {
        'extensionKind': 'Flutter.Error',
        'extensionData': {'renderedErrorText': 'A widget failed\n'},
      });
      vm.emit('Extension', {'extensionKind': 'Flutter.FirstFrame'});
      await settle();
      expect(lines, ['[app] from log()', 'A widget failed']);
    });

    test('a reload also starts the output without an attach', () async {
      await service.reload(request());
      vm.emit('Stdout', {
        'kind': 'WriteEvent',
        'bytes': base64Encode(utf8.encode('line\n')),
      });
      await settle();
      expect(lines, ['line']);
    });

    test('a plain hot reload rebuilds the widgets', () async {
      await attach();
      final result = await service.reassemble();
      expect(result.ok, isTrue);
      expect(vm.calls.last['method'], 'ext.flutter.reassemble');
      expect(vm.calls.last['isolateId'], 'isolates/2');
    });

    test('a plain hot reload before any phone is attached says so', () async {
      final result = await VmSession().reassemble();
      expect(result.ok, isFalse);
      expect(result.reason, contains('No phone is attached'));
    });
  });
}
