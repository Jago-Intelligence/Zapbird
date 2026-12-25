import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:zapbird_protocol/zapbird_protocol.dart';
import 'package:zapbird_runner/kernel/kernel_hot_reloader.dart';
import 'package:zapbird_transport/zapbird_transport.dart';

/// A stand-in for the VM service that answers the calls hot reload makes.
final class FakeVmService {
  FakeVmService._(this._server);
  final HttpServer _server;
  final calls = <Map<String, Object?>>[];
  var reloadSucceeds = true;
  var reassembleFails = false;
  var projectAppearsAfter = 0;
  var _vmCalls = 0;
  final isolates = <String, String>{
    'isolates/1': 'package:zapbird_runner/main.dart',
    'isolates/2': 'file:///work/app/lib/main.dart',
  };

  static Future<FakeVmService> start() async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final service = FakeVmService._(server);
    server.listen((request) async {
      if (request.uri.path != '/token/ws') {
        request.response.statusCode = 404;
        await request.response.close();
        return;
      }
      final socket = await WebSocketTransformer.upgrade(request);
      socket.listen((data) => service._answer(socket, data as String));
    });
    return service;
  }

  Uri get uri => Uri.parse('http://127.0.0.1:${_server.port}/token/');

  void _answer(WebSocket socket, String data) {
    final request = jsonDecode(data) as Map<String, Object?>;
    final method = request['method'] as String;
    final params = (request['params'] as Map?)?.cast<String, Object?>() ?? {};
    calls.add({'method': method, ...params});
    Object result;
    switch (method) {
      case 'getVM':
        _vmCalls++;
        result = {
          'isolates': [
            for (final id in isolates.keys)
              if (id != 'isolates/2' || _vmCalls > projectAppearsAfter)
                {'id': id},
          ],
        };
      case 'getIsolate':
        result = {
          'rootLib': {'uri': isolates[params['isolateId']]},
          'runnable': true,
        };
      case 'reloadSources':
        result = {'type': 'ReloadReport', 'success': reloadSucceeds};
      case 'ext.flutter.reassemble':
        if (reassembleFails) {
          socket.add(
            jsonEncode({
              'jsonrpc': '2.0',
              'id': request['id'],
              'error': {'code': 113, 'message': 'no extension'},
            }),
          );
          return;
        }
        result = {'type': 'Success'};
      default:
        socket.add(
          jsonEncode({
            'jsonrpc': '2.0',
            'id': request['id'],
            'error': {'code': -32601, 'message': 'unknown method'},
          }),
        );
        return;
    }
    socket.add(
      jsonEncode({'jsonrpc': '2.0', 'id': request['id'], 'result': result}),
    );
  }

  Future<void> close() => _server.close(force: true);
}

