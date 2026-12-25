import 'dart:convert';
import 'dart:typed_data';
import 'contract_exception.dart';
import 'json_fields.dart';
import 'runtime_descriptor.dart';

final class PairingTicket {
  PairingTicket._(
    this.endpoint,
    this.project,
    this.runtime,
    this.secret,
    this.expiresAt,
    Uint8List certificate, [
    List<Uri> alternates = const [],
  ]) : certificate = Uint8List.fromList(certificate).asUnmodifiableView(),
       alternates = List.unmodifiable(alternates);
  final Uri endpoint;

  /// Other addresses of the same computer, tried when [endpoint] does not
  /// answer, such as its Tailscale address for when the phone is on another
  /// network. The certificate covers each of them.
  final List<Uri> alternates;

  /// [endpoint] and then [alternates].
  List<Uri> get endpoints => [endpoint, ...alternates];
  final String project;
  final RuntimeDescriptor runtime;
  final String secret;
  final DateTime expiresAt;
  final Uint8List certificate;

  /// How many other addresses a ticket may carry.
  static const maxAlternates = 3;

  factory PairingTicket.fromJson(Object? value) {
    final hasAlternates =
        value is Map<String, Object?> && value.containsKey('alternates');
    final json = objectFields(value, {
      'schemaVersion',
      'endpoint',
      'project',
      'runtime',
      'secret',
      'expiresAt',
      'certificate',
      if (hasAlternates) 'alternates',
    });
    schemaVersion(json['schemaVersion']);
    final endpoint = Uri.parse(
      stringField(json['endpoint'], RegExp(r'^https://[0-9.:]+$')),
    );
    if (!isLocalEndpoint(endpoint))
      throw const ContractException(ContractError.invalidValue);
    final alternates = <Uri>[];
    if (hasAlternates) {
      final list = json['alternates'];
      if (list is! List<Object?> || list.length > maxAlternates) {
        throw const ContractException(ContractError.limitExceeded);
      }
      for (final item in list) {
        final uri = Uri.parse(stringField(item, RegExp(r'^https://[0-9.:]+$')));
        if (!isLocalEndpoint(uri) || uri == endpoint) {
          throw const ContractException(ContractError.invalidValue);
        }
        alternates.add(uri);
      }
    }
    final encoded = stringField(
      json['certificate'],
      RegExp(r'^[A-Za-z0-9+/=]{1,2800}$'),
    );
    final certificate = base64Decode(encoded);
    if (certificate.isEmpty || certificate.length > 2048) {
      throw const ContractException(ContractError.limitExceeded);
    }
    return PairingTicket._(
      endpoint,
      stringField(json['project'], RegExp(r'^[a-z][a-z0-9_]{0,63}$')),
      RuntimeDescriptor.fromJson(json['runtime']),
      stringField(json['secret'], credentialPattern),
      DateTime.fromMillisecondsSinceEpoch(
        integerField(json['expiresAt'], 1, 253402300799999),
        isUtc: true,
      ),
      certificate,
      alternates,
    );
  }

  factory PairingTicket.decode(List<int> bytes) {
    if (bytes.length > 4096)
      throw const ContractException(ContractError.limitExceeded);
    return PairingTicket.fromJson(decodeManifest(bytes));
  }

  Map<String, Object?> toJson() => {
    'schemaVersion': 1,
    'endpoint': endpoint.toString(),
    'project': project,
    'runtime': runtime.toJson(),
    'secret': secret,
    'expiresAt': expiresAt.millisecondsSinceEpoch,
    'certificate': base64Encode(certificate),
    if (alternates.isNotEmpty)
      'alternates': [for (final uri in alternates) uri.toString()],
  };
}

final credentialPattern = RegExp(r'^[A-Za-z0-9_-]{43}$');

bool isLocalEndpoint(Uri uri) {
  if (uri.scheme != 'https' ||
      !uri.hasPort ||
      uri.port < 1 ||
      uri.port > 65535 ||
      uri.userInfo.isNotEmpty ||
      uri.path.isNotEmpty ||
      uri.hasQuery ||
      uri.hasFragment)
    return false;
  final parts = uri.host.split('.');
  if (parts.length != 4) return false;
  final octets = parts.map(int.tryParse).toList();
  if (octets.any((value) => value == null || value < 0 || value > 255))
    return false;
  if (parts.asMap().entries.any(
    (entry) => octets[entry.key].toString() != entry.value,
  ))
    return false;
  return octets[0] == 10 ||
      isTailscaleAddress(uri.host) ||
      (octets[0] == 127 && uri.host == '127.0.0.1') ||
      (octets[0] == 172 && octets[1]! >= 16 && octets[1]! <= 31) ||
      (octets[0] == 192 && octets[1] == 168);
}

/// Tailscale gives each device an address in 100.64.0.0/10, reachable only
/// inside the owner's own private network, from any connection.
bool isTailscaleAddress(String host) {
  final parts = host.split('.');
  if (parts.length != 4) return false;
  final first = int.tryParse(parts[0]);
  final second = int.tryParse(parts[1]);
  return first == 100 && second != null && second >= 64 && second <= 127;
}
