import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show AssetBundle, rootBundle;
import 'package:flutter/widgets.dart' show WidgetsBinding;
import 'package:path_provider/path_provider.dart';
import 'package:zapbird_flutter_adapter/zapbird_flutter_adapter.dart';
import 'package:zapbird_protocol/zapbird_protocol.dart';
import 'package:zapbird_runtime/zapbird_runtime.dart';
import 'package:zapbird_transport/zapbird_transport.dart';

import '../bytecode/bytecode_environment.dart';
import '../bytecode/project_assets.dart';
import '../bytecode/project_error.dart';
import '../bytecode/project_log.dart';
import '../bytecode/tree_reassembler.dart';
import '../history/app_info_store.dart';
import '../history/recent_project_history.dart';
import '../history/recent_project_store.dart';
import '../kernel/kernel_attach.dart';
import '../kernel/kernel_bundle_store.dart';
import '../kernel/kernel_environment.dart';
import '../kernel/kernel_host.dart';
import '../kernel/kernel_hot_reloader.dart';
import '../kernel/kernel_updater.dart';
import '../kernel/plugin_check.dart';
import '../kernel/session_keeper.dart';
import '../kernel/version_check.dart';
import '../settings/runner_settings.dart';
import 'preview_operations.dart';

/// Says which runner build is here and which one the computer prepared for, and
/// what to do about it.
String runnerMismatchMessage({String? ours, String? theirs}) {
  String short(String? value) =>
      value == null || value.length < 12 ? 'unknown' : value.substring(0, 12);
  return 'This runner (build ${short(ours)}) is not the one your computer is '
      'set up for (build ${short(theirs)}).\n'
      'Install the runner that matches, or on your computer run '
      '"zapbird versions" and "zapbird sdk list" to find the SDK made for '
      'build ${short(ours)}, then "zapbird sdk install <archive>" and start again.';
}

class PreviewController extends ChangeNotifier {
  PreviewController({
    KernelHost? kernelHost,
    KernelEnvironment? environment,
    BytecodeEnvironment? bytecode,
    bool? kernelAllowed,
    KernelBundleStore? kernelStore,
    HotReloader? hotReloader,
    RecentProjectStore? recentStore,
    RunnerLink Function(PairingTicket, RuntimeDescriptor)? connectionFactory,
    PatchTarget? patchTarget,
    Future<void> Function()? reassemble,
    ProjectLog? log,
    RunnerSettings? settings,
  }) : log = log ?? ProjectLog.shared,
       settings = settings ?? RunnerSettings(),
       _kernelHost = kernelHost,
       _environment = environment ?? KernelEnvironment.current(),
       _bytecode = bytecode ?? const BytecodeEnvironment.unavailable(),
       _kernelAllowed = kernelAllowed ?? !kReleaseMode,
       _kernelStore = kernelStore,
       _hotReloader = hotReloader,
       _connectionFactory =
           connectionFactory ??
           ((ticket, expected) =>
               RunnerConnection(ticket, expected, runnerBuild: bytecode?.host)),
       _patchTarget = patchTarget ?? bytecode?.patchTarget,
       _reassemble =
           reassemble ?? (() => reassembleTree(WidgetsBinding.instance)),
       _history = RecentProjectHistory(recentStore ?? RecentProjectStore()) {
    _history.addListener(_historyChanged);
  }

  /// What the project prints, and the errors it hits.
  final ProjectLog log;
  final KernelEnvironment _environment;
  final BytecodeEnvironment _bytecode;

  /// The kernel runtime needs the debug engine, which a release build lacks.
  final bool _kernelAllowed;
  final RecentProjectHistory _history;
  final _operations = PreviewOperations();
  final RunnerLink Function(PairingTicket, RuntimeDescriptor)
  _connectionFactory;
  bool get changingProject => _operations.changing;

  /// Replaces method bodies in the running project. Only a runner built with the
  /// custom engine has one; without it every save loads the project again.
  final PatchTarget? _patchTarget;
  final Future<void> Function() _reassemble;
  PatchCoordinator? _patcher;
  PreviewSession? _patcherSession;
  bool get canOpen => connected && hasPreview && !busy;
  void _changed() {
    if (!_disposed) notifyListeners();
  }

  void _historyChanged() {
    if (!_disposed) notifyListeners();
  }

  Future<void> loadRecentProjects() async {
    await _history.load();
    // The names and icons arrive when they are read; the list does not wait.
    unawaited(_loadAppInfos());
  }

  Future<void> _loadAppInfos() async {
    final saved = await _infoStore.load();
    if (_disposed) return;
    // What a project said this session is newer than what was kept.
    for (final entry in saved.entries) {
      _appInfos.putIfAbsent(entry.key, () => entry.value);
    }
    notifyListeners();
  }

  final _infoStore = AppInfoStore();
  final _appInfos = <String, AppInfo>{};

  /// What [project] calls itself: its app name, bundle id and icon, when its
  /// computer has said. Null for a project that has not.
  AppInfo? infoFor(String project) => _appInfos[project];

