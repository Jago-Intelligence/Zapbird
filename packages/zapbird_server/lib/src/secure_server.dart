import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:zapbird_protocol/zapbird_protocol.dart';
import 'package:zapbird_transport/zapbird_transport.dart';
import 'artifact_source.dart';
import 'bytecode/project_assets.dart';
import 'editor_opener.dart';
import 'kernel/kernel_bundle_source.dart';
import 'pairing_store.dart';
import 'phone_editor.dart';
import 'server_exception.dart';

/// The runner build in a User-Agent such as `Zapbird-runner/b65d7727ca02`, or null
/// for any other client.
String? runnerBuildOfAgent(String? agent) =>
    agent == null ? null : _runnerAgent.firstMatch(agent)?.group(1);

final _runnerAgent = RegExp(r'^Zapbird-runner/([0-9a-f]{12})$');

final class SecureDevServer {
  SecureDevServer._(
    this._servers,
    this.pairing,
    this.source,
    this.previewStatus,
    this.kernel,
    this.reload,
    this.attach,
    this.assets,
    this.log,
    this.diagnostics,
    this.restart,
    this.editor,
    this.connect,
    this.paired,
    this.trace,
    this.opener,
    this.appInfo,
    this.runnerSeen,
  ) {
    for (final server in _servers) {
      _subscriptions.add(
        server.listen(
          (request) {
            unawaited(_handle(request));
          },
          onError: (Object error) => trace?.call(
            'connection failed before a request: ${error.runtimeType}',
          ),
        ),
      );
    }
  }

  /// The first is the address in the QR code; the others are other addresses
  /// of this computer, at the same port.
  final List<HttpServer> _servers;
  final _subscriptions = <StreamSubscription<HttpRequest>>[];
  final PairingStore pairing;
  final ArtifactSource source;
  final PreviewStatus Function()? previewStatus;
  final KernelBundleSource? kernel;

  /// The assets of a project that runs as bytecode.
  final AssetBundleSource? assets;

  /// Reloads an update through the phone's VM service, as the computer sees it.
  final Future<KernelReloadResult> Function(KernelReloadRequest)? reload;

  /// Told where the phone's VM service is, so the computer can collect the
  /// project's output.
  final Future<void> Function(KernelAttachRequest)? attach;

  /// Told what the project prints and which errors it hits on the phone.
  final void Function(ProjectLogBatch)? log;

  /// The text of the last failed compile, for the phone to show.
  final String? Function()? diagnostics;

  /// Compiles again from the computer's side: a fresh start of the project, or a
  /// full rebuild.
  final Future<PreviewStatus> Function(RestartMode)? restart;

  /// Reads and changes the project's Dart files, when the computer allows it.
  final PhoneEditor? editor;

  /// Opens a line of the project in the editor on this computer, when the
  /// phone taps it in an error.
  final EditorOpener? opener;

  /// What the project calls itself, for the runner to show it as that app.
  final Future<AppInfo> Function()? appInfo;

  /// Told the runner build a phone names in its User-Agent, from a request that
  /// carried a valid session. Only then: anyone on the network can send a header.
  final void Function(String build)? runnerSeen;

  /// Answers a phone that asks to connect without a QR code, once allowed.
  final Future<PairingTicket> Function({
    required String nonce,
    required String device,
    required String address,
  })?
  connect;

  /// Told each time a phone pairs, with its address, so it shows in the terminal.
  final void Function(String address)? paired;

  /// Told one line for each request, for `--verbose`. It never holds a token.
  final void Function(String line)? trace;
  int _active = 0;
  int _beforeToken = 0;
  final Map<String, int> _beforeTokenBy = {};

  /// A paired phone holds one place for its long wait and uses a few more for
  /// the files it fetches.
  static const _activeLimit = 8;
  static const _beforeTokenTotal = 16;
  static const _beforeTokenPerAddress = 3;
  int get port => _servers.first.port;

