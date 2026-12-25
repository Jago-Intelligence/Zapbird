import 'contract_exception.dart';
import 'json_fields.dart';

final class ConnectRequest {
  const ConnectRequest(this.nonce, this.device);

  final String nonce;
  final String device;

  static final _nonce = RegExp(r'^[A-Za-z0-9_-]{22,43}$');
  static final _device = RegExp(r"^[A-Za-z0-9 ._'-]{1,40}$");

  Map<String, Object?> toJson() => {
    'schemaVersion': 1,
    'nonce': nonce,
    'device': device,
  };

  factory ConnectRequest.decode(List<int> bytes) {
    if (bytes.isEmpty || bytes.length > 512) {
      throw const ContractException(ContractError.limitExceeded);
    }
    final json = objectFields(decodeManifest(bytes), {
      'schemaVersion',
      'nonce',
      'device',
    });
    schemaVersion(json['schemaVersion']);
    return ConnectRequest(
      stringField(json['nonce'], _nonce),
      stringField(json['device'], _device),
    );
  }
}