  /// Asks the computer what the project is called, and keeps the answer. A
  /// computer that does not know leaves the project shown by its folder name.
  Future<void> _learnAppInfo(Object connection, String project) async {
    if (connection is! AppInfoLink) return;
    try {
      final info = await connection.fetchAppInfo();
      if (_disposed) return;
      _appInfos.remove(project);
      _appInfos[project] = info;
      while (_appInfos.length > AppInfoStore.limit) {
        _appInfos.remove(_appInfos.keys.first);
      }
      notifyListeners();
      unawaited(_infoStore.save(Map.of(_appInfos)));
    } on Object {
      // The project is shown by its name instead.
    }
  }

  String? get historyError => _history.error;
  final HotReloader? _hotReloader;
  VmHotReloader? _localReloader;
  KernelUpdater? _kernelUpdater;
  KernelHost? _kernelHost;
  KernelBundleStore? _kernelStore;
  bool _kernel = false;
  bool _kernelShown = false;
  bool _kernelRunning = false;

  /// The project is a compiled Flutter app that runs in its own engine.
  bool get isKernel => _kernel;
  RuntimeBackend _backend = WidgetBackend();
  bool _allowApplications = false;

  /// Whether the person turned on Trusted Flutter apps. It is remembered.
  bool get allowApplications => _allowApplications;
  set allowApplications(bool value) {
    _allowApplications = value;
    unawaited(settings.setTrustedApps(value));
    notifyListeners();
  }

  /// What is kept between launches.
  final RunnerSettings settings;

  /// Reads what was kept. Call it once when the runner starts.
  Future<void> loadSettings() async {
    await settings.load();
    if (_disposed) return;
    _allowApplications = settings.trustedApps;
    notifyListeners();
  }

  String? projectName;
  Uri? endpoint;
  List<String> get recentProjects => _history.projects;
  RunnerLink? _connection;
  RunnerLink? _pendingConnection;
  PreviewSession? _session;
  bool _disposed = false;
  bool get _running => _operations.running;
  bool _active = true;
  String? _digest;

  /// The artifact that last failed to start. It is not tried again until the
  /// computer has a different one, or the user asks.
  String? _failedDigest;
  bool _busy = false;
  bool get busy => _busy || changingProject;
  set busy(bool value) => _busy = value;
  String status = 'Scan your computer’s QR to begin';
  String? diagnostic;
  String _stage = 'connect';
  PreviewNode? get root => switch (_session) {
    WidgetPreviewSession(:final root) => root,
    _ => null,
  };
  ApplicationSession? get application =>
      _session is ApplicationSession ? _session as ApplicationSession : null;
  bool get hasPreview => _session != null;

  /// The project runs as bytecode inside this runner. Its entry is a widget
  /// when it can be shown here, or says the project started the app itself.
  BytecodeSession? get bytecode =>
      _session is BytecodeSession ? _session as BytecodeSession : null;

  /// The running project's assets, served to it through this bundle.
  AssetBundle? get projectBundle => _bundle;
  ProjectAssets? _assets;
  ProjectAssetBundle? _bundle;

  void _useAssets(ProjectAssets? assets) {
    if (identical(assets, _assets)) return;
    ProjectAssetOverlay.replace(assets);
    _assets = assets;
    _bundle = assets == null ? null : ProjectAssetBundle(assets, rootBundle);
  }

  String get runtimeLabel => _kernel
      ? 'Full Flutter app'
      : _backend is BytecodeBackend
      ? 'Bytecode app'
      : _backend is ApplicationBackend
      ? 'Flutter application'
      : 'Bounded preview';
  bool get connected => _connection != null && !_connection!.isClosed;

  Future<void> _run(
    Future<void> Function() operation, {
    bool silent = false,
    bool change = false,
  }) => _operations.run(() async {
    final previousStatus = status;
    final previousDiagnostic = diagnostic;
    final previousSession = _session;
    final wasConnected = connected;
    busy = !silent;
    diagnostic = null;
    if (!silent) notifyListeners();
    try {
      await operation();
    } catch (error) {
      if (_disposed) return;
      diagnostic = '${_stage}_${error.runtimeType}';
      // The computer's terminal shows why, once the connection is back.
      log.print(
        'Zapbird runner: $_stage failed: '
        '${error is TransportException ? error.code : error.runtimeType}',
      );
      status = switch (error) {
        BytecodeUnavailable() => BytecodeUnavailable.message,
        BytecodeRestartRequired() => BytecodeRestartRequired.message,
        _ when _backend is BytecodeBackend && _stage == 'execute' =>
          'Could not start the project: ${_brief(error)}',
        VerificationException(
          code: VerificationError.incompatibleHost,
          :final ours,
          :final theirs,
        ) =>
          _tell(runnerMismatchMessage(ours: ours, theirs: theirs)),
        KernelVersionException(:final message) => message,
        NativePluginException(:final message) => message,
        TransportException(code: 'trusted_apps_disabled') =>
          'Enable Trusted Flutter apps in Settings before opening this project.',
        TransportException(code: 'incompatible_runtime') =>
          'This project needs a compatible Zapbird runner.',
        TransportException(code: 'expired_ticket') =>
          'Pairing QR expired. Scan a fresh QR from your computer.',
        TransportException(code: 'close_failed') =>
          'Could not close the previous preview. Retry disconnecting before opening another project.',
        TransportException(code: 'session_expired' || 'http_401') =>
          'Session ended. Scan a fresh QR from your computer.',
        TransportException() => 'Connection: ${error.code}',
        _ when !connected =>
          'Connection lost. Reconnecting by itself. If this stays, check that zapbird is still running.',
        _ => 'Preview unavailable. Check the local server.',
      };
    } finally {
      final wasBusy = busy;
      busy = false;
      if (!_disposed &&
          (wasBusy ||
              previousStatus != status ||
              previousDiagnostic != diagnostic ||
              previousSession != _session ||
              wasConnected != connected)) {
        notifyListeners();
      }
    }
  }, change: change);

