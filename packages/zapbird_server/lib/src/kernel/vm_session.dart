import 'dart:async';
import 'dart:convert';
import 'package:zapbird_protocol/zapbird_protocol.dart';
import 'package:zapbird_transport/zapbird_transport.dart';

/// The computer's connection to the VM service of the phone, which it reaches
/// through the port that `flutter run` forwards. It reloads updates into the
/// project and collects what the project prints. The addresses were checked to
/// be on this computer when the requests were decoded.
///
/// The connection and the project's isolate are kept between reloads, since
/// opening them costs more than a reload. Either is looked up again if it
/// stops working.
final class VmSession {
  VmSession({this.onOutput});

  /// Receives lines the project printed, and its errors, for showing in the
  /// terminal.
  final void Function(String line)? onOutput;

  VmServiceClient? _client;
  StreamSubscription<Map<String, Object?>>? _events;
  String? _address;
  String? _isolateId;
  String? _runnerIsolate;
  Future<void> _lock = Future.value();
  final _partial = StringBuffer();

  /// Lines the runner itself prints start with this and are not shown.
  static const runnerPrefix = '[Zapbird]';

  /// Connects and starts collecting output, before any reload.
  Future<void> attach(KernelAttachRequest request) async {
    await _serial(() async {
      _runnerIsolate = request.runnerIsolate;
      await _connect(request.vmService);
    });
  }

  /// Rebuilds the widgets without new code, as a plain hot reload.
  Future<KernelReloadResult> reassemble() => _serial(() async {
    final client = _client;
    if (client == null || client.isClosed) {
      return KernelReloadResult.failure(
        'No phone is attached yet. Open the project on the phone first.',
      );
    }
    try {
      final isolateId =
          _isolateId ??
          await findProjectIsolate(client, runnerIsolateId: _runnerIsolate);
      if (isolateId == null) {
        return KernelReloadResult.failure('The project is not running.');
      }
      _isolateId = isolateId;
      await client.call('ext.flutter.reassemble', {'isolateId': isolateId});
      return const KernelReloadResult.success();
    } on Object catch (error) {
      return KernelReloadResult.failure('$error');
    }
  });

  /// Serialised, so two saves in a row reload one after the other.
  Future<KernelReloadResult> reload(KernelReloadRequest request) =>
      _serial(() => _reload(request));

  Future<T> _serial<T>(Future<T> Function() action) {
    final result = _lock.then((_) => action());
    _lock = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }

  Future<KernelReloadResult> _reload(KernelReloadRequest request) async {
    final VmServiceClient client;
    try {
      _runnerIsolate = request.runnerIsolate ?? _runnerIsolate;
      client = await _connect(request.vmService);
    } on Object catch (error) {
      return KernelReloadResult.failure(
        'The computer could not reach the VM service at ${request.vmService}: $error',
      );
    }
    var result = await _apply(client, request, _isolateId);
    if (!result.ok && _isolateId != null && !client.isClosed) {
      // The isolate may be a stale one, for example after the project restarted.
      _isolateId = null;
      result = await _apply(client, request, null);
    } else if (!result.ok && client.isClosed) {
      await _drop();
    }
    return result.ok
        ? const KernelReloadResult.success()
        : KernelReloadResult.failure(result.reason ?? 'reload failed');
  }

  Future<ReloadResult> _apply(
    VmServiceClient client,
    KernelReloadRequest request,
    String? known,
  ) async {
    final result = await reloadProject(
      client,
      updateUri: request.update,
      runnerIsolateId: request.runnerIsolate,
      knownIsolateId: known,
    );
    if (result.ok) _isolateId = result.isolateId;
    return result;
  }

  Future<VmServiceClient> _connect(String address) async {
    final existing = _client;
    if (existing != null && !existing.isClosed && _address == address) {
      return existing;
    }
    await _drop();
    final client = await VmServiceClient.connect(
      Uri.parse(address),
      timeout: const Duration(seconds: 5),
    );
    _address = address;
    _isolateId = null;
    _client = client;
    _events = client.events.listen(_onEvent);
    // Output is best effort. A VM that lacks a stream still reloads.
    for (final stream in const ['Stdout', 'Stderr', 'Extension', 'Logging']) {
      unawaited(
        client
            .call('streamListen', {'streamId': stream})
            .then<void>((_) {}, onError: (Object _) {}),
      );
    }
    return client;
  }

  Future<void> _drop() async {
    final client = _client;
    _client = null;
    _isolateId = null;
    await _events?.cancel();
    _events = null;
    await client?.close();
  }

  void _onEvent(Map<String, Object?> params) {
    final sink = onOutput;
    if (sink == null) return;
    final event = params['event'];
    if (event is! Map) return;
    switch (params['streamId']) {
      case 'Stdout' || 'Stderr':
        final bytes = event['bytes'];
        if (bytes is String) _text(base64Decode(bytes), sink);
      case 'Logging':
        final record = event['logRecord'];
        if (record is Map) {
          final message = _value(record['message']);
          final name = _value(record['loggerName']);
          if (message != null) {
            sink(name == null || name.isEmpty ? message : '[$name] $message');
          }
        }
      case 'Extension':
        if (event['extensionKind'] == 'Flutter.Error') {
          final data = event['extensionData'];
          if (data is Map) {
            final text = data['renderedErrorText'] ?? data['description'];
            if (text is String) sink(text.trimRight());
          }
        }
    }
  }

  /// Output arrives in pieces that may not end on a line.
  void _text(List<int> bytes, void Function(String) sink) {
    _partial.write(utf8.decode(bytes, allowMalformed: true));
    final text = _partial.toString();
    final end = text.lastIndexOf('\n');
    if (end < 0) {
      if (_partial.length > 8192) {
        sink(text);
        _partial.clear();
      }
      return;
    }
    _partial
      ..clear()
      ..write(text.substring(end + 1));
    for (final line in text.substring(0, end).split('\n')) {
      if (line.isNotEmpty && !line.startsWith(runnerPrefix)) sink(line);
    }
  }

  String? _value(Object? ref) => ref is Map && ref['valueAsString'] is String
      ? ref['valueAsString'] as String
      : null;

  Future<void> close() => _drop();
}
