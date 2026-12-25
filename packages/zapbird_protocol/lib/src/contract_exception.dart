enum ContractError {
  invalidJson,
  invalidShape,
  invalidValue,
  unsupportedVersion,
  limitExceeded,
}

final class ContractException implements Exception {
  const ContractException(this.code);
  final ContractError code;

  @override
  String toString() => 'ContractException(${code.name})';
}