  Future<bool> connect(PairingTicket ticket) => _operations.change(() async {
    var opened = false;
    await _run(() async {
      _stage = 'connect';
      final kernel = ticket.runtime.matches(kernelProfile);
      final application = ticket.runtime.matches(applicationProfile);
      final bytecode = ticket.runtime.matches(bytecodeProfile);
      if (!kernel &&
          !application &&
          !bytecode &&
          !ticket.runtime.matches(widgetProfile))
        throw const TransportException('incompatible_runtime');
      if (kernel && !_kernelAllowed) {
        throw const KernelVersionException(
          'This Zapbird build runs bytecode projects, not kernel ones. '
          'Start the project with zapbird start --runtime bytecode.',
        );
      }
      if ((kernel || application || bytecode) && !allowApplications)
        throw const TransportException('trusted_apps_disabled');
      final RuntimeBackend backend = bytecode
          ? _bytecode.backend()
          : application
          ? ApplicationBackend()
          : WidgetBackend();
      if (backend case BytecodeBackend(:final budget) when budget.exhausted) {
        throw const BytecodeRestartRequired();
      }
      _stage = 'tls';
      final connection = _connectionFactory(
        ticket,
        kernel ? kernelProfile : backend.descriptor,
      );
      _pendingConnection = connection;
      try {
        await _closeCurrent();
        if (_disposed) return;
        _kernel = kernel;
        _backend = backend;
        _stage = 'pair';
        status = 'Opening ${ticket.project}…';
        notifyListeners();
        await connection.pair();
        if (_disposed) return;
        _connection = connection;
        log.clear();
        if (!kernel) log.sink = connection.sendLogs;
        projectName = ticket.project;
        endpoint = ticket.endpoint;
        try {
          await connection.enableResume();
        } on Object {}
        if (_disposed) return;
        await _refresh();
        if (_disposed) return;
        await _history.remember(ticket.project);
        unawaited(_learnAppInfo(connection, ticket.project));
        if (!kernel) unawaited(_probeEditing(connection));
        if (!kernel) {
          unawaited(_watchUpdates(connection));
        }
        opened = true;
      } finally {
        _pendingConnection = null;
        if (!opened) {
          connection.close();
          if (!_disposed) await _closeCurrent();
        }
      }
    }, change: true);
    return opened && !_disposed;
  }, _changed);

  /// Also tells the computer, so the reason shows in its terminal.
  String _tell(String message) {
    log.print(message);
    return message;
  }

  /// The start of an error's text, for a status line.
  String _brief(Object error) {
    final text = error.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
    return text.length > 200 ? '${text.substring(0, 200)}…' : text;
  }

  Future<void> _closeCurrent() async {
    _editable = false;
    log.sink = null;
    log.clear();
    _keeper?.cancel();
    _keeper = null;
    _watchingConnection = null;
    _lost = false;
    final connection = _connection;
    final session = _session;
    _connection = null;
    _session = null;
    _loadedAt = null;
    _digest = null;
    _failedDigest = null;
    _useAssets(null);
    projectName = null;
    endpoint = null;
    _kernelUpdater = null;
    final reloader = _localReloader;
    _localReloader = null;
    try {
      await reloader?.close();
    } on Object {}
    final host = _kernelHost;
    host?.onRestart = null;
    host?.onClosed = null;
    if (connection != null) {
      try {
        await connection.disconnect().timeout(const Duration(seconds: 2));
      } on Object {
      } finally {
        connection.close();
      }
    }
    try {
      if (session is! _KernelSession) await session?.dispose();
      if (host != null && (_kernelRunning || _kernel)) await host.close();
    } catch (_) {
      throw const TransportException('close_failed');
    }
    _kernelRunning = false;
    _kernelShown = false;
    _kernel = false;
    _backend = WidgetBackend();
  }

