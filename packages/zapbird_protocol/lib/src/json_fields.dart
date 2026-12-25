import 'dart:convert';
import 'contract_exception.dart';
import 'protocol_limits.dart';

Object? decodeManifest(List<int> bytes) {
  if (bytes.isEmpty || bytes.length > ProtocolLimits.maxManifestBytes) {
    throw const ContractException(ContractError.limitExceeded);
  }
  try {
    return jsonDecode(utf8.decode(bytes));
  } on FormatException {
    throw const ContractException(ContractError.invalidJson);
  }
}

Object? decodeBundleManifest(List<int> bytes) {
  if (bytes.isEmpty || bytes.length > ProtocolLimits.maxBundleManifestBytes) {
    throw const ContractException(ContractError.limitExceeded);
  }
  try {
    return jsonDecode(utf8.decode(bytes));
  } on FormatException {
    throw const ContractException(ContractError.invalidJson);
  }
}

Map<String, Object?> objectFields(Object? input, Set<String> fields) {
  if (input is! Map<String, Object?> ||
      input.length != fields.length ||
      !fields.every(input.containsKey)) {
    throw const ContractException(ContractError.invalidShape);
  }
  return input;
}

String stringField(Object? input, RegExp pattern) {
  final match = input is String ? pattern.firstMatch(input) : null;
  if (input is! String ||
      match == null ||
      match.start != 0 ||
      match.end != input.length) {
    throw const ContractException(ContractError.invalidValue);
  }
  return input;
}

int integerField(Object? input, int min, int max) {
  if (input is! int || input < min || input > max) {
    throw const ContractException(ContractError.invalidValue);
  }
  return input;
}

void schemaVersion(Object? input) {
  if (input is! int || input != ProtocolLimits.schemaVersion) {
    throw const ContractException(ContractError.unsupportedVersion);
  }
}
