import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:zapbird_protocol/zapbird_protocol.dart';
import 'package:zapbird_runtime/zapbird_runtime.dart';

/// Why asking a computer to connect did not give a ticket.
final class LinkException implements Exception {
  const LinkException(this.code);

  final String code;

  String get message => switch (code) {
    'refused' => 'The computer refused this phone.',
    'expired' =>
      'Nobody allowed it on the computer in time. Try again and type the code there.',
    'busy' => 'The computer has too many requests waiting. Try again.',
    'unsupported' =>
      'This server cannot connect from an address. Use the QR code or the pairing link instead.',
    'certificate_changed' =>
      'The computer changed its certificate while connecting. Nothing was opened.',
    'wrong_server' =>
      'The server answered as a different address. Nothing was opened.',
    'cancelled' => 'Cancelled.',
    'unreachable' =>
      'Could not reach the computer. Check that it is on the same Wi-Fi, '
          'that the address is right, and that Zapbird may use the local network.',
    _ => 'Could not connect ($code).',
  };

  @override
  String toString() => 'LinkException($code)';
}

/// Connects to a development server by its address, with no QR code.
///
/// The phone does not know the server's certificate yet, so it accepts the one it
/// is shown, and keeps it. It sends a number of its own, and both ends work out a
/// short code from that certificate and the number. The person sees the code on
/// the phone and on the computer and allows the connection there only if they
/// match. A different certificate, from someone in between, gives a different
/// code. The ticket that comes back must name the certificate that was seen.
class LinkConnector {
  LinkConnector({this.device = 'Zapbird phone', Random? random})
    : _random = random ?? Random.secure();

  final String device;
  final Random _random;
  HttpClient? _client;
  bool _cancelled = false;

  /// Stops waiting. The request in progress ends with a `cancelled` error.
  void cancel() {
    _cancelled = true;
    _client?.close(force: true);
  }

  Future<PairingTicket> connect(
    Uri endpoint, {
    required void Function(String code) onCode,
    Duration wait = const Duration(minutes: 3),
  }) async {
    final nonce = base64Url
        .encode(List.generate(16, (_) => _random.nextInt(256)))
        .replaceAll('=', '');
    List<int> seen = const [];
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 8)
      ..autoUncompress = false
      ..badCertificateCallback = (certificate, host, port) {
        if (host != endpoint.host || port != endpoint.port) return false;
        // Some systems ask about the same certificate more than once in one
        // handshake; the person is shown its code once.
        final der = certificate.der;
        if (seen.length != der.length || !_same(seen, der)) {
          seen = der;
          onCode(showPairingCode(pairingCode(seen, nonce)));
        }
        return true;
      };
    _client = client;
    try {
      final request = await client.postUrl(endpoint.resolve('/v1/connect'));
      request.followRedirects = false;
      final body = utf8.encode(
        jsonEncode(ConnectRequest(nonce, device).toJson()),
      );
      request.headers.contentType = ContentType.json;
      request.contentLength = body.length;
      request.add(body);
      final response = await request.close().timeout(wait);
      if (response.statusCode != 200) {
        await response.drain<void>();
        throw LinkException(switch (response.statusCode) {
          403 => 'refused',
          408 => 'expired',
          429 => 'busy',
          404 => 'unsupported',
          final other => 'http_$other',
        });
      }
      final bytes = <int>[];
      await for (final chunk in response.timeout(wait)) {
        bytes.addAll(chunk);
        if (bytes.length > 8192) throw const LinkException('too_large');
      }
      final ticket = PairingTicket.decode(bytes);
      return verified(ticket, endpoint, seen);
    } on LinkException {
      rethrow;
    } on ContractException {
      throw const LinkException('invalid_answer');
    } on Object {
      if (_cancelled) throw const LinkException('cancelled');
      throw const LinkException('unreachable');
    } finally {
      client.close(force: true);
      _client = null;
    }
  }

  /// The ticket, if it is for the server that was asked and names the very
  /// certificate that was seen while asking.
  static PairingTicket verified(
    PairingTicket ticket,
    Uri endpoint,
    List<int> seen,
  ) {
    final asked = ticket.endpoints.where(
      (e) => e.host == endpoint.host && e.port == endpoint.port,
    );
    if (asked.isEmpty) throw const LinkException('wrong_server');
    if (seen.isEmpty ||
        ticket.certificate.length != seen.length ||
        !_same(ticket.certificate, seen)) {
      throw const LinkException('certificate_changed');
    }
    if (asked.first == ticket.endpoint) return ticket;
    // The address that was typed answered, so it goes first; the others stay
    // for when the network changes.
    final json = ticket.toJson();
    json['endpoint'] = asked.first.toString();
    json['alternates'] = [
      for (final other in ticket.endpoints)
        if (other != asked.first) other.toString(),
    ];
    return PairingTicket.fromJson(json);
  }

  static bool _same(List<int> a, List<int> b) {
    var difference = 0;
    for (var i = 0; i < a.length; i++) {
      difference |= a[i] ^ b[i];
    }
    return difference == 0;
  }
}