  /// Lets go of the computer but keeps the project that is running. The module,
  /// its assets and its keys stay in memory, so the app keeps working and keeps
  /// its state, until the runner is closed or the project is closed.
  Future<void> _dropConnection() async {
    _editable = false;
    log.sink = null;
    _keeper?.cancel();
    _keeper = null;
    _watchingConnection = null;
    final connection = _connection;
    _connection = null;
    if (connection == null) return;
    try {
      await connection.disconnect().timeout(const Duration(seconds: 2));
    } on Object {
      // The computer may already be gone.
    } finally {
      connection.close();
    }
  }

  /// A bytecode project is still running although the computer is not there:
  /// the user left, or the session cannot be rejoined. A dropped connection
  /// that is being rejoined is not offline.
  bool get offline => bytecode != null && (_connection == null || _lost);
  bool _lost = false;

  bool get canOpenOffline => offline && !busy;

  /// When the build that is running was loaded.
  DateTime? get lastBuildAt => _loadedAt;
  DateTime? _loadedAt;

  /// Disconnects from the computer and leaves the project running.
  Future<void> goOffline() async {
    await _operations.change(() async {
      var done = false;
      await _run(() async {
        _stage = 'disconnect';
        if (bytecode == null) {
          await _closeCurrent();
          status = 'Disconnected';
        } else {
          await _dropConnection();
          status = 'Offline · the project keeps running';
        }
        done = true;
      }, change: true);
      return done;
    }, _changed);
  }

  Future<void> clearRecentProjects() => _history.clear();

  void setActive(bool active) {
    _active = active;
    if (active && connected) unawaited(checkUpdates());
  }

  /// Waits on the computer for a change, so a save arrives as soon as it is
  /// compiled and an idle project costs one request every half minute.
  Future<void> _watchUpdates(RunnerLink connection) async {
    var failed = false;
    while (!_disposed && identical(_connection, connection)) {
      if (!_active || _running) {
        await Future<void>.delayed(const Duration(milliseconds: 250));
        continue;
      }
      try {
        // A session lasts minutes, so it is renewed, or rejoined after a drop.
        // This runs for a closed connection too: that is how it comes back.
        final wasClosed = connection.isClosed;
        final alive = await (_keeper ??= SessionKeeper(
          _ConnectionLink(connection),
          // The QR stays good for a day, so a laptop that slept comes back.
          giveUpAfter: const Duration(hours: 12),
          onStatus: (message) {
            if (!_owns(connection)) return;
            status = message;
            notifyListeners();
          },
        )).keepAlive();
        if (_disposed || !identical(_connection, connection)) return;
        if (!alive) {
          _lost = true;
          status = 'Session ended. Scan a fresh QR to reconnect.';
          notifyListeners();
          return;
        }
        if (_lost || wasClosed) {
          _lost = false;
          notifyListeners();
        }
        // Back after a drop: show the current build instead of the error.
        if (wasClosed && _active && !_running && connected) {
          await checkUpdates();
        }
        final seen = await connection.waitForPreview(
          digest: _digest,
          failed: failed,
        );
        failed = seen.error != null;
        if (_disposed || !identical(_connection, connection)) return;
        if (_active && !_running && connected) await checkUpdates(known: seen);
      } on Object {
        // A lost connection is rejoined at the top of the loop.
        await Future<void>.delayed(const Duration(milliseconds: 500));
        if (_disposed || !identical(_connection, connection)) return;
        if (_active && !_running && connected) await checkUpdates();
      }
    }
  }

  /// Looks for a new build. [known] is a status the computer has just reported,
  /// which saves asking for it again.
  Future<void> checkUpdates({PreviewStatus? known}) => _run(() async {
    _stage = 'updates';
    if (_backend case BytecodeBackend(:final budget) when budget.exhausted) {
      status = BytecodeRestartRequired.message;
      return;
    }
    if (_kernel) {
      await _checkKernelUpdates();
      return;
    }
    final update = known ?? await _connection!.previewStatus();
    if (_disposed) return;
    if (update.error != null) {
      status =
          'Build failed. Fix the error and save. Keeping the last working preview.';
      await _showBuildError();
      return;
    }
    if (log.latestError?.kind == ProjectErrorKind.build) log.dismiss();
    if (update.digest != null &&
        update.digest != _digest &&
        update.digest != _failedDigest) {
      // A save is applied quietly; the screen just changes.
      await _refresh();
    } else if (_digest != null) {
      status = 'Verified preview · ${_digest!.substring(0, 12)} · Auto updates';
    }
  }, silent: true);

  Future<void> _showBuildError() async {
    try {
      final text = await _connection!.fetchDiagnostics();
      if (!_disposed && text.trim().isNotEmpty) log.buildFailed(text);
    } on Object {
      return;
    }
  }

