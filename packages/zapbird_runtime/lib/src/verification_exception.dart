enum VerificationError {
  incompatibleRuntime,
  missingCapability,
  sizeMismatch,
  digestMismatch,

  /// A bytecode artifact made for a different runner build.
  incompatibleHost,
}

final class VerificationException implements Exception {
  const VerificationException(this.code, {this.ours, this.theirs});
  final VerificationError code;

  /// For [VerificationError.incompatibleHost]: the runner build here, and the
  /// build the computer made the project for.
  final String? ours;
  final String? theirs;

  @override
  String toString() => 'VerificationException(${code.name})';
}