  static Future<SecureDevServer> bind({
    required SecurityContext context,
    ArtifactSource source = const NoArtifactSource(),
    KernelBundleSource? kernel,
    AssetBundleSource? assets,
    Future<KernelReloadResult> Function(KernelReloadRequest)? reload,
    Future<void> Function(KernelAttachRequest)? attach,
    required PairingStore pairing,
    InternetAddress? address,
    int port = 0,
    PreviewStatus Function()? previewStatus,
    void Function(ProjectLogBatch)? log,
    String? Function()? diagnostics,
    Future<PreviewStatus> Function(RestartMode)? restart,
    PhoneEditor? editor,
    EditorOpener? opener,
    Future<AppInfo> Function()? appInfo,
    void Function(String build)? runnerSeen,
    List<InternetAddress> also = const [],
    Future<PairingTicket> Function({
      required String nonce,
      required String device,
      required String address,
    })?
    connect,
    void Function(String address)? paired,
    void Function(String line)? trace,
  }) async {
    final bind = address ?? InternetAddress.loopbackIPv4;
    if (!isLocalEndpoint(Uri.parse('https://${bind.address}:1'))) {
      throw ArgumentError('Bind a specific local IPv4 interface');
    }
    final server = await HttpServer.bindSecure(bind, port, context, backlog: 8);
    server.idleTimeout = const Duration(seconds: 5);
    // The same server on other addresses of this computer, at the same port.
    final others = <HttpServer>[];
    try {
      for (final address in also) {
        if (address.address == bind.address) continue;
        if (!isLocalEndpoint(Uri.parse('https://${address.address}:1'))) {
          throw ArgumentError('Bind a specific local IPv4 interface');
        }
        others.add(
          await HttpServer.bindSecure(address, server.port, context, backlog: 8)
            ..idleTimeout = const Duration(seconds: 5),
        );
      }
    } catch (_) {
      await server.close(force: true);
      for (final other in others) {
        await other.close(force: true);
      }
      rethrow;
    }
    return SecureDevServer._(
      [server, ...others],
      pairing,
      source,
      previewStatus,
      kernel,
      reload,
      attach,
      assets,
      log,
      diagnostics,
      restart,
      editor,
      connect,
      paired,
      trace,
      opener,
      appInfo,
      runnerSeen,
    );
  }

  Future<void> _json(HttpRequest request, int status, Object body) async {
    final bytes = utf8.encode(jsonEncode(body));
    request.response.statusCode = status;
    request.response.headers.contentType = ContentType.json;
    request.response.contentLength = bytes.length;
    request.response.add(bytes);
    await request.response.close().timeout(const Duration(seconds: 2));
  }

  Future<List<int>> _body(HttpRequest request, int limit) {
    if (request.contentLength < 1 ||
        request.contentLength > limit ||
        request.headers.contentType?.mimeType != 'application/json') {
      throw const ServerException(413);
    }
    return readBounded(request, limit, deadline: const Duration(seconds: 5));
  }

  Future<void> _edit(HttpRequest request, String path) async {
    final editor = this.editor!;
    if (request.method == 'GET' && path == '/v1/edit/files') {
      await _json(request, 200, (await editor.list()).toJson());
      return;
    }
    if (request.method == 'POST' && path == '/v1/edit/read') {
      final bytes = await _body(request, 1024);
      final file = FileRef.decode(bytes);
      await _json(request, 200, (await editor.read(file.path)).toJson());
      return;
    }
    if (path != '/v1/edit/file') throw const ServerException(404);
    if (request.method == 'PUT') {
      final bytes = await _body(request, EditLimits.maxBodyBytes);
      final result = await editor.write(FileWrite.decode(bytes));
      await _json(request, 200, result.toJson());
      return;
    }
    throw const ServerException(404);
  }

  Future<void> _handle(HttpRequest request) async {
    final started = Stopwatch()..start();
    final line = trace;
    final from = request.connectionInfo?.remoteAddress.address ?? '?';
    try {
      await _handleRequest(request);
    } finally {
      if (line != null) {
        var status = 0;
        try {
          status = request.response.statusCode;
        } on Object {}
        final path = request.uri.path.replaceAllMapped(
          RegExp(r'[a-f0-9]{64}'),
          (m) => '${m[0]!.substring(0, 8)}…',
        );
        line(
          '${request.method} $path $status ${started.elapsedMilliseconds}ms '
          'in-flight=$_active from $from',
        );
      }
    }
  }