  /// Takes the latest code from the computer, if there is some.
  Future<void> hotReload() => _run(() async {
    _stage = 'reload';
    if (_connection == null) {
      status = 'Offline · reconnect to reload';
      return;
    }
    if (_kernel) {
      await _checkKernelUpdates();
      return;
    }
    final update = await _connection!.previewStatus();
    if (_disposed) return;
    if (update.error != null) {
      status = 'Build failed. Fix the error and save.';
      await _showBuildError();
      return;
    }
    if (update.digest != null && update.digest != _digest) {
      _failedDigest = null;
      await _refresh();
      status = 'Hot reload · the new code is running';
    } else {
      status = 'Hot reload · already up to date';
    }
  });

  /// Starts the project again from its first screen, as `r` does in `flutter run`.
  Future<void> hotRestart() => _run(() async {
    _stage = 'restart';
    if (_connection == null) {
      status = 'Offline · reconnect to restart';
      return;
    }
    if (_kernel) {
      await _refreshKernel(force: true);
      return;
    }
    _failedDigest = null;
    final update = await _connection!.restart(RestartMode.restart);
    if (_disposed) return;
    if (update.error != null) {
      status = 'Build failed. Fix the error and save.';
      await _showBuildError();
      return;
    }
    await _refresh();
    status = 'Hot restart · started from the first screen';
  });

  /// Rebuilds code and assets. Interpreter modules remain until app termination.
  Future<void> fullRestart() => _run(() async {
    _stage = 'full restart';
    if (_backend case BytecodeBackend(:final budget) when budget.exhausted) {
      throw const BytecodeRestartRequired();
    }
    if (_connection == null) {
      status = 'Offline · reconnect to restart';
      return;
    }
    if (_kernel) {
      await _refreshKernel(force: true);
      return;
    }
    _failedDigest = null;
    log.clear();
    final update = await _connection!.restart(RestartMode.full);
    if (_disposed) return;
    if (update.error != null) {
      status = 'Build failed. Fix the error and save.';
      await _showBuildError();
      return;
    }

    await _refresh(reloadAssets: true);
    status = 'Full restart · rebuilt code and assets';
  });

  Future<void> refresh() {
    if (!_kernel) return hotRestart();
    return _run(() {
      _failedDigest = null;
      return _refresh();
    });
  }

  bool _editable = false;

  /// The computer allows this phone to change the project's Dart files.
  bool get editable => _editable;

  Future<FileListing?> listFiles() async => _connection?.listFiles();

  /// The computer can open a line of the project in its editor.
  bool get canOpenOnComputer => connected && _connection is EditorLink;

  /// Opens [frame] in the editor on the computer and says what happened.
  Future<String> openOnComputer(StackLine frame) async {
    final link = _connection;
    final file = frame.file;
    if (link is! EditorLink || file == null || !connected) {
      return 'Connect to your computer to open it there.';
    }
    try {
      return await (link as EditorLink).openInEditor(
        file,
        line: frame.line,
        column: frame.column,
      );
    } on TransportException catch (error) {
      return switch (error.code) {
        'http_404' => 'That file is not in the project on your computer.',
        'http_429' => 'Wait a moment and tap again.',
        _ => 'Could not open it on your computer (${error.code}).',
      };
    } on Object {
      return 'Could not reach your computer.';
    }
  }

  Future<FileContent> readFile(String path) => _connection!.readFile(path);

  Future<WriteResult> writeFile(FileWrite write) {
    return _connection!.writeFile(write);
  }

  Future<void> _probeEditing(RunnerLink connection) async {
    try {
      final listing = await connection.listFiles();
      if (_disposed || !identical(_connection, connection)) return;
      _editable = listing != null;
      notifyListeners();
    } on Object {
      return;
    }
  }

  Future<void> _refresh({bool reloadAssets = false}) async {
    if (_kernel) return _refreshKernel();
    final timer = Stopwatch()..start();
    if (await _patchInPlace(timer)) return;
    _stage = 'download';
    final download = await _connection!.fetch();
    final downloaded = timer.elapsedMilliseconds;
    _stage = 'verify';
    final backend = _backend;
    log.dismiss();
    final PreviewSession next;
    final VerifiedArtifact verified;
    final previousAssets = _assets;
    try {
      verified =
          (backend is BytecodeBackend
                  ? backend.verifier
                  : ArtifactVerifier(
                      runtime: backend.descriptor,
                      capabilities: backend.capabilities,
                    ))
              .verify(download.manifest, download.bytes);
      final assets = await _downloadAssets(
        download.manifest,
        force: reloadAssets,
      );
      _stage = 'execute';
      // The project reads its assets as it starts, so they are in place first.
      _useAssets(assets);
      if (assets != null && !identical(assets, previousAssets)) {
        await ProjectAssetOverlay.loadFonts(assets);
      }
      next = await _backend.load(verified);
    } on Object {
      _useAssets(previousAssets);
      _failedDigest = download.manifest.digest;
      rethrow;
    }
    _failedDigest = null;
    if (_disposed) {
      await next.dispose();
      return;
    }
    final previous = _session;
    _session = next;
    _loadedAt = DateTime.now();
    _digest = verified.manifest.digest;
    status =
        'Verified preview · ${_digest!.substring(0, 12)} · Auto updates'
        ' · ${timer.elapsedMilliseconds} ms (download $downloaded)';
    if (backend is BytecodeBackend && backend.shouldRestart) {
      status +=
          ' · ${backend.modulesLoaded} saves this run, close and reopen the runner to free memory';
    }
    await previous?.dispose();
  }

