import 'dart:convert';
import 'dart:io';

/// A stand-in for the VM service of a phone, as a computer would reach it.
final class FakeVmService {
  FakeVmService._(this._server);
  final HttpServer _server;
  final calls = <Map<String, Object?>>[];
  var reloadSucceeds = true;
  var connections = 0;
  final listening = <String>[];
  final isolates = <String, String>{
    'isolates/1': 'package:zapbird_runner/main.dart',
    'isolates/2': 'file:///work/app/lib/main.dart',
  };

  static Future<FakeVmService> start() async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final service = FakeVmService._(server);
    server.listen((request) async {
      final socket = await WebSocketTransformer.upgrade(request);
      service.connections++;
      service._sockets.add(socket);
      socket.listen((data) => service._answer(socket, data as String));
    });
    return service;
  }

  String get address => 'http://127.0.0.1:${_server.port}/token=/';

  void _answer(WebSocket socket, String data) {
    final request = jsonDecode(data) as Map<String, Object?>;
    final method = request['method'] as String;
    final params = (request['params'] as Map?)?.cast<String, Object?>() ?? {};
    calls.add({'method': method, ...params});
    if (method == 'reloadSources' &&
        !isolates.containsKey(params['isolateId'])) {
      socket.add(
        jsonEncode({
          'jsonrpc': '2.0',
          'id': request['id'],
          'error': {'code': 106, 'message': 'Isolate is not reloadable'},
        }),
      );
      return;
    }
    final Object result = switch (method) {
      'getVM' => {
        'isolates': [
          for (final id in isolates.keys) {'id': id},
        ],
      },
      'getIsolate' => {
        'rootLib': {'uri': isolates[params['isolateId']]},
        'runnable': true,
      },
      'reloadSources' => {'success': reloadSucceeds},
      'streamListen' => () {
        listening.add(params['streamId'] as String);
        return {'type': 'Success'};
      }(),
      _ => {'type': 'Success'},
    };
    socket.add(
      jsonEncode({'jsonrpc': '2.0', 'id': request['id'], 'result': result}),
    );
  }

  final _sockets = <WebSocket>[];

  /// Sends an event on a stream to every client, as the VM does.
  void emit(String streamId, Map<String, Object?> event) {
    for (final socket in _sockets) {
      socket.add(
        jsonEncode({
          'jsonrpc': '2.0',
          'method': 'streamNotify',
          'params': {'streamId': streamId, 'event': event},
        }),
      );
    }
  }

  /// Closes every client connection, as a phone that restarted would.
  Future<void> dropConnections() async {
    for (final socket in _sockets) {
      await socket.close();
    }
    _sockets.clear();
  }

  Future<void> close() => _server.close(force: true);
}
