/// Bounds code admitted to an interpreter that cannot unload modules.
/// Byte counts describe input code, not the interpreter's total heap usage.
final class BytecodeLoadBudget {
  BytecodeLoadBudget({
    this.maxAttempts = 200,
    this.maxBytes = 64 * 1024 * 1024,
  }) {
    if (maxAttempts < 1 || maxBytes < 1) {
      throw ArgumentError('Load limits must be positive');
    }
  }

  final int maxAttempts;
  final int maxBytes;
  int _attempts = 0;
  int _bytes = 0;
  bool _blocked = false;
  int get attempts => _attempts;
  int get bytes => _bytes;
  bool get exhausted =>
      _blocked || _attempts >= maxAttempts || _bytes >= maxBytes;

  void reserve(int size) {
    if (size < 0) throw ArgumentError.value(size, 'size');
    if (exhausted || size > maxBytes - _bytes) {
      _blocked = true;
      throw const BytecodeRestartRequired();
    }
    _attempts++;
    _bytes += size;
  }
}

final class BytecodeRestartRequired implements Exception {
  const BytecodeRestartRequired();
  static const message =
      'Runner code limit reached. Fully close Zapbird and reopen it, then '
      'reconnect. Refreshing or disconnecting does not unload interpreter code.';
  @override
  String toString() => message;
}