  /// Applies a save to the running project when the computer says it can be.
  /// Returns false when the project has to be loaded again, which is what
  /// happens on every error before anything changed. The preview that is
  /// running stays whatever happens here.
  Future<bool> _patchInPlace(Stopwatch timer) async {
    final target = _patchTarget;
    final link = _connection;
    final backend = _backend;
    final session = _session;
    final running = _digest;
    if (target == null ||
        link is! PatchLink ||
        backend is! BytecodeBackend ||
        session is! BytecodeSession ||
        running == null) {
      return false;
    }
    if (!identical(_patcherSession, session)) {
      // A project that was loaded afresh is a new base.
      _patcher = PatchCoordinator(
        target: target,
        digest: running,
        reassemble: _reassemble,
      );
      _patcherSession = session;
    }
    final coordinator = _patcher!;
    _stage = 'patch';
    final PatchVerdict verdict;
    final Uint8List module;
    final String target_;
    try {
      verdict = await (link as PatchLink).patchVerdict(
        coordinator.digest,
        coordinator.root,
        target.features,
      );
      if (verdict is RestartRequired) {
        log.print(
          'Zapbird runner: restart needed: ${verdict.causes.join(', ')}',
        );
        return false;
      }
      if (verdict is PatchUnchanged && verdict.target != null) {
        // Nothing the running code depends on changed; no download is needed.
        _digest = verdict.target;
        _failedDigest = null;
        status =
            'Verified preview · ${_digest!.substring(0, 12)} · Auto updates'
            ' · no code change · ${timer.elapsedMilliseconds} ms';
        return true;
      }
      if (verdict is PatchAvailable && verdict.patch.module != null) {
        final patch = verdict.patch;
        module = await (link as PatchLink).fetchPatchModule(
          patch.module!,
          patch.size!,
        );
        if (module.length != patch.size ||
            (StreamingDigest()..add(module)).close() != patch.module) {
          log.print('Zapbird runner: patch module did not match its digest');
          return false;
        }
        target_ = patch.target;
      } else {
        // The module is the whole build, which the phone downloads as a reload
        // would.
        final download = await _connection!.fetch();
        backend.verifier.verify(download.manifest, download.bytes);
        if (verdict is PatchAvailable &&
            verdict.patch.target != download.manifest.digest) {
          // Another save arrived meanwhile; the normal path takes the newest.
          return false;
        }
        module = Uint8List.fromList(download.bytes);
        target_ = download.manifest.digest;
      }
      if (verdict is PatchAvailable) backend.budget.reserve(module.length);
    } on Object catch (error) {
      // The project is loaded again, which is what happens without patching.
      log.print('Zapbird runner: no patch: ${error.runtimeType}');
      return false;
    }
    if (_disposed || !identical(_session, session)) return true;
    final result = await coordinator.apply(verdict, () => module);
    if (_disposed) return true;
    log.print('Zapbird runner: patch ${result.outcome.name}');
    switch (result.outcome) {
      case PatchOutcome.applied:
      case PatchOutcome.unchanged:
        _failedDigest = null;
        _digest = target_;
        _loadedAt = DateTime.now();
        status =
            'Verified preview · ${_digest!.substring(0, 12)} · Auto updates'
            ' · ${result.outcome == PatchOutcome.applied ? 'state kept' : 'no code change'}'
            ' · ${timer.elapsedMilliseconds} ms';
        return true;
      case PatchOutcome.restartRequired:
        log.print(
          'Zapbird runner: restart needed: ${result.causes.join(', ')}',
        );
        return false;
      case PatchOutcome.failed:
        // The previous code is running again, so the screen is still good.
        _failedDigest = target_;
        status = 'Edit not applied · the previous preview is still running';
        log.print('Zapbird runner: patch failed: ${result.error}');
        return true;
    }
  }

  /// Fetches the assets the artifact names, if any. Only a bytecode project has them.
  Future<ProjectAssets?> _downloadAssets(
    ArtifactManifest manifest, {
    bool force = false,
  }) async {
    final wanted = manifest.assets;
    if (wanted == null) return null;
    // A save that changed only code leaves the assets as they are.
    final held = _assets;
    if (!force && held != null && held.digest == wanted) return held;
    final link = _connection;
    if (link is! AssetLink) {
      throw StateError('This connection cannot fetch project assets');
    }
    _stage = 'assets';
    final bundle = await (link as AssetLink).assetManifest();
    if (bundle.digest != wanted) {
      throw StateError('The assets changed while they were being fetched');
    }
    return ProjectAssets.download(
      bundle,
      (link as AssetLink).assetFile,
      onProgress: (done, total) {
        if (_disposed) return;
        status =
            'Downloading assets ${total == 0 ? 100 : done * 100 ~/ total}%';
        notifyListeners();
      },
    );
  }

