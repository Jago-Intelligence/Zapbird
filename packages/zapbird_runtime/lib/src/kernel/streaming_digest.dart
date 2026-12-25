import 'dart:convert';
import 'package:crypto/crypto.dart';

/// A SHA-256 that accepts chunks as they are written to disk.
final class StreamingDigest {
  StreamingDigest() {
    _input = sha256.startChunkedConversion(_output);
  }
  final _output = _Capture();
  late final ByteConversionSink _input;
  var _closed = false;

  void add(List<int> chunk) => _input.add(chunk);

  /// The lowercase hex digest. Call once, after the last chunk.
  String close() {
    if (_closed) throw StateError('Digest already closed');
    _closed = true;
    _input.close();
    _output.close();
    return _output.value!.toString();
  }
}

final class _Capture implements Sink<Digest> {
  Digest? value;
  @override
  void add(Digest data) => value = data;
  @override
  void close() {}
}
