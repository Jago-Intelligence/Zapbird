import 'dart:async';
import 'dart:io';
import 'project_artifact_source.dart';

final class ProjectWatcher {
  ProjectWatcher(ProjectArtifactSource source)
    : this.of(root: source.root, refresh: source.currentManifest);

  /// Watches [root] and calls [refresh] after changes, and every two seconds
  /// as a fallback.
  ProjectWatcher.of({
    required this.root,
    required Future<Object?> Function() refresh,
    this.extraRoots,
  }) : _refreshSource = refresh;

  /// More folders to watch, such as the source of local packages. Asked once,
  /// when the watcher starts; the periodic check still covers the rest.
  final Future<List<String>> Function()? extraRoots;
  final _extra = <StreamSubscription<FileSystemEvent>>[];
  final String root;
  final Future<Object?> Function() _refreshSource;
  StreamSubscription<FileSystemEvent>? _events;
  Timer? _debounce;
  Timer? _fallback;
  bool _closed = false;
  bool _running = false;
  bool _again = false;

  void start() {
    if (_closed || _fallback != null)
      throw StateError('Watcher already started or closed');
    try {
      _events = Directory('$root/lib')
          .watch(recursive: true)
          .listen((_) => _schedule(), onError: (Object _) => _schedule());
    } on FileSystemException {}
    unawaited(_watchExtra());
    _fallback = Timer.periodic(const Duration(seconds: 2), (_) => _schedule());
    _schedule();
  }

  Future<void> _watchExtra() async {
    try {
      for (final path in await extraRoots?.call() ?? const <String>[]) {
        if (_closed) return;
        try {
          _extra.add(
            Directory(path)
                .watch(recursive: true)
                .listen((_) => _schedule(), onError: (Object _) {}),
          );
        } on FileSystemException {}
      }
    } on Object {}
  }

  void _schedule() {
    if (_closed) return;
    _debounce?.cancel();
    _debounce = Timer(
      const Duration(milliseconds: 20),
      () => unawaited(_refresh()),
    );
  }

  Future<void> _refresh() async {
    if (_running) {
      _again = true;
      return;
    }
    _running = true;
    try {
      do {
        _again = false;
        try {
          await _refreshSource();
        } catch (_) {}
      } while (_again && !_closed);
    } finally {
      _running = false;
    }
  }

  Future<void> close() async {
    _closed = true;
    _debounce?.cancel();
    _fallback?.cancel();
    await _events?.cancel();
    for (final subscription in _extra) {
      await subscription.cancel();
    }
  }
}
