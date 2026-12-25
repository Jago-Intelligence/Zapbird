import 'dart:async';
import 'dart:convert';
import 'dart:io';

class VmServiceException implements Exception {
  const VmServiceException(this.message);
  final String message;
  @override
  String toString() => 'VmServiceException($message)';
}

/// A small JSON-RPC client for the Dart VM service of this process. It only
/// does what hot reload needs, so no package is required.
final class VmServiceClient {
  VmServiceClient._(this._socket) {
    _subscription = _socket.listen(
      _onMessage,
      onDone: _closeAll,
      onError: (Object _) => _closeAll(),
      cancelOnError: true,
    );
  }

  final WebSocket _socket;
  late final StreamSubscription<Object?> _subscription;
  final _pending = <int, Completer<Map<String, Object?>>>{};
  final _events = StreamController<Map<String, Object?>>.broadcast();

  /// Events from the streams subscribed with `streamListen`.
  Stream<Map<String, Object?>> get events => _events.stream;
  var _id = 0;
  bool _closed = false;
  bool get isClosed => _closed;

  /// Connects to the service at [uri], the address `Service.getInfo` reports.
  /// With [address] the connection goes to that interface instead of the host
  /// in [uri], which is how a service that listens on a tunnel is reached.
  static Future<VmServiceClient> connect(
    Uri uri, {
    InternetAddress? address,
    Duration timeout = const Duration(seconds: 5),
  }) async {
    final path = uri.path.endsWith('/') ? uri.path : '${uri.path}/';
    final socketUri = uri.replace(
      scheme: uri.scheme == 'https' ? 'wss' : 'ws',
      path: '${path}ws',
    );
    HttpClient? client;
    if (address != null) {
      client = HttpClient()
        ..connectionFactory = (url, proxyHost, proxyPort) =>
            Socket.startConnect(address, url.port);
    }
    // The client owns the socket and closes it in [close].
    // ignore: close_sinks
    final socket = await WebSocket.connect(
      socketUri.toString(),
      customClient: client,
    ).timeout(timeout);
    return VmServiceClient._(socket);
  }

  /// Whether something accepts connections at [address] and [port].
  static Future<bool> reachable(
    InternetAddress address,
    int port, {
    Duration timeout = const Duration(milliseconds: 800),
  }) async {
    try {
      final socket = await Socket.connect(address, port, timeout: timeout);
      socket.destroy();
      return true;
    } on Object {
      return false;
    }
  }

  void _onMessage(Object? data) {
    if (data is! String) return;
    final Object? message;
    try {
      message = jsonDecode(data);
    } on FormatException {
      return;
    }
    if (message is! Map<String, Object?>) return;
    if (message['method'] == 'streamNotify') {
      final params = message['params'];
      if (params is Map<String, Object?>) _events.add(params);
      return;
    }
    final raw = message['id'];
    final id = raw is int ? raw : int.tryParse('$raw');
    final completer = id == null ? null : _pending.remove(id);
    if (completer == null) return;
    final error = message['error'];
    if (error is Map) {
      completer.completeError(
        VmServiceException('${error['message'] ?? 'request failed'}'),
      );
    } else {
      final result = message['result'];
      completer.complete(
        result is Map<String, Object?> ? result : <String, Object?>{},
      );
    }
  }

  void _closeAll() {
    _closed = true;
    if (!_events.isClosed) unawaited(_events.close());
    for (final completer in _pending.values) {
      completer.completeError(const VmServiceException('connection closed'));
    }
    _pending.clear();
  }

  Future<Map<String, Object?>> call(
    String method, [
    Map<String, Object?> params = const {},
  ]) {
    if (_closed) {
      return Future.error(const VmServiceException('connection closed'));
    }
    final id = ++_id;
    final completer = Completer<Map<String, Object?>>();
    _pending[id] = completer;
    _socket.add(
      jsonEncode({
        'jsonrpc': '2.0',
        'id': '$id',
        'method': method,
        'params': params,
      }),
    );
    return completer.future.timeout(
      const Duration(seconds: 20),
      onTimeout: () {
        _pending.remove(id);
        throw const VmServiceException('timed out');
      },
    );
  }

  Future<void> close() async {
    _closed = true;
    if (!_events.isClosed) await _events.close();
    await _subscription.cancel();
    await _socket.close();
  }
}
