import 'dart:convert';
import 'contract_exception.dart';
import 'pairing_ticket.dart';

abstract final class PairingLink {
  static const prefix = 'zapbird://pair?ticket=';
  static const maxLength = 16 * 1024;

  static String encode(PairingTicket ticket) {
    final json = jsonEncode(ticket.toJson());
    return '$prefix${base64Url.encode(utf8.encode(json))}';
  }

  static PairingTicket decode(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty || trimmed.length > maxLength) {
      throw const ContractException(ContractError.limitExceeded);
    }
    if (trimmed.startsWith('{')) {
      return PairingTicket.decode(utf8.encode(trimmed));
    }
    if (!trimmed.startsWith(prefix)) {
      throw const ContractException(ContractError.invalidValue);
    }
    final List<int> bytes;
    try {
      bytes = base64Url.decode(
        base64Url.normalize(trimmed.substring(prefix.length)),
      );
    } on FormatException {
      throw const ContractException(ContractError.invalidValue);
    }
    return PairingTicket.decode(bytes);
  }
}
