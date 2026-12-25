import 'dart:async';
import 'dart:developer' as developer;
import 'dart:io';
import 'dart:isolate';
import 'package:zapbird_protocol/zapbird_protocol.dart';
import 'package:zapbird_transport/zapbird_transport.dart';

/// How applying an update went. See [ReloadResult].
typedef HotReloadResult = ReloadResult;

/// Applies an incremental kernel file to the running project.
abstract interface class HotReloader {
  /// A failure means the change could not be applied and the project has to
  /// be restarted.
  Future<HotReloadResult> apply(File update);
}

/// Reloads through the VM service of this process. The project runs in its own
/// engine, in the same VM as the runner, so its isolate is one of this VM's.
final class VmHotReloader implements HotReloader {
  VmHotReloader({
    Future<Uri?> Function()? serviceUri,
    String? Function()? runnerIsolateId,
    Future<List<InternetAddress>> Function()? interfaces,
    this.fallbackHosts = const ['127.0.0.1', '::1', 'localhost'],
    this.runnerLibrary = 'package:zapbird_runner/',
    this.isolateWait = const Duration(seconds: 5),
  }) : _serviceUri = serviceUri ?? _processServiceUri,
       _runnerIsolateId = runnerIsolateId ?? _currentIsolateId,
       _interfaces = interfaces ?? _deviceAddresses;

  final Future<Uri?> Function() _serviceUri;
  final String? Function() _runnerIsolateId;
  final Future<List<InternetAddress>> Function() _interfaces;

  /// Other loopback names to try when the reported host refuses.
  final List<String> fallbackHosts;

  /// Libraries under this prefix belong to the runner, not the project.
  final String runnerLibrary;

  /// How long to wait for the project's isolate to appear after it starts.
  final Duration isolateWait;
  VmServiceClient? _client;
  bool _closed = false;
  Future<VmServiceClient> _retain(VmServiceClient client) async {
    if (_closed) {
      await client.close();
      throw const VmServiceException('Reloader closed');
    }
    return _client = client;
  }

  static Future<Uri?> _processServiceUri() async {
    var info = await developer.Service.getInfo();
    if (info.serverUri == null) {
      // Starts the service if the embedder did not.
      info = await developer.Service.controlWebServer(enable: true);
    }
    return info.serverUri;
  }

  /// Every address this device has, including tunnels the debugger uses.
  static Future<List<InternetAddress>> _deviceAddresses() async {
    final found = <InternetAddress>[];
    for (final interface in await NetworkInterface.list(
      includeLoopback: true,
      includeLinkLocal: true,
    )) {
      found.addAll(interface.addresses);
    }
    return found;
  }

  static String? _currentIsolateId() =>
      developer.Service.getIsolateId(Isolate.current);

  Future<VmServiceClient> _connect() async {
    if (_closed) throw const VmServiceException('Reloader closed');
    final existing = _client;
    if (existing != null && !existing.isClosed) return existing;
    final uri = await _serviceUri();
    if (uri == null) throw const VmServiceException('no VM service');
    final errors = <String>[];
    // The reported host first, then other names for the same machine.
    final hosts = <String>{uri.host, for (final host in fallbackHosts) host};
    for (final host in hosts) {
      try {
        return _retain(
          await VmServiceClient.connect(
            uri.replace(host: host),
            timeout: const Duration(seconds: 2),
          ),
        );
      } on Object catch (error) {
        if (_closed) rethrow;
        errors.add('$host ${_brief(error)}');
      }
    }
    // The service can listen on an interface other than loopback, such as the
    // tunnel the debugger uses. Look for the one that answers.
    final addresses = await _interfaces();
    final answers = await Future.wait([
      for (final address in addresses)
        VmServiceClient.reachable(address, uri.port),
    ]);
    for (var i = 0; i < addresses.length; i++) {
      if (!answers[i]) continue;
      try {
        return _retain(
          await VmServiceClient.connect(
            uri,
            address: addresses[i],
            timeout: const Duration(seconds: 3),
          ),
        );
      } on Object catch (error) {
        if (_closed) rethrow;
        errors.add('${addresses[i].address} ${_brief(error)}');
      }
    }
    errors.add(
      'port ${uri.port} answered on none of ${addresses.map((a) => a.address).join(', ')}',
    );
    throw VmServiceException(errors.join('; '));
  }

  String _brief(Object error) =>
      error.toString().replaceAll(RegExp(r'\s+'), ' ').split(',').first;

  @override
  Future<HotReloadResult> apply(File update) async {
    final VmServiceClient client;
    try {
      client = await _connect();
    } on Object catch (error) {
      return HotReloadResult.failure(
        'connecting to the VM service: $error',
        unreachable: true,
      );
    }
    return reloadProject(
      client,
      updateUri: update.absolute.uri.toString(),
      runnerIsolateId: _runnerIsolateId(),
      runnerLibrary: runnerLibrary,
      isolateWait: isolateWait,
    );
  }

  Future<void> close() async {
    _closed = true;
    await _client?.close();
  }
}

/// Asks the computer to do the reload, through the VM service it can reach.
/// This is for phones where the app cannot connect to its own VM service.
final class ServerHotReloader implements HotReloader {
  ServerHotReloader(
    this._send, {
    Future<Uri?> Function()? serviceUri,
    String? Function()? runnerIsolateId,
  }) : _serviceUri = serviceUri ?? VmHotReloader._processServiceUri,
       _runnerIsolateId = runnerIsolateId ?? VmHotReloader._currentIsolateId;

  final Future<KernelReloadResult> Function(KernelReloadRequest) _send;
  final Future<Uri?> Function() _serviceUri;
  final String? Function() _runnerIsolateId;

  @override
  Future<HotReloadResult> apply(File update) async {
    try {
      final uri = await _serviceUri();
      if (uri == null) return const HotReloadResult.failure('no VM service');
      final result = await _send(
        KernelReloadRequest.fromJson({
          'schemaVersion': 1,
          'vmService': uri.toString(),
          'update': update.absolute.uri.toString(),
          'runnerIsolate': _runnerIsolateId(),
        }),
      );
      return result.ok
          ? const HotReloadResult.success()
          : HotReloadResult.failure(
              result.reason ?? 'the computer could not reload',
            );
    } on Object catch (error) {
      return HotReloadResult.failure('asking the computer to reload: $error');
    }
  }
}

/// Tries the app's own connection to the VM service. If that cannot be made at
/// all, it uses the computer's instead, and keeps doing so.
final class FallbackHotReloader implements HotReloader {
  FallbackHotReloader(this.primary, this.secondary);
  final HotReloader primary;
  final HotReloader secondary;
  var _primaryUnreachable = false;

  @override
  Future<HotReloadResult> apply(File update) async {
    if (!_primaryUnreachable) {
      final result = await primary.apply(update);
      if (!(result.unreachable)) return result;
      _primaryUnreachable = true;
    }
    return secondary.apply(update);
  }
}
