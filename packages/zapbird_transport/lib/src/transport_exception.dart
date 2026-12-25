final class TransportException implements Exception {
  const TransportException(this.code);
  final String code;
  @override
  String toString() => 'TransportException($code)';
}
