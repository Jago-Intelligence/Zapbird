import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:zapbird_protocol/zapbird_protocol.dart';
import 'bounded_stream.dart';
import 'tls_trust.dart';
import 'transport_exception.dart';

final class ArtifactDownload {
  ArtifactDownload(this.manifest, this.bytes);
  final ArtifactManifest manifest;
  final Uint8List bytes;
}

abstract interface class RunnerLink {
  bool get isClosed;
  bool get canResume;

  /// True when the pairing QR code behind this connection can still be used to
  /// join again, which it can for a day unless the server was stopped.
  bool get canRepair;
  DateTime? get expiresAt;
  Future<void> pair();
  Future<PreviewStatus> previewStatus();

  /// Tells the computer what the project printed, so it shows in the terminal.
  Future<void> sendLogs(ProjectLogBatch batch);

  /// What the compiler said about the last failed save.
  Future<String> fetchDiagnostics();

  /// Asks the computer to build the project again, and returns the new status.
  Future<PreviewStatus> restart(RestartMode mode);

  /// The Dart files the computer lets this phone edit, or null when it does not.
  Future<FileListing?> listFiles();

  Future<FileContent> readFile(String path);

  Future<WriteResult> writeFile(FileWrite write);

  /// Answers when the project's status differs from the one given, or after
  /// about half a minute with the unchanged status.
  Future<PreviewStatus> waitForPreview({String? digest, bool failed = false});
  Future<ArtifactDownload> fetch();
  Future<KernelBundleManifest> bundleManifest();
  Stream<List<int>> bundleFile(BundleFile file);
  Future<KernelUpdateList> updateList();
  Future<KernelUpdateList> waitForUpdates({
    required String base,
    required int after,
    required bool failed,
    required int epoch,
  });
  Stream<List<int>> updateFile(KernelUpdate update);
  Future<void> requestRebase();
  Future<KernelReloadResult> reloadOnServer(KernelReloadRequest request);
  Future<void> enableResume();
  Future<void> renew();
  Future<void> resume();

  /// Pairs again with the same QR code, after the session and its resume
  /// credential were both lost.
  Future<void> repair();
  Future<void> attach(KernelAttachRequest request);
  Future<void> disconnect();
  void close();
}

/// A connection that can also fetch a project's assets. Only a bytecode project
/// has any; the other runtimes do not need it.
abstract interface class AssetLink {
  Future<AssetBundleManifest> assetManifest();
  Stream<List<int>> assetFile(BundleFile file);
}

/// A connection that can ask what the project calls itself: its app name, its
/// bundle identifiers and its icon. A computer that does not know answers with
/// an error, and the caller carries on without.
abstract interface class AppInfoLink {
  Future<AppInfo> fetchAppInfo();
}

/// A connection that can ask whether a save can be applied to the running code.
abstract interface class PatchLink {
  /// Whether the newest build can replace [base], the build the phone runs
  /// whose classes are those of [root], the build it loaded last.
  Future<PatchVerdict> patchVerdict(
    String base,
    String root,
    Set<String> features,
  );

  /// The bytes of the patch module a verdict named. The caller checks them
  /// against the digest in the verdict.
  Future<Uint8List> fetchPatchModule(String digest, int size);
}

/// Asks the computer to open a file of the project in its editor.
abstract interface class EditorLink {
  /// Opens [file] (a `package:`, `lib/` or `file:` path of the project) at
  /// [line] and [column]. Returns what the computer did, in words.
  Future<String> openInEditor(String file, {int? line, int? column});
}