  Future<void> _handleRequest(HttpRequest request) async {
    request.response.headers.set('Cache-Control', 'no-store');
    request.response.persistentConnection = false;
    if (request.method == 'POST' && request.uri.path == '/v1/connect') {
      await _connect(request);
      return;
    }
    // Pairing and resuming need no token, so anyone on the network can start
    // one. They get places of their own, a few for each address, so a device
    // that holds them open cannot keep the paired phone out.
    final beforeToken =
        request.method == 'POST' &&
        (request.uri.path == '/v1/pair' || request.uri.path == '/v1/resume');
    final from = request.connectionInfo?.remoteAddress.address ?? '';
    if (beforeToken) {
      if (_beforeToken >= _beforeTokenTotal ||
          (_beforeTokenBy[from] ?? 0) >= _beforeTokenPerAddress) {
        await _reject(request, 503);
        return;
      }
      _beforeToken++;
      _beforeTokenBy[from] = (_beforeTokenBy[from] ?? 0) + 1;
    } else {
      if (_active >= _activeLimit) {
        await _reject(request, 503);
        return;
      }
      _active++;
    }
    try {
      await _route(request);
    } on ServerException catch (error) {
      await _reject(request, error.status);
    } on ContractException {
      await _reject(request, 400);
    } catch (error) {
      trace?.call('request failed: ${error.runtimeType}');
      await _reject(request, 500);
    } finally {
      if (beforeToken) {
        _beforeToken--;
        final left = (_beforeTokenBy[from] ?? 1) - 1;
        if (left <= 0) {
          _beforeTokenBy.remove(from);
        } else {
          _beforeTokenBy[from] = left;
        }
      } else {
        _active--;
      }
    }
  }

  /// A request to connect waits for a person, so it does not take one of the
  /// few places that ordinary requests share.
  Future<void> _connect(HttpRequest request) async {
    try {
      final handler = connect;
      if (handler == null) throw const ServerException(404);
      final bytes = await _body(request, 512);
      final asked = ConnectRequest.decode(bytes);
      final ticket = await handler(
        nonce: asked.nonce,
        device: asked.device,
        address: request.connectionInfo?.remoteAddress.address ?? '',
      );
      await _json(request, 200, ticket.toJson());
    } on ServerException catch (error) {
      await _reject(request, error.status);
    } on ContractException {
      await _reject(request, 400);
    } catch (_) {
      await _reject(request, 500);
    }
  }

  Future<void> _reject(HttpRequest request, int status) async {
    try {
      await _json(request, status, {'error': 'request_rejected'});
    } catch (_) {}
  }

