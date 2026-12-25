import 'contract_exception.dart';
import 'json_fields.dart';
import 'protocol_limits.dart';

List<String> capabilities(Object? input) {
  if (input is! List<Object?>) {
    throw const ContractException(ContractError.invalidShape);
  }
  if (input.length > ProtocolLimits.maxCapabilities) {
    throw const ContractException(ContractError.limitExceeded);
  }
  final values = input
      .map((value) => stringField(value, RegExp(r'^[a-z][a-z0-9_.]{0,63}$')))
      .toList();
  if (values.toSet().length != values.length) {
    throw const ContractException(ContractError.invalidValue);
  }
  return List.unmodifiable(values);
}
