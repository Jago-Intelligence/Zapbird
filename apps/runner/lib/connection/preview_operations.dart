import 'dart:async';

class PreviewOperations {
  Future<void> _changes = Future.value();
  Completer<void>? _active;
  int _pending = 0;
  bool _disposed = false;
  bool get changing => _pending > 0;
  bool get running => _active != null;

  Future<void> run(
    Future<void> Function() operation, {
    bool change = false,
  }) async {
    if (_disposed || running || (changing && !change)) return;
    final done = Completer<void>();
    _active = done;
    try {
      await operation();
    } finally {
      _active = null;
      done.complete();
    }
  }

  Future<bool> change(
    Future<bool> Function() operation,
    void Function() onChanged,
  ) {
    final result = Completer<bool>();
    _pending++;
    onChanged();
    _changes = _changes.then((_) async {
      try {
        while (_active != null) {
          await _active!.future;
        }
        result.complete(!_disposed && await operation());
      } catch (error, stack) {
        result.completeError(error, stack);
      } finally {
        _pending--;
        if (!_disposed) onChanged();
      }
    });
    return result.future;
  }

  void dispose() {
    _disposed = true;
  }
}