final class RunnerConnection
    implements RunnerLink, AssetLink, PatchLink, EditorLink, AppInfoLink {
  RunnerConnection(
    this.ticket,
    RuntimeDescriptor expected, {
    DateTime Function()? now,
    this.runnerBuild,
  }) : _now = now ?? DateTime.now {
    if (!expected.matches(ticket.runtime))
      throw const TransportException('incompatible_runtime');
    if (!ticket.expiresAt.isAfter(_now().toUtc()))
      throw const TransportException('expired_ticket');
    _http = _newClient();
  }

  /// The runner build this phone runs, as its digest. It goes to the computer in the
  /// User-Agent of every request, so the computer can use the SDK made for this runner
  /// without being told. Left out when the runner has no bytecode host.
  final String? runnerBuild;

  /// What the User-Agent says, such as `Zapbird-runner/b65d7727ca02`.
  static String agentFor(String build) =>
      'Zapbird-runner/${build.length > 12 ? build.substring(0, 12) : build}';

  HttpClient _newClient() =>
      HttpClient(context: trustCertificate(ticket.certificate))
        ..userAgent = runnerBuild == null ? null : agentFor(runnerBuild!)
        ..autoUncompress = false
        ..connectionTimeout = const Duration(seconds: 5)
        ..idleTimeout = const Duration(seconds: 5)
        ..maxConnectionsPerHost = 2
        ..findProxy = (_) => 'DIRECT';

  final PairingTicket ticket;
  final DateTime Function() _now;

  /// The address in use: the ticket's, or another address of the same
  /// computer after this one stopped answering.
  late Uri _endpoint = ticket.endpoint;
  Uri get endpoint => _endpoint;
  late HttpClient _http;
  String? _token;
  String? _resume;
  DateTime? _expires;
  bool _closed = false;
  bool _disconnected = false;
  bool _disconnecting = false;
  bool get isClosed => _closed;

  /// Whether the session can be re-established after it is lost.
  bool get canResume => _resume != null;

  @override
  bool get canRepair =>
      !_disconnected &&
      !_disconnecting &&
      ticket.expiresAt.isAfter(_now().toUtc());

  /// When the current session ends unless it is renewed.
  DateTime? get expiresAt => _expires;

  Future<Uint8List> _request(
    String method,
    String path,
    int limit, [
    Object? body,
    Duration timeout = const Duration(seconds: 10),
    Set<String> recoverable = const {},
  ]) async {
    try {
      return await _requestOnce(
        method,
        path,
        limit,
        body,
        timeout,
        recoverable,
      );
    } on Object catch (error) {
      // A connection that was closed by the other side just as it was reused is
      // not a lost session. Reading is safe to repeat, so it is tried once more
      // on a new connection.
      final broken =
          error is SocketException ||
          error is HttpException ||
          error is HandshakeException;
      if (method != 'GET' || !broken || _disconnected || _disconnecting) {
        rethrow;
      }
      await Future<void>.delayed(const Duration(milliseconds: 150));
      try {
        return await _requestOnce(
          method,
          path,
          limit,
          body,
          timeout,
          recoverable,
        );
      } on Object catch (again) {
        _failed(again);
        rethrow;
      }
    }
  }

  Future<Uint8List> _requestOnce(
    String method,
    String path,
    int limit, [
    Object? body,
    Duration timeout = const Duration(seconds: 10),
    Set<String> recoverable = const {},
  ]) async {
    if (_closed) throw const TransportException('connection_closed');
    try {
      return await (() async {
        final request = await _http.openUrl(method, _endpoint.resolve(path));
        request.followRedirects = false;
        if (_token != null)
          request.headers.set('Authorization', 'Bearer $_token');
        if (body != null) {
          final bytes = utf8.encode(jsonEncode(body));
          request.headers.contentType = ContentType.json;
          request.contentLength = bytes.length;
          request.add(bytes);
        }
        final response = await request.close();
        if (response.statusCode != 200)
          throw TransportException('http_${response.statusCode}');
        if (response.headers.value('content-encoding') != null ||
            response.contentLength > limit) {
          throw const TransportException('response_limit');
        }
        return readBounded(response, limit);
      })().timeout(timeout);
    } catch (error) {
      _failed(error);
      rethrow;
    }
  }

  /// Only the computer refusing this runner ends the session. A slow build, a
  /// timeout or a dropped socket keeps it: the pooled sockets are replaced so
  /// the next request starts clean, and the token stays good.
  void _failed(Object error) {
    if (error is TransportException &&
        (error.code == 'http_401' || error.code == 'http_403')) {
      close();
      return;
    }
    final stuck =
        error is TimeoutException ||
        error is SocketException ||
        error is HttpException ||
        error is HandshakeException;
    if (stuck && !_closed) {
      _http.close(force: true);
      _http = _newClient();
      // The computer may be reachable at another of its addresses, such as
      // its Tailscale one once the phone left the Wi-Fi. The next request
      // tries that one; the certificate covers both.
      final all = ticket.endpoints;
      if (all.length > 1) {
        _endpoint = all[(all.indexOf(_endpoint) + 1) % all.length];
      }
    }
  }

  Future<void> pair() async {
    if (_token != null) throw const TransportException('already_paired');
    final bytes = await _request(
      'POST',
      '/v1/pair',
      1024,
      PairRequest.fromJson({
        'schemaVersion': 1,
        'secret': ticket.secret,
        'runtime': ticket.runtime.toJson(),
      }).toJson(),
    );
    final response = PairResponse.decode(bytes);
    _token = response.token;
    _expires = response.expiresAt;
  }

  void _requireSession() {
    if (_token == null || !_expires!.isAfter(_now().toUtc())) {
      close();
      throw const TransportException('session_expired');
    }
  }

  Future<PreviewStatus> previewStatus() async {
    _requireSession();
    return PreviewStatus.decode(await _request('GET', '/v1/preview', 1024));
  }

  /// The digest the computer last reported. The module is asked for with the
  /// manifest rather than after it, which saves a round trip on every save.
  String? _announced;

  Future<ArtifactDownload> fetch() async {
    _requireSession();
    final announced = _announced;
    if (announced != null) {
      final early = _artifact(
        announced,
        ProtocolLimits.maxBytecodeArtifactBytes,
      ).then<Uint8List?>((bytes) => bytes, onError: (Object _) => null);
      final manifest = await _manifest();
      final bytes = await early;
      if (bytes != null &&
          manifest.digest == announced &&
          bytes.length == manifest.size) {
        return ArtifactDownload(manifest, bytes);
      }
      _requireSession();
      return ArtifactDownload(
        manifest,
        await _artifact(manifest.digest, manifest.size),
      );
    }
    final manifest = await _manifest();
    return ArtifactDownload(
      manifest,
      await _artifact(manifest.digest, manifest.size),
    );
  }

  Future<ArtifactManifest> _manifest() async {
    final manifest = ArtifactManifest.decode(
      await _request(
        'GET',
        '/v1/manifest',
        ProtocolLimits.maxManifestBytes,
        null,
        const Duration(seconds: 20),
      ),
    );
    if (!manifest.runtime.matches(ticket.runtime))
      throw const TransportException('runtime_changed');
    return manifest;
  }

  /// A module may arrive compressed. It is expanded only up to [limit], so a
  /// reply cannot grow past what the manifest promised.
  Future<Uint8List> _artifact(
    String digest,
    int limit, [
    String prefix = '/v1/artifacts/',
  ]) async {
    try {
      return await _artifactOnce(digest, limit, prefix);
    } on Object catch (error) {
      if (!(error is SocketException ||
              error is HttpException ||
              error is HandshakeException) ||
          _closed ||
          _disconnected ||
          _disconnecting) {
        rethrow;
      }
      await Future<void>.delayed(const Duration(milliseconds: 150));
      return _artifactOnce(digest, limit, prefix);
    }
  }

  Future<Uint8List> _artifactOnce(
    String digest,
    int limit, [
    String prefix = '/v1/artifacts/',
  ]) async {
    if (_closed) throw const TransportException('connection_closed');
    try {
      return await (() async {
        final request = await _http.openUrl(
          'GET',
          _endpoint.resolve('$prefix$digest'),
        );
        request.followRedirects = false;
        request.headers.set('Authorization', 'Bearer $_token');
        request.headers.set('Accept-Encoding', 'gzip');
        final response = await request.close();
        if (response.statusCode != 200)
          throw TransportException('http_${response.statusCode}');
        final encoding = response.headers.value('content-encoding');
        if (encoding != null && encoding != 'gzip' ||
            response.contentLength > limit) {
          throw const TransportException('response_limit');
        }
        return readBounded(
          encoding == null ? response : gzip.decoder.bind(response),
          limit,
        );
      })().timeout(const Duration(seconds: 20));
    } catch (error) {
      _failed(error);
      rethrow;
    }
  }

  static const _editFailures = {'http_400', 'http_413', 'http_415'};

  @override
  Future<AppInfo> fetchAppInfo() async {
    _requireSession();
    return AppInfo.decode(
      await _request('GET', '/v1/app-info', AppInfo.maxMessageBytes),
    );
  }

  @override
  Future<String> fetchDiagnostics() async {
    _requireSession();
    final bytes = await _request(
      'GET',
      '/v1/diagnostics',
      4 * EditLimits.maxDiagnosticsChars,
    );
    return DiagnosticsText.decode(bytes).text;
  }

  @override
  Future<PreviewStatus> restart(RestartMode mode) async {
    _requireSession();
    return PreviewStatus.decode(
      await _request(
        'POST',
        '/v1/restart',
        1024,
        RestartRequest(mode).toJson(),
        const Duration(seconds: 150),
      ),
    );
  }

  @override
  Future<FileListing?> listFiles() async {
    _requireSession();
    try {
      return FileListing.decode(
        await _request('GET', '/v1/edit/files', 1024 * 1024),
      );
    } on TransportException catch (error) {
      if (error.code == 'http_404') return null;
      rethrow;
    }
  }

  @override
  Future<FileContent> readFile(String path) async {
    _requireSession();
    return FileContent.decode(
      await _request(
        'POST',
        '/v1/edit/read',
        EditLimits.maxBodyBytes,
        FileRef(path).toJson(),
        const Duration(seconds: 10),
        _editFailures,
      ),
    );
  }

  @override
  Future<WriteResult> writeFile(FileWrite write) async {
    _requireSession();
    return WriteResult.decode(
      await _request(
        'PUT',
        '/v1/edit/file',
        1024,
        write.toJson(),
        const Duration(seconds: 10),
        _editFailures,
      ),
    );
  }

  @override
  Future<void> sendLogs(ProjectLogBatch batch) async {
    _requireSession();
    await _request('POST', '/v1/logs', 256, batch.toJson());
  }

  @override
  Future<PreviewStatus> waitForPreview({
    String? digest,
    bool failed = false,
  }) async {
    _requireSession();
    final status = PreviewStatus.decode(
      await _request(
        'GET',
        '/v1/preview/wait/${digest ?? 'none'}/${failed ? 1 : 0}',
        1024,
        null,
        const Duration(seconds: 40),
      ),
    );
    _announced = status.digest;
    return status;
  }

  Future<KernelBundleManifest> bundleManifest() async {
    _requireSession();
    final manifest = KernelBundleManifest.decode(
      await _request(
        'GET',
        '/v1/bundle',
        ProtocolLimits.maxBundleManifestBytes,
      ),
    );
    if (!manifest.runtime.matches(ticket.runtime)) {
      throw const TransportException('runtime_changed');
    }
    return manifest;
  }

  @override
  Future<Uint8List> fetchPatchModule(String digest, int size) {
    _requireSession();
    return _artifact(digest, size, '/v1/patches/');
  }

  @override
  Future<PatchVerdict> patchVerdict(
    String base,
    String root,
    Set<String> features,
  ) async {
    _requireSession();
    final sorted = features.toList()..sort();
    final bytes = await _request(
      'POST',
      '/v1/patch',
      ProtocolLimits.maxPatchVerdictBytes,
      {'base': base, 'root': root, 'features': sorted},
      const Duration(seconds: 20),
    );
    return PatchVerdict.fromJson(jsonDecode(utf8.decode(bytes)));
  }

  @override
  Future<String> openInEditor(String file, {int? line, int? column}) async {
    _requireSession();
    final bytes = await _request(
      'POST',
      '/v1/open',
      1024,
      {'file': file, 'line': ?line, 'column': ?column},
      const Duration(seconds: 10),
      const {'http_400', 'http_404', 'http_429'},
    );
    final reply = jsonDecode(utf8.decode(bytes));
    final said = reply is Map ? reply['opened'] : null;
    return said is String ? said : 'Opened on your computer.';
  }

  @override
  Future<AssetBundleManifest> assetManifest() async {
    _requireSession();
    return AssetBundleManifest.decode(
      await _request(
        'GET',
        '/v1/assets',
        ProtocolLimits.maxBundleManifestBytes,
      ),
    );
  }

  /// Streams one asset, with the same guarantees as [bundleFile].
  @override
  Stream<List<int>> assetFile(BundleFile file) =>
      _stream('/v1/assets/files/${file.digest}', file.size);

  /// Streams one bundle file. The server must send exactly [file.size] bytes;
  /// anything else, or a transfer that stalls, ends with an error. The caller
  /// checks the digest while writing.
  Stream<List<int>> bundleFile(BundleFile file) =>
      _stream('/v1/bundle/files/${file.digest}', file.size);

  Stream<List<int>> _stream(String path, int size) async* {
    _requireSession();
    if (_closed) throw const TransportException('connection_closed');
    try {
      final request = await _http
          .openUrl('GET', _endpoint.resolve(path))
          .timeout(const Duration(seconds: 10));
      request.followRedirects = false;
      request.headers.set('Authorization', 'Bearer $_token');
      final response = await request.close().timeout(
        const Duration(seconds: 10),
      );
      if (response.statusCode != 200) {
        await response.drain<void>().catchError((Object _) {});
        throw TransportException('http_${response.statusCode}');
      }
      if (response.headers.value('content-encoding') != null ||
          response.contentLength != size) {
        await response.drain<void>().catchError((Object _) {});
        throw const TransportException('response_limit');
      }
      var received = 0;
      await for (final chunk in response.timeout(
        const Duration(seconds: 30),
        onTimeout: (sink) => sink.addError(const TransportException('stalled')),
      )) {
        received += chunk.length;
        if (received > size) throw const TransportException('response_limit');
        yield chunk;
      }
      if (received != size) throw const TransportException('response_limit');
    } on TimeoutException {
      throw const TransportException('timeout');
    }
  }

  Future<KernelUpdateList> updateList() async {
    _requireSession();
    return KernelUpdateList.decode(
      await _request(
        'GET',
        '/v1/updates',
        ProtocolLimits.maxBundleManifestBytes,
      ),
    );
  }

  /// Waits for the updates to differ from what the runner has, which is the
  /// bundle [base], the last update [after] it applied, whether it last saw a
  /// build error, and the last restart ([epoch]) it acted on. The server answers as soon as there is news, or after
  /// about half a minute with the unchanged state.
  Future<KernelUpdateList> waitForUpdates({
    required String base,
    required int after,
    required bool failed,
    required int epoch,
  }) async {
    _requireSession();
    return KernelUpdateList.decode(
      await _request(
        'GET',
        '/v1/updates/wait/$base/$after/${failed ? 1 : 0}/$epoch',
        ProtocolLimits.maxBundleManifestBytes,
        null,
        const Duration(seconds: 40),
      ),
    );
  }

  /// Streams one incremental update, with the same guarantees as [bundleFile].
  Stream<List<int>> updateFile(KernelUpdate update) =>
      _stream('/v1/updates/${update.digest}', update.size);

  /// Asks the server for a fresh bundle after an update could not be applied.
  Future<void> requestRebase() async {
    _requireSession();
    await _request('POST', '/v1/rebase', 256, const <String, Object?>{});
  }

  /// Asks the server to reload an update that is already on the phone, using
  /// the VM service the computer can reach. It needs a running `flutter run`
  /// or similar that forwards the phone's VM service to this computer.
  Future<KernelReloadResult> reloadOnServer(KernelReloadRequest request) async {
    _requireSession();
    return KernelReloadResult.decode(
      await _request(
        'POST',
        '/v1/reload',
        2048,
        request.toJson(),
        const Duration(seconds: 30),
      ),
    );
  }

  /// Asks for a credential that lets this runner rejoin if it loses its
  /// session, for example when the network drops.
  Future<void> enableResume() async {
    _requireSession();
    final grant = ResumeGrant.decode(
      await _request(
        'POST',
        '/v1/resume-grant',
        1024,
        const <String, Object?>{},
      ),
    );
    if (_disconnected || _disconnecting)
      throw const TransportException('cannot_resume');
    _resume = grant.resume;
  }

  /// Extends the session. Call it before [expiresAt].
  Future<void> renew() async {
    _requireSession();
    final response = PairResponse.decode(
      await _request('POST', '/v1/renew', 1024, const <String, Object?>{}),
    );
    _expires = response.expiresAt;
  }

  /// Starts a new session from the credential given by [enableResume], after
  /// the old one was lost or ended. Throws if the server no longer knows it.
  Future<void> resume() async {
    if (_disconnected || _disconnecting)
      throw const TransportException('cannot_resume');
    final credential = _resume;
    if (credential == null) throw const TransportException('cannot_resume');
    _http.close(force: true);
    _http = _newClient();
    _closed = false;
    _token = null;
    try {
      final response = PairResponse.decode(
        await _request(
          'POST',
          '/v1/resume',
          1024,
          ResumeRequest.fromJson({
            'schemaVersion': 1,
            'resume': credential,
            'runtime': ticket.runtime.toJson(),
          }).toJson(),
        ),
      );
      if (_disconnected || _disconnecting)
        throw const TransportException('cannot_resume');
      _token = response.token;
      _expires = response.expiresAt;
    } on TransportException catch (error) {
      // The server no longer knows this runner, so there is nothing to retry.
      if (error.code == 'http_401' || error.code == 'http_409') _resume = null;
      rethrow;
    }
  }

  @override
  Future<void> repair() async {
    if (!canRepair) throw const TransportException('cannot_repair');
    _http.close(force: true);
    _http = _newClient();
    _closed = false;
    _token = null;
    _resume = null;
    await pair();
    try {
      await enableResume();
    } on Object {
      // Rejoining by QR code still works without it.
    }
  }

  /// Tells the computer where this phone's VM service is, so it can collect
  /// the project's output.
  Future<void> attach(KernelAttachRequest request) async {
    _requireSession();
    await _request('POST', '/v1/attach', 256, request.toJson());
  }

  Future<void> disconnect() async {
    if (_disconnected || _disconnecting) return;
    _disconnecting = true;
    _resume = null;
    try {
      if (!_closed && _token != null)
        await _request('DELETE', '/v1/session', 256);
    } finally {
      _disconnected = true;
      _expires = null;
      close();
    }
  }

  void close() {
    _closed = true;
    _token = null;
    _http.close(force: true);
  }
}
