import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:zapbird_protocol/zapbird_protocol.dart';
import 'package:zapbird_runtime/zapbird_runtime.dart';
import 'kernel_hot_reloader.dart';

/// Where updates come from. The connection to the computer provides this.
abstract interface class KernelUpdateSource {
  Future<KernelUpdateList> updateList();

  /// Returns when the updates differ from what the runner has, or after a
  /// while with the same state.
  Future<KernelUpdateList> waitForUpdates({
    required String base,
    required int after,
    required bool failed,
    required int epoch,
  });
  Stream<List<int>> updateFile(KernelUpdate update);
  Future<void> requestRebase();
}

/// What one look at the server found.
enum KernelPoll {
  /// Nothing new.
  current,

  /// Updates stopped after a reload failure; the current engine is retained.
  paused,

  /// New code is running.
  reloaded,

  /// The server has a different bundle. Download it and restart.
  newBundle,

  /// An update could not be applied. A new bundle was requested and will show
  /// up as [newBundle].
  restarting,

  /// The last save does not compile. The project keeps running.
  buildFailed,

  /// A restart was asked for on the computer. Start the project again, then
  /// call [KernelUpdater.started] with the new epoch.
  restart,
}

/// Keeps a running project current by applying the server's updates in order.
final class KernelUpdater {
  KernelUpdater(
    this._source,
    this._reloader,
    this._directory, {
    this.onMessage,
    this.onBuildError,
    this.onBuildErrorCleared,
  });

  final KernelUpdateSource _source;
  final HotReloader _reloader;
  final Directory _directory;

  /// Short status text for the person looking at the project.
  final void Function(String message)? onMessage;

  /// A build error to show over the project, with what the compiler said.
  final void Function(String message)? onBuildError;

  /// The error was fixed.
  final void Function()? onBuildErrorCleared;

  static const reconnectMessage =
      'Hot reload paused. Reconnect with flutter run before restarting the preview.';
  bool _paused = false;
  bool get paused => _paused;
  String? _base;
  var _applied = 0;
  var _awaitingBundle = false;
  var _failureShown = false;
  var _epoch = 0;
  String? _shownError;

  /// Call when a bundle has started, so updates are counted from it. [epoch] is
  /// the restart count the project started at.
  void started(String base, {int epoch = 0}) {
    _paused = false;
    _base = base;
    _applied = 0;
    _awaitingBundle = false;
    _failureShown = false;
    _epoch = epoch;
  }

  /// Waits for news from the computer. The answer goes to [poll].
  Future<KernelUpdateList> wait() => _source.waitForUpdates(
    base: _base!,
    after: _applied,
    failed: _failureShown,
    epoch: _epoch,
  );

  /// Looks at [list], or at the server's current state, and applies what is new.
  Future<KernelPoll> poll([KernelUpdateList? known]) async {
    if (paused) return KernelPoll.paused;
    final list = known ?? await _source.updateList();
    if (list.base != _base) return KernelPoll.newBundle;
    if (_awaitingBundle) return KernelPoll.current;
    if (list.epoch != _epoch) return KernelPoll.restart;
    if (list.error != null) {
      _failureShown = true;
      final message = list.errorMessage ?? 'The build failed.';
      if (_shownError != message) {
        _shownError = message;
        onBuildError?.call(message);
      }
      return KernelPoll.buildFailed;
    }
    _failureShown = false;
    if (_shownError != null) {
      _shownError = null;
      onBuildErrorCleared?.call();
    }
    var reloaded = false;
    for (final update in list.updates) {
      if (update.sequence <= _applied) continue;
      if (update.sequence != _applied + 1) {
        return _restart('Updates are out of step. Restarting.');
      }
      final timer = Stopwatch()..start();
      final file = await _download(update);
      final downloaded = timer.elapsedMilliseconds;
      HotReloadResult result;
      try {
        result = await _reloader.apply(file);
      } catch (_) {
        result = const HotReloadResult.failure('Reload outcome unknown');
      } finally {
        await _delete(file);
      }
      if (!result.ok) {
        _paused = true;
        debugPrint('[Zapbird] $reconnectMessage');
        onMessage?.call(reconnectMessage);
        return KernelPoll.paused;
      }
      _applied = update.sequence;
      reloaded = true;
      debugPrint(
        '[Zapbird] update ${update.sequence}: download $downloaded ms, '
        'reload ${timer.elapsedMilliseconds - downloaded} ms',
      );
      onMessage?.call('Hot reloaded in ${timer.elapsedMilliseconds} ms');
    }
    return reloaded ? KernelPoll.reloaded : KernelPoll.current;
  }

  Future<KernelPoll> _restart(String message) async {
    _awaitingBundle = true;
    debugPrint('[Zapbird] $message');
    onMessage?.call(message);
    await _source.requestRebase();
    return KernelPoll.restarting;
  }

  Future<File> _download(KernelUpdate update) async {
    await _directory.create(recursive: true);
    final file = File('${_directory.path}/${update.digest}.dill');
    final sink = file.openWrite();
    final digest = StreamingDigest();
    var length = 0;
    try {
      await for (final chunk in _source.updateFile(update)) {
        length += chunk.length;
        if (length > update.size) throw StateError('The update is too large');
        digest.add(chunk);
        sink.add(chunk);
      }
      await sink.close();
    } catch (_) {
      await sink.close().catchError((Object _) {});
      await _delete(file);
      rethrow;
    }
    if (length != update.size || digest.close() != update.digest) {
      await _delete(file);
      throw StateError('The update does not match its digest');
    }
    return file;
  }

  Future<void> _delete(File file) async {
    try {
      await file.delete();
    } on FileSystemException {}
  }
}
