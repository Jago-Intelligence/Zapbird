import 'package:zapbird_protocol/zapbird_protocol.dart';

/// Where a person wants to connect, typed the way they would in Expo Go:
/// `192.168.0.65:8443`, or with a scheme in front, `http://192.168.0.153:3000`.
/// The scheme is ignored, since the server always uses TLS, and so is any path.
abstract final class LinkTarget {
  static const defaultPort = 8443;

  /// True for text that names an address rather than carrying a pairing ticket.
  static bool looksLikeAddress(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty ||
        trimmed.startsWith('{') ||
        trimmed.startsWith(PairingLink.prefix) ||
        trimmed.startsWith('zapbird:')) {
      return false;
    }
    return RegExp(r'^[A-Za-z][A-Za-z0-9+.-]*://').hasMatch(trimmed) ||
        RegExp(r'^\d{1,3}(\.\d{1,3}){3}(:\d{1,5})?(/.*)?$').hasMatch(trimmed);
  }

  /// The server's address, or null when [text] is not a usable one. Only
  /// addresses on a private network are accepted.
  static Uri? parse(String text) {
    var rest = text.trim();
    final scheme = RegExp(r'^[A-Za-z][A-Za-z0-9+.-]*://').firstMatch(rest);
    if (scheme != null) {
      final name = scheme.group(0)!.toLowerCase();
      if (name != 'http://' && name != 'https://') return null;
      rest = rest.substring(scheme.end);
    }
    rest = rest.split('/').first.split('?').first.split('#').first;
    final parts = rest.split(':');
    if (parts.length > 2 || parts.first.isEmpty) return null;
    final port = parts.length == 2 ? int.tryParse(parts[1]) : defaultPort;
    if (port == null || port < 1024 || port > 65535) return null;
    final octets = parts.first.split('.');
    if (octets.length != 4 ||
        octets.any((o) {
          final value = int.tryParse(o);
          return value == null || value < 0 || value > 255 || o.length > 3;
        })) {
      return null;
    }
    final uri = Uri.parse('https://${parts.first}:$port');
    return isLocalEndpoint(uri) ? uri : null;
  }
}