  Future<void> _route(HttpRequest request) async {
    if (request.uri.hasQuery || request.uri.hasFragment)
      throw const ServerException(400);
    final path = request.uri.path;
    if (request.method == 'POST' && path == '/v1/pair') {
      if (request.contentLength > 1024 ||
          request.headers.contentType?.mimeType != 'application/json') {
        throw const ServerException(413);
      }
      final bytes = await readBounded(
        request,
        1024,
        deadline: const Duration(seconds: 3),
      );
      final response = pairing.redeem(
        PairRequest.decode(bytes),
        address: request.connectionInfo?.remoteAddress.address ?? '',
      );
      paired?.call(request.connectionInfo?.remoteAddress.address ?? 'unknown');
      await _json(request, 200, response.toJson());
      return;
    }
    if (request.method == 'POST' && path == '/v1/resume') {
      if (request.contentLength < 1 ||
          request.contentLength > 1024 ||
          request.headers.contentType?.mimeType != 'application/json') {
        throw const ServerException(413);
      }
      final bytes = await readBounded(
        request,
        1024,
        deadline: const Duration(seconds: 3),
      );
      final response = pairing.redeemResume(
        ResumeRequest.decode(bytes),
        address: request.connectionInfo?.remoteAddress.address ?? '',
      );
      await _json(request, 200, response.toJson());
      return;
    }
    final authorization = request.headers.value('authorization');
    pairing.authorize(authorization);
    final named = runnerSeen;
    if (named != null) {
      final build = runnerBuildOfAgent(request.headers.value('user-agent'));
      if (build != null) named(build);
    }
    if (request.method == 'POST' && path == '/v1/renew') {
      await _json(request, 200, pairing.renew(authorization).toJson());
      return;
    }
    if (request.method == 'POST' && path == '/v1/resume-grant') {
      await _json(request, 200, pairing.grantResume(authorization).toJson());
      return;
    }
    if (request.method == 'GET' &&
        path == '/v1/preview' &&
        previewStatus != null) {
      await _json(request, 200, previewStatus!().toJson());
      return;
    }
    if (log != null && request.method == 'POST' && path == '/v1/logs') {
      if (request.contentLength < 1 ||
          request.contentLength > ProjectLogBatch.maxBytes ||
          request.headers.contentType?.mimeType != 'application/json') {
        throw const ServerException(413);
      }
      final bytes = await readBounded(
        request,
        ProjectLogBatch.maxBytes,
        deadline: const Duration(seconds: 3),
      );
      log!(ProjectLogBatch.decode(bytes));
      await _json(request, 200, {'received': true});
      return;
    }
    final open = opener;
    if (open != null && request.method == 'POST' && path == '/v1/open') {
      pairing.authorize(authorization);
      final body = jsonDecode(utf8.decode(await _body(request, 1024)));
      final file = body is Map ? body['file'] : null;
      final line = body is Map ? body['line'] : null;
      final column = body is Map ? body['column'] : null;
      if (file is! String ||
          file.length > 512 ||
          (line != null && (line is! int || line < 1 || line > 1000000)) ||
          (column != null &&
              (column is! int || column < 1 || column > 10000))) {
        throw const ServerException(400);
      }
      try {
        final said = await open.open(
          file,
          line: line as int?,
          column: column as int?,
        );
        trace?.call('opened $file${line == null ? '' : ':$line'}');
        await _json(request, 200, {'opened': said});
      } on EditorOpenException catch (error) {
        throw ServerException(
          error.problem == EditorOpenProblem.tooSoon ? 429 : 404,
        );
      }
      return;
    }
    final aboutApp = appInfo;
    if (aboutApp != null && request.method == 'GET' && path == '/v1/app-info') {
      pairing.authorize(authorization);
      await _json(request, 200, (await aboutApp()).toJson());
      return;
    }
    if (diagnostics != null &&
        request.method == 'GET' &&
        path == '/v1/diagnostics') {
      await _json(request, 200, DiagnosticsText(diagnostics!() ?? '').toJson());
      return;
    }
    if (restart != null && request.method == 'POST' && path == '/v1/restart') {
      final bytes = await _body(request, 256);
      final status = await restart!(RestartRequest.decode(bytes).mode);
      await _json(request, 200, status.toJson());
      return;
    }
    if (editor != null && path.startsWith('/v1/edit/')) {
      await _edit(request, path);
      return;
    }
    const previewWait = '/v1/preview/wait/';
    if (request.method == 'GET' &&
        path.startsWith(previewWait) &&
        previewStatus != null) {
      final parts = path.substring(previewWait.length).split('/');
      if (parts.length != 2 ||
          !RegExp(r'^([a-f0-9]{64}|none)$').hasMatch(parts[0]) ||
          !{'0', '1'}.contains(parts[1])) {
        throw const ServerException(400);
      }
      final known = parts[0] == 'none' ? null : parts[0];
      final failed = parts[1] == '1';
      // The project is watched elsewhere; this only waits for its status to move.
      final until = DateTime.now().add(const Duration(seconds: 25));
      var status = previewStatus!();
      while ((status.digest == known && (status.error != null) == failed) &&
          DateTime.now().isBefore(until)) {
        await Future<void>.delayed(const Duration(milliseconds: 4));
        status = previewStatus!();
      }
      await _json(request, 200, status.toJson());
      return;
    }
    if (request.method == 'DELETE' && path == '/v1/session') {
      pairing.revoke(authorization);
      await _json(request, 200, {'revoked': true});
      return;
    }
    if (request.method == 'GET' && path == '/v1/manifest') {
      // A build that is running finishes first, so a save is never answered
      // with an error just because it took a moment.
      final manifest = await source.currentManifest().timeout(
        const Duration(seconds: 120),
      );
      if (manifest == null) throw const ServerException(404);
      if (!pairing.runtime.matches(manifest.runtime))
        throw const ServerException(409);
      pairing.authorize(authorization);
      await _json(request, 200, manifest.toJson());
      return;
    }
    final patches = source;
    if (patches is PatchSource &&
        request.method == 'POST' &&
        path == '/v1/patch') {
      pairing.authorize(authorization);
      if (request.contentLength < 1 ||
          request.contentLength > 2048 ||
          request.headers.contentType?.mimeType != 'application/json') {
        throw const ServerException(413);
      }
      final body = jsonDecode(
        utf8.decode(
          await readBounded(
            request,
            2048,
            deadline: const Duration(seconds: 3),
          ),
        ),
      );
      final base = body is Map ? body['base'] : null;
      final root = body is Map ? body['root'] : null;
      final features = body is Map ? body['features'] : null;
      if (base is! String ||
          root is! String ||
          !RegExp(r'^[a-f0-9]{64}$').hasMatch(base) ||
          !RegExp(r'^[a-f0-9]{64}$').hasMatch(root) ||
          features is! List ||
          features.length > PatchFeature.all.length ||
          features.any((f) => f is! String || !PatchFeature.all.contains(f))) {
        throw const ServerException(400);
      }
      final verdict = await patches
          .patchVerdict(base, root, features.cast<String>().toSet())
          .timeout(const Duration(seconds: 15));
      await _json(request, 200, verdict.toJson());
      return;
    }
    const patchModule = '/v1/patches/';
    if (patches is PatchSource &&
        request.method == 'GET' &&
        path.startsWith(patchModule)) {
      pairing.authorize(authorization);
      final digest = path.substring(patchModule.length);
      if (!RegExp(r'^[a-f0-9]{64}$').hasMatch(digest)) {
        throw const ServerException(400);
      }
      final List<int> bytes;
      try {
        bytes = await readBounded(
          patches.readPatch(digest),
          ProtocolLimits.maxBytecodeArtifactBytes,
        );
      } on StateError {
        throw const ServerException(404);
      }
      request.response.headers.contentType = ContentType.binary;
      request.response.contentLength = bytes.length;
      request.response.add(bytes);
      await request.response.close().timeout(const Duration(seconds: 5));
      return;
    }
    if (assets != null && request.method == 'GET' && path == '/v1/assets') {
      final manifest = await assets!.currentAssets();
      if (manifest == null) throw const ServerException(404);
      await _json(request, 200, manifest.toJson());
      return;
    }
    const assetPrefix = '/v1/assets/files/';
    if (assets != null &&
        request.method == 'GET' &&
        path.startsWith(assetPrefix)) {
      await _sendAsset(request, path.substring(assetPrefix.length));
      return;
    }
    if (kernel != null && request.method == 'GET' && path == '/v1/bundle') {
      final manifest = await kernel!.currentManifest();
      if (manifest == null) throw const ServerException(404);
      if (!pairing.runtime.matches(manifest.runtime)) {
        throw const ServerException(409);
      }
      await _json(request, 200, manifest.toJson());
      return;
    }
    if (kernel != null && request.method == 'GET' && path == '/v1/updates') {
      final list = await kernel!.updates();
      if (list == null) throw const ServerException(404);
      await _json(request, 200, list.toJson());
      return;
    }
    if (kernel != null && request.method == 'POST' && path == '/v1/rebase') {
      // Compiling again takes a moment; the runner polls for the new bundle.
      unawaited(kernel!.rebase().catchError((Object _) {}));
      await _json(request, 200, {'accepted': true});
      return;
    }
    if (kernel != null &&
        reload != null &&
        request.method == 'POST' &&
        path == '/v1/reload') {
      if (request.contentLength < 1 ||
          request.contentLength > 2048 ||
          request.headers.contentType?.mimeType != 'application/json') {
        throw const ServerException(413);
      }
      final bytes = await readBounded(
        request,
        2048,
        deadline: const Duration(seconds: 3),
      );
      final result = await reload!(
        KernelReloadRequest.decode(bytes),
      ).timeout(const Duration(seconds: 25));
      await _json(request, 200, result.toJson());
      return;
    }
    if (kernel != null &&
        attach != null &&
        request.method == 'POST' &&
        path == '/v1/attach') {
      if (request.contentLength < 1 ||
          request.contentLength > 1024 ||
          request.headers.contentType?.mimeType != 'application/json') {
        throw const ServerException(413);
      }
      final bytes = await readBounded(
        request,
        1024,
        deadline: const Duration(seconds: 3),
      );
      await attach!(KernelAttachRequest.decode(bytes));
      await _json(request, 200, {'attached': true});
      return;
    }
    const waitPrefix = '/v1/updates/wait/';
    if (kernel != null &&
        request.method == 'GET' &&
        path.startsWith(waitPrefix)) {
      final parts = path.substring(waitPrefix.length).split('/');
      final after = parts.length == 4 ? int.tryParse(parts[1]) : null;
      final epoch = parts.length == 4 ? int.tryParse(parts[3]) : null;
      if (parts.length != 4 ||
          epoch == null ||
          epoch < 0 ||
          epoch > 1 << 30 ||
          !RegExp(r'^[a-f0-9]{64}$').hasMatch(parts[0]) ||
          after == null ||
          after < 0 ||
          after > 1 << 30 ||
          !{'0', '1'}.contains(parts[2])) {
        throw const ServerException(400);
      }
      final list = await kernel!.waitForUpdates(
        base: parts[0],
        after: after,
        failed: parts[2] == '1',
        epoch: epoch,
        timeout: const Duration(seconds: 25),
      );
      if (list == null) throw const ServerException(404);
      await _json(request, 200, list.toJson());
      return;
    }
    const updatePrefix = '/v1/updates/';
    if (kernel != null &&
        request.method == 'GET' &&
        path.startsWith(updatePrefix)) {
      await _sendUpdate(request, path.substring(updatePrefix.length));
      return;
    }
    const filePrefix = '/v1/bundle/files/';
    if (kernel != null &&
        request.method == 'GET' &&
        path.startsWith(filePrefix)) {
      await _sendBundleFile(request, path.substring(filePrefix.length));
      return;
    }
    const prefix = '/v1/artifacts/';
    if (request.method == 'GET' && path.startsWith(prefix)) {
      final digest = path.substring(prefix.length);
      if (!RegExp(r'^[a-f0-9]{64}$').hasMatch(digest))
        throw const ServerException(400);
      // A build that is running finishes first, so a save is never answered
      // with an error just because it took a moment.
      final manifest =
          await (source is PublishedArtifactSource
                  ? (source as PublishedArtifactSource).publishedManifest()
                  : source.currentManifest())
              .timeout(const Duration(seconds: 15));
      if (manifest == null || digest != manifest.digest)
        throw const ServerException(404);
      final bytes = await readBounded(source.read(digest), manifest.size);
      if (bytes.length != manifest.size) throw const ServerException(409);
      pairing.authorize(authorization);
      request.response.headers.contentType = ContentType.binary;
      List<int> body = bytes;
      final accepts = request.headers.value('accept-encoding') ?? '';
      if (bytes.length >= _compressAbove && accepts.contains('gzip')) {
        body = _compressed(digest, bytes);
        request.response.headers.set('Content-Encoding', 'gzip');
      }
      request.response.contentLength = body.length;
      request.response.add(body);
      await request.response.close().timeout(const Duration(seconds: 5));
      return;
    }
    throw const ServerException(404);
  }