  RunnerLink? _watchingConnection;
  bool _owns(RunnerLink connection) =>
      !_disposed && identical(_connection, connection);
  SessionKeeper? _keeper;

  /// Waits on the server for news and applies it the moment it arrives. This
  /// replaces asking every fraction of a second. It also keeps the session
  /// alive and rejoins it after a network drop.
  void _watchKernel() {
    final connection = _connection;
    if (connection == null || identical(_watchingConnection, connection))
      return;
    _watchingConnection = connection;
    unawaited(() async {
      var failures = 0;
      try {
        while (_owns(connection) && _kernel) {
          final updater = _kernelUpdater;
          final keeper = _keeper;
          if (updater == null || keeper == null) {
            await Future<void>.delayed(const Duration(milliseconds: 100));
            continue;
          }
          if (updater.paused) break;
          try {
            final alive = await keeper.keepAlive();
            if (!_owns(connection)) break;
            if (!alive) {
              status = 'Session ended. Scan a fresh QR to reconnect.';
              notifyListeners();
              break;
            }
            final list = await updater.wait();
            if (!_owns(connection) || !_kernel) break;
            // Another operation may be running. It will finish shortly.
            while (_running && _owns(connection)) {
              await Future<void>.delayed(const Duration(milliseconds: 20));
            }
            if (!_owns(connection)) break;
            await _run(() async {
              if (!_owns(connection)) return;
              _stage = 'updates';
              await _checkKernelUpdates(list);
            }, silent: true);
            failures = diagnostic == null ? 0 : failures + 1;
          } catch (_) {
            // A dropped connection is rejoined at the top of the loop.
            if (!_owns(connection)) break;
            if (!connection.isClosed) failures++;
          }
          // Back off when something keeps failing, so it cannot spin.
          if (failures > 0) {
            await Future<void>.delayed(
              Duration(
                milliseconds: 100 * (1 << (failures > 5 ? 5 : failures)),
              ),
            );
          }
        }
      } finally {
        if (identical(_watchingConnection, connection))
          _watchingConnection = null;
      }
    }());
  }

  /// Tells the computer where the VM service is, so it can show the project's
  /// output in its terminal. It is optional: without it only that is missed.
  Future<void> _attachVmService([RunnerLink? owner]) async {
    final connection = owner ?? _connection;
    final request = await currentAttachRequest();
    if (request == null ||
        connection == null ||
        !_owns(connection) ||
        connection.isClosed)
      return;
    try {
      await connection.attach(request);
    } on Object {}
  }

  /// Starts the project again from its bundle, losing its state. Updates are
  /// applied again on top.
  Future<void> _restartKernel() => _run(() => _refreshKernel(force: true));

  Future<void> _checkKernelUpdates([KernelUpdateList? known]) async {
    final updater = _kernelUpdater;
    if (updater == null) return;
    final result = await updater.poll(known);
    if (_disposed || !identical(updater, _kernelUpdater)) return;
    switch (result) {
      case KernelPoll.newBundle:
        busy = true;
        notifyListeners();
        await _refreshKernel();
      case KernelPoll.paused:
        status = KernelUpdater.reconnectMessage;
      case KernelPoll.reloaded:
        status = 'Running · hot reloaded';
      case KernelPoll.buildFailed:
        status = 'Build failed on your computer. Keeping the running app.';
      case KernelPoll.restarting:
        status = 'Restarting the project…';
      case KernelPoll.restart:
        busy = true;
        notifyListeners();
        await _refreshKernel(force: true);
      case KernelPoll.current:
        break;
    }
  }