void main() {
  late FakeVmService service;
  late File update;
  setUp(() async {
    service = await FakeVmService.start();
    final directory = await Directory.systemTemp.createTemp('zapbird_reload_');
    addTearDown(() => directory.delete(recursive: true));
    update = File('${directory.path}/u.dill')..writeAsBytesSync([1, 2, 3]);
  });
  tearDown(() => service.close());

  VmHotReloader reloader({Duration wait = const Duration(seconds: 2)}) =>
      VmHotReloader(serviceUri: () async => service.uri, isolateWait: wait);

  test(
    'a closed project reloader never reconnects to the VM service',
    () async {
      var attempts = 0;
      final stopped = VmHotReloader(
        serviceUri: () async {
          attempts++;
          return null;
        },
      );
      await stopped.close();
      final result = await stopped.apply(File('unused-kernel-update.dill'));
      expect(result.ok, isFalse);
      expect(attempts, 0);
    },
  );

  test(
    'reloads the project isolate with the update file, then reassembles',
    () async {
      final result = await reloader().apply(update);
      expect(result.ok, isTrue);
      final reload = service.calls.firstWhere(
        (c) => c['method'] == 'reloadSources',
      );
      expect(
        reload['isolateId'],
        'isolates/2',
        reason: 'not the runner isolate',
      );
      expect(reload['rootLibUri'], update.absolute.uri.toString());
      expect(reload['pause'], false);
      expect(service.calls.last['method'], 'ext.flutter.reassemble');
      expect(service.calls.last['isolateId'], 'isolates/2');
    },
  );

  test('a rejected reload reports failure and does not reassemble', () async {
    service.reloadSucceeds = false;
    final result = await reloader().apply(update);
    expect(result.ok, isFalse);
    expect(result.reason, 'the VM refused the change');
    expect(
      service.calls.where((c) => c['method'] == 'ext.flutter.reassemble'),
      isEmpty,
    );
  });

  test('a failing reassemble means the project must restart', () async {
    service.reassembleFails = true;
    final result = await reloader().apply(update);
    expect(result.ok, isFalse);
    expect(result.reason, contains('rebuilding widgets'));
  });

  test('it waits for a project that has not started yet', () async {
    service.projectAppearsAfter = 3;
    expect((await reloader().apply(update)).ok, isTrue);
  });

  test('without a project isolate it gives up', () async {
    service.isolates.remove('isolates/2');
    final result = await reloader(
      wait: const Duration(milliseconds: 300),
    ).apply(update);
    expect(result.ok, isFalse);
    expect(result.reason, contains('project isolate not found'));
    expect(
      result.reason,
      contains('isolates/1 package:zapbird_runner/main.dart'),
    );
  });

  test('without a VM service it fails instead of throwing', () async {
    final none = VmHotReloader(serviceUri: () async => null);
    expect((await none.apply(update)).reason, contains('no VM service'));
    final dead = VmHotReloader(
      serviceUri: () async => Uri.parse('http://127.0.0.1:1/x/'),
    );
    expect((await dead.apply(update)).ok, isFalse);
  });

  test('the runner isolate is excluded by id, whatever its library', () async {
    service.isolates['isolates/1'] = 'file:///runner/lib/main.dart';
    final result = await VmHotReloader(
      serviceUri: () async => service.uri,
      runnerIsolateId: () => 'isolates/1',
    ).apply(update);
    expect(result.ok, isTrue);
    final reload = service.calls.firstWhere(
      (c) => c['method'] == 'reloadSources',
    );
    expect(reload['isolateId'], 'isolates/2');
  });

  test(
    'a service that listens on another interface is found by probing',
    () async {
      // The reported host does not answer. The device has an interface that does.
      final reported = Uri.parse('http://192.0.2.1:${service.uri.port}/token/');
      final result = await VmHotReloader(
        serviceUri: () async => reported,
        fallbackHosts: const [],
        interfaces: () async => [
          InternetAddress('127.0.0.2'),
          InternetAddress.loopbackIPv4,
        ],
      ).apply(update);
      expect(result.ok, isTrue, reason: result.reason);
      expect(
        service.calls.where((c) => c['method'] == 'reloadSources'),
        hasLength(1),
      );
    },
  );

  test('when nothing answers the failure lists what was tried', () async {
    final result = await VmHotReloader(
      serviceUri: () async => Uri.parse('http://192.0.2.1:9/token/'),
      fallbackHosts: const [],
      interfaces: () async => [InternetAddress.loopbackIPv4],
    ).apply(update);
    expect(result.ok, isFalse);
    expect(result.reason, contains('connecting to the VM service'));
    expect(result.reason, contains('port 9 answered on none of 127.0.0.1'));
  });

  test('the client reports server errors', () async {
    final client = await VmServiceClient.connect(service.uri);
    await expectLater(client.call('nope'), throwsA(isA<VmServiceException>()));
    await client.close();
  });

  group('through the computer', () {
    test(
      'the request carries the VM service, the update and the runner isolate',
      () async {
        KernelReloadRequest? seen;
        final reloader = ServerHotReloader(
          (request) async {
            seen = request;
            return const KernelReloadResult.success();
          },
          serviceUri: () async =>
              Uri.parse('http://127.0.0.1:50730/8IobVj7smvY=/'),
          runnerIsolateId: () => 'isolates/7',
        );
        final result = await reloader.apply(update);
        expect(result.ok, isTrue);
        expect(seen!.vmService, 'http://127.0.0.1:50730/8IobVj7smvY=/');
        expect(seen!.update, update.absolute.uri.toString());
        expect(seen!.runnerIsolate, 'isolates/7');
      },
    );

    test('the computer\'s reason is passed on', () async {
      final reloader = ServerHotReloader(
        (_) async => KernelReloadResult.failure('the VM refused the change'),
        serviceUri: () async => Uri.parse('http://127.0.0.1:1/x/'),
      );
      expect(
        (await reloader.apply(update)).reason,
        'the VM refused the change',
      );
    });

    test('a service address that is not on this phone fails cleanly', () async {
      final reloader = ServerHotReloader(
        (_) async => const KernelReloadResult.success(),
        serviceUri: () async => Uri.parse('http://192.168.0.5:1/x/'),
      );
      expect((await reloader.apply(update)).ok, isFalse);
    });

    test('the fallback switches once and stays switched', () async {
      final primary = _Counting(
        const HotReloadResult.failure('no route', unreachable: true),
      );
      final secondary = _Counting(const HotReloadResult.success());
      final reloader = FallbackHotReloader(primary, secondary);
      expect((await reloader.apply(update)).ok, isTrue);
      expect((await reloader.apply(update)).ok, isTrue);
      expect(primary.calls, 1);
      expect(secondary.calls, 2);
    });

    test('the fallback does not hide a refused change', () async {
      final primary = _Counting(const HotReloadResult.failure('refused'));
      final secondary = _Counting(const HotReloadResult.success());
      final result = await FallbackHotReloader(
        primary,
        secondary,
      ).apply(update);
      expect(result.reason, 'refused');
      expect(secondary.calls, 0);
    });
  });
}

final class _Counting implements HotReloader {
  _Counting(this.result);
  final HotReloadResult result;
  int calls = 0;
  @override
  Future<HotReloadResult> apply(File update) async {
    calls++;
    return result;
  }
}
