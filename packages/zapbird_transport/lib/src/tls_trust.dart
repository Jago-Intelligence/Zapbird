import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

SecurityContext trustCertificate(Uint8List der) {
  final encoded = base64Encode(der);
  final lines = <String>[];
  for (var i = 0; i < encoded.length; i += 64) {
    lines.add(encoded.substring(i, (i + 64).clamp(0, encoded.length)));
  }
  final pem = utf8.encode(
    '-----BEGIN CERTIFICATE-----\n${lines.join('\n')}\n-----END CERTIFICATE-----\n',
  );
  TlsException? failure;
  for (final representation in [pem, der]) {
    final context = SecurityContext(withTrustedRoots: false);
    context.minimumTlsProtocolVersion = TlsProtocolVersion.tls1_2;
    try {
      context.setTrustedCertificatesBytes(representation);
      return context;
    } on TlsException catch (error) {
      failure = error;
    }
  }
  throw failure!;
}