  Future<void> _refreshKernel({bool force = false}) async {
    if (!force && _kernelUpdater?.paused == true) {
      status = KernelUpdater.reconnectMessage;
      return;
    }
    _stage = 'download';
    final connection = _connection!;
    final host = _kernelHost ??= MethodChannelKernelHost();
    host.onRestart = () {
      if (_owns(connection)) unawaited(_restartKernel());
    };
    host.onClosed = () {
      if (!_owns(connection)) return;
      _kernelShown = false;
      status = _kernelUpdater?.paused == true
          ? KernelUpdater.reconnectMessage
          : 'Project hidden · tap to open it again';
      notifyListeners();
    };
    final store = _kernelStore ??= KernelBundleStore(
      Directory('${(await getApplicationSupportDirectory()).path}/kernel'),
    );
    if (!_owns(connection)) return;
    final manifest = await connection.bundleManifest();
    if (!_owns(connection)) return;
    _stage = 'compatibility';
    await _environment.verify(manifest, connection.bundleFile);
    if (!_owns(connection)) return;
    _stage = 'verify';
    final bundle = await store.prepare(
      manifest,
      connection.bundleFile,
      onProgress: (done, total) {
        if (!_owns(connection)) return;
        status = 'Downloading ${(done * 100 ~/ (total == 0 ? 1 : total))}%';
        notifyListeners();
      },
    );
    if (!_owns(connection)) return;
    _stage = 'execute';
    // Leaving the project and coming back must not restart it, and a new
    // bundle that arrives while it is hidden must not take over the screen.
    final present = !_kernelRunning || _kernelShown;
    // The restart count the project starts at, so only later restarts count.
    final epoch = await connection.updateList().then(
      (list) => list.base == manifest.digest ? list.epoch : 0,
      onError: (Object _) => 0,
    );
    if (!_owns(connection)) return;
    await store.activate(
      manifest,
      bundle,
      launch: () => host.launch(bundle, present: present, force: force),
    );
    if (!_owns(connection)) {
      await host.close();
      return;
    }
    _kernelRunning = true;
    final updater = _kernelUpdater;
    if (updater == null || _digest != manifest.digest) {
      // Updates count from the bundle that started, so only a new bundle
      // resets them.
      _kernelUpdater = KernelUpdater(
        _ConnectionUpdates(connection),
        _hotReloader ??
            FallbackHotReloader(
              _localReloader ??= VmHotReloader(),
              ServerHotReloader(connection.reloadOnServer),
            ),
        Directory('${store.root.path}/updates'),
        onMessage: (message) {
          if (_owns(connection)) unawaited(host.notify(message));
        },
        onBuildError: (message) {
          if (_owns(connection)) unawaited(host.showError(message));
        },
        onBuildErrorCleared: () {
          if (_owns(connection)) unawaited(host.hideError());
        },
      )..started(manifest.digest, epoch: epoch);
    } else if (force) {
      updater.started(manifest.digest, epoch: epoch);
      unawaited(host.hideError());
    }
    _keeper ??= SessionKeeper(
      _ConnectionLink(connection),
      onStatus: (message) {
        if (_owns(connection)) unawaited(host.notify(message));
      },
      onResumed: () => _attachVmService(connection),
    );
    unawaited(_attachVmService(connection));
    if (present) _kernelShown = true;
    _watchKernel();
    if (_disposed) return;
    _session ??= _KernelSession(host);
    _digest = manifest.digest;
    status =
        'Running · Flutter ${manifest.flutterVersion} · ${_digest!.substring(0, 12)}';
  }

  /// Shows the running project again after the user left it.
  Future<void> showKernel() => _run(() async {
    if (!_kernel || !connected || _kernelShown) return;
    final host = _kernelHost;
    if (_kernelRunning && host != null && await host.show()) {
      _kernelShown = true;
      return;
    }
    await _refreshKernel();
  });

  Future<void> disconnect() async {
    await _operations.change(() async {
      var closed = false;
      await _run(() async {
        _stage = 'disconnect';
        await _closeCurrent();
        status = 'Disconnected';
        closed = true;
      }, change: true);
      return closed;
    }, _changed);
  }

  @override
  void dispose() {
    _disposed = true;
    _operations.dispose();
    _keeper?.cancel();
    unawaited(
      (_localReloader?.close() ?? Future<void>.value()).catchError(
        (Object _) {},
      ),
    );
    _pendingConnection?.close();
    _kernelHost?.onRestart = null;
    _kernelHost?.onClosed = null;
    _history.removeListener(_historyChanged);
    _history.dispose();
    final connection = _connection;
    if (connection != null) {
      unawaited(
        connection
            .disconnect()
            .timeout(const Duration(seconds: 2))
            .catchError((Object _) {})
            .whenComplete(connection.close),
      );
    }
    _useAssets(null);
    final session = _session;
    _session = null;
    unawaited(
      (session?.dispose() ?? Future<void>.value()).catchError((Object _) {}),
    );
    super.dispose();
  }
}

final class _ConnectionUpdates implements KernelUpdateSource {
  _ConnectionUpdates(this._connection);
  final RunnerLink _connection;
  @override
  Future<KernelUpdateList> updateList() => _connection.updateList();
  @override
  Future<KernelUpdateList> waitForUpdates({
    required String base,
    required int after,
    required bool failed,
    required int epoch,
  }) => _connection.waitForUpdates(
    base: base,
    after: after,
    failed: failed,
    epoch: epoch,
  );
  @override
  Stream<List<int>> updateFile(KernelUpdate update) =>
      _connection.updateFile(update);
  @override
  Future<void> requestRebase() => _connection.requestRebase();
}

final class _ConnectionLink implements SessionLink {
  _ConnectionLink(this._connection);
  final RunnerLink _connection;
  @override
  bool get isClosed => _connection.isClosed;
  @override
  bool get canResume => _connection.canResume;
  @override
  bool get canRepair => _connection.canRepair;
  @override
  DateTime? get expiresAt => _connection.expiresAt;
  @override
  Future<void> renew() => _connection.renew();
  @override
  Future<void> resume() => _connection.resume();
  @override
  Future<void> repair() => _connection.repair();
}

final class _KernelSession implements PreviewSession {
  _KernelSession(this._host);
  final KernelHost _host;
  @override
  Future<void> dispose() => _host.close();
}
