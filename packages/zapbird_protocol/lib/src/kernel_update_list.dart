import 'contract_exception.dart';
import 'json_fields.dart';
import 'protocol_limits.dart';

/// One incremental kernel file. Applying updates in order to the bundle they
/// are based on gives the running project the latest source.
final class KernelUpdate {
  const KernelUpdate._(this.sequence, this.digest, this.size);
  final int sequence;
  final String digest;
  final int size;

  factory KernelUpdate.fromJson(Object? input) {
    final json = objectFields(input, {'sequence', 'digest', 'size'});
    return KernelUpdate._(
      integerField(json['sequence'], 1, 1 << 30),
      stringField(json['digest'], RegExp(r'^[a-f0-9]{64}$')),
      integerField(json['size'], 0, ProtocolLimits.maxUpdateBytes),
    );
  }

  Map<String, Object?> toJson() => {
    'sequence': sequence,
    'digest': digest,
    'size': size,
  };
}

/// The updates available on top of a bundle. When [base] changes, the runner
/// has to download the new bundle instead.
final class KernelUpdateList {
  const KernelUpdateList._(
    this.base,
    this.error,
    this.errorMessage,
    this.epoch,
    this.updates,
  );
  final String base;
  final String? error;

  /// What the compiler said, for showing on the phone. Null without an error.
  final String? errorMessage;

  /// Counts restarts asked for on the computer. When it grows, the runner
  /// starts the project again.
  final int epoch;
  final List<KernelUpdate> updates;

  factory KernelUpdateList.decode(List<int> bytes) =>
      KernelUpdateList.fromJson(decodeBundleManifest(bytes));

  factory KernelUpdateList.fromJson(Object? input) {
    final json = objectFields(input, {
      'schemaVersion',
      'base',
      'error',
      'errorMessage',
      'epoch',
      'updates',
    });
    schemaVersion(json['schemaVersion']);
    final list = json['updates'];
    if (list is! List<Object?>) {
      throw const ContractException(ContractError.invalidShape);
    }
    if (list.length > ProtocolLimits.maxUpdates) {
      throw const ContractException(ContractError.limitExceeded);
    }
    final updates = [for (final item in list) KernelUpdate.fromJson(item)];
    for (var i = 1; i < updates.length; i++) {
      if (updates[i].sequence != updates[i - 1].sequence + 1) {
        throw const ContractException(ContractError.invalidValue);
      }
    }
    return KernelUpdateList._(
      stringField(json['base'], RegExp(r'^[a-f0-9]{64}$')),
      json['error'] == null
          ? null
          : stringField(json['error'], RegExp(r'^compile_failed$')),
      json['errorMessage'] == null
          ? null
          : stringField(
              json['errorMessage'],
              RegExp(r'^[^\x00-\x08\x0b\x0c\x0e-\x1f\x7f-\x9f]{0,4000}$'),
            ),
      integerField(json['epoch'], 0, 1 << 30),
      List.unmodifiable(updates),
    );
  }

  Map<String, Object?> toJson() => {
    'schemaVersion': ProtocolLimits.schemaVersion,
    'base': base,
    'error': error,
    'errorMessage': errorMessage,
    'epoch': epoch,
    'updates': [for (final update in updates) update.toJson()],
  };
}