  static const _compressAbove = 64 * 1024;
  String? _compressedDigest;
  List<int> _compressedBytes = const [];

  /// Bytecode shrinks to a third or less, and the same module is often sent
  /// again, so the last one is kept.
  List<int> _compressed(String digest, List<int> bytes) {
    if (_compressedDigest != digest) {
      _compressedBytes = GZipCodec(level: 1).encode(bytes);
      _compressedDigest = digest;
    }
    return _compressedBytes;
  }

  Future<void> _sendUpdate(HttpRequest request, String digest) async {
    if (!RegExp(r'^[a-f0-9]{64}$').hasMatch(digest)) {
      throw const ServerException(400);
    }
    final list = await kernel!.updates();
    final matches = list?.updates.where((update) => update.digest == digest);
    if (matches == null || matches.isEmpty) throw const ServerException(404);
    final size = matches.first.size;
    var sent = 0;
    Stream<List<int>> bounded() async* {
      await for (final chunk in kernel!.openUpdate(digest)) {
        sent += chunk.length;
        if (sent > size) throw StateError('Update grew while sending');
        yield chunk;
      }
      if (sent != size) throw StateError('Update shrank while sending');
    }

    request.response.headers.contentType = ContentType.binary;
    request.response.contentLength = size;
    await request.response.addStream(bounded());
    await request.response.close().timeout(const Duration(seconds: 30));
  }

