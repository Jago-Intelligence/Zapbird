import 'dart:io';
import 'dart:typed_data';

import 'openssl.dart';

final class TlsIdentity {
  TlsIdentity._(this.context, this.certificate, this.expiresAt);
  final SecurityContext context;
  final Uint8List certificate;

  /// When the certificate stops being good.
  final DateTime expiresAt;

  /// How long the certificate lasts. A QR code is never given a longer life.
  static const validDays = 3;

  /// A certificate for [host] and every address in [also], which are other
  /// addresses of this computer the phone may use, such as its Tailscale one.
  static Future<TlsIdentity> generate(
    String host, {
    List<String> also = const [],
  }) async {
    final names = [
      for (final address in {host, ...also})
        if (RegExp(r'^[0-9.]+$').hasMatch(address)) 'IP:$address',
    ].join(',');
    final started = DateTime.now().toUtc();
    final directory = await Directory.systemTemp.createTemp('zapbird_tls_');
    Future<void> run(List<String> args) async {
      final ProcessResult result;
      try {
        result = await Process.run(
          opensslCommand(),
          args,
          workingDirectory: directory.path,
        );
      } on ProcessException {
        throw StateError(opensslMissing());
      }
      if (result.exitCode != 0)
        throw StateError('TLS certificate generation failed');
    }

    try {
      if (!Platform.isWindows) {
        final result = await Process.run('chmod', ['700', directory.path]);
        if (result.exitCode != 0)
          throw StateError('Private directory permissions unavailable');
      }
      // OpenSSL on Windows has no default configuration for "req".
      final config = File('${directory.path}/req.cnf');
      await config.writeAsString('[req]\ndistinguished_name=dn\n[dn]\n');
      final configured = Platform.isWindows
          ? <String>['-config', 'req.cnf']
          : <String>[];
      await run([
        'req',
        ...configured,
        '-x509',
        '-newkey',
        'ec',
        '-pkeyopt',
        'ec_paramgen_curve:prime256v1',
        '-nodes',
        '-days',
        '$validDays',
        '-sha256',
        '-keyout',
        'root.key',
        '-out',
        'root.pem',
        '-subj',
        '/CN=Zapbird local session',
        '-addext',
        'basicConstraints=critical,CA:TRUE,pathlen:0',
        '-addext',
        'keyUsage=critical,keyCertSign,cRLSign',
      ]);
      await run([
        'req',
        ...configured,
        '-new',
        '-newkey',
        'ec',
        '-pkeyopt',
        'ec_paramgen_curve:prime256v1',
        '-nodes',
        '-keyout',
        'server.key',
        '-out',
        'server.csr',
        '-subj',
        '/CN=$host',
      ]);
      final extensions = File('${directory.path}/server.ext');
      await extensions.writeAsString(
        'subjectAltName=$names\nbasicConstraints=critical,CA:FALSE\n'
        'keyUsage=critical,digitalSignature\nextendedKeyUsage=serverAuth\n'
        'subjectKeyIdentifier=hash\nauthorityKeyIdentifier=keyid,issuer\n',
      );
      await run([
        'x509',
        '-req',
        '-in',
        'server.csr',
        '-CA',
        'root.pem',
        '-CAkey',
        'root.key',
        '-CAcreateserial',
        '-days',
        '$validDays',
        '-sha256',
        '-out',
        'server.pem',
        '-extfile',
        'server.ext',
      ]);
      await run([
        'x509',
        '-in',
        'root.pem',
        '-outform',
        'der',
        '-out',
        'root.der',
      ]);
      final root = File('${directory.path}/root.pem');
      final server = File('${directory.path}/server.pem');
      final chain = File('${directory.path}/chain.pem');
      await chain.writeAsString(
        await server.readAsString() + await root.readAsString(),
      );
      final context = SecurityContext(withTrustedRoots: false)
        ..minimumTlsProtocolVersion = TlsProtocolVersion.tls1_2
        ..useCertificateChain(chain.path)
        ..usePrivateKey('${directory.path}/server.key');
      return TlsIdentity._(
        context,
        await File('${directory.path}/root.der').readAsBytes(),
        started.add(const Duration(days: validDays)),
      );
    } finally {
      await directory.delete(recursive: true);
    }
  }
}
