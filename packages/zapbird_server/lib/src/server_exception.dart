final class ServerException implements Exception {
  const ServerException(this.status);
  final int status;
  @override
  String toString() => 'ServerException($status)';
}