  /// Streams one asset of the current bundle. Like a bundle file, it is cut off
  /// if it does not have the size the manifest gave.
  Future<void> _sendAsset(HttpRequest request, String digest) async {
    if (!RegExp(r'^[a-f0-9]{64}$').hasMatch(digest)) {
      throw const ServerException(400);
    }
    final manifest = await assets!.currentAssets();
    final file = manifest?.file(digest);
    if (manifest == null || file == null) throw const ServerException(404);
    var sent = 0;
    Stream<List<int>> bounded() async* {
      await for (final chunk in assets!.openAsset(digest)) {
        sent += chunk.length;
        if (sent > file.size) throw StateError('Asset grew while sending');
        yield chunk;
      }
      if (sent != file.size) throw StateError('Asset shrank while sending');
    }

    request.response.headers.contentType = ContentType.binary;
    request.response.contentLength = file.size;
    await request.response.addStream(bounded());
    await request.response.close().timeout(const Duration(seconds: 30));
  }

  /// Streams one file of the current bundle. The size comes from the manifest,
  /// so a file that changes on disk mid-transfer is cut off, not mixed in.
  Future<void> _sendBundleFile(HttpRequest request, String digest) async {
    if (!RegExp(r'^[a-f0-9]{64}$').hasMatch(digest)) {
      throw const ServerException(400);
    }
    final manifest = await kernel!.currentManifest();
    final file = manifest?.file(digest);
    if (manifest == null || file == null) throw const ServerException(404);
    var sent = 0;
    Stream<List<int>> bounded() async* {
      await for (final chunk
          in kernel!
              .openFile(digest)
              .timeout(
                const Duration(seconds: 30),
                onTimeout: (sink) =>
                    sink.addError(TimeoutException('Stalled read')),
              )) {
        sent += chunk.length;
        if (sent > file.size) throw StateError('File grew while sending');
        yield chunk;
      }
      if (sent != file.size) throw StateError('File shrank while sending');
    }

    request.response.headers.contentType = ContentType.binary;
    request.response.contentLength = file.size;
    await request.response.addStream(bounded());
    await request.response.close().timeout(const Duration(seconds: 30));
  }

  /// Stops serving and ends every pairing and session, unless [keepPairing]
  /// hands them to the server that starts next in this process.
  Future<void> close({bool keepPairing = false}) async {
    if (!keepPairing) pairing.clear();
    for (final server in _servers) {
      await server.close(force: true);
    }
    for (final subscription in _subscriptions) {
      await subscription.cancel();
    }
  }
}
