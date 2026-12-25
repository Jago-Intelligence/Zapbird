import 'contract_exception.dart';
import 'json_fields.dart';

final _vmServiceAddress = RegExp(
  r'^https?://(?:127\.0\.0\.1|\[::1\]|localhost):[0-9]{1,5}/[A-Za-z0-9_=+-]{0,64}/?$',
);
final _isolateId = RegExp(r'^[A-Za-z0-9/_.=+-]{1,64}$');

/// A runner asking the computer to reload an update into the project that is
/// running on the phone, through the phone's VM service as the computer sees
/// it. This is for phones whose own VM service cannot be reached from the app.
final class KernelReloadRequest {
  const KernelReloadRequest._(this.vmService, this.update, this.runnerIsolate);

  /// The VM service address. It must be on this computer, so the server
  /// cannot be pointed at other machines.
  final String vmService;

  /// The update file, as a `file:` address on the phone.
  final String update;

  /// The runner's own isolate, which is never reloaded.
  final String? runnerIsolate;

  factory KernelReloadRequest.fromJson(Object? input) {
    final json = objectFields(input, {
      'schemaVersion',
      'vmService',
      'update',
      'runnerIsolate',
    });
    schemaVersion(json['schemaVersion']);
    return KernelReloadRequest._(
      stringField(json['vmService'], _vmServiceAddress),
      stringField(
        json['update'],
        RegExp(r'^file:///[^\s\x00-\x1f]{1,1024}\.dill$'),
      ),
      json['runnerIsolate'] == null
          ? null
          : stringField(json['runnerIsolate'], _isolateId),
    );
  }

  factory KernelReloadRequest.decode(List<int> bytes) =>
      KernelReloadRequest.fromJson(decodeBundleManifest(bytes));

  Map<String, Object?> toJson() => {
    'schemaVersion': 1,
    'vmService': vmService,
    'update': update,
    'runnerIsolate': runnerIsolate,
  };
}

/// How the reload went. [reason] is shown to the person, so it is bounded and
/// carries no control characters.
final class KernelReloadResult {
  const KernelReloadResult.success() : ok = true, reason = null;
  KernelReloadResult.failure(String reason)
    : ok = false,
      reason = _bounded(reason);
  final bool ok;
  final String? reason;

  static String _bounded(String text) {
    final clean = text.replaceAll(RegExp(r'[\x00-\x1f\x7f-\x9f]'), ' ');
    return clean.length > 500 ? clean.substring(0, 500) : clean;
  }

  factory KernelReloadResult.fromJson(Object? input) {
    final json = objectFields(input, {'schemaVersion', 'ok', 'reason'});
    schemaVersion(json['schemaVersion']);
    final ok = json['ok'];
    if (ok is! bool) throw const ContractException(ContractError.invalidValue);
    return ok
        ? const KernelReloadResult.success()
        : KernelReloadResult.failure(
            stringField(
              json['reason'],
              RegExp(r'^[^\x00-\x1f\x7f-\x9f]{0,500}$'),
            ),
          );
  }

  factory KernelReloadResult.decode(List<int> bytes) =>
      KernelReloadResult.fromJson(decodeBundleManifest(bytes));

  Map<String, Object?> toJson() => {
    'schemaVersion': 1,
    'ok': ok,
    'reason': reason,
  };
}

/// A runner telling the computer where its VM service is, so the computer can
/// collect the project's output and errors. It carries what a reload request
/// does, without an update.
final class KernelAttachRequest {
  const KernelAttachRequest._(this.vmService, this.runnerIsolate);
  final String vmService;
  final String? runnerIsolate;

  factory KernelAttachRequest.fromJson(Object? input) {
    final json = objectFields(input, {
      'schemaVersion',
      'vmService',
      'runnerIsolate',
    });
    schemaVersion(json['schemaVersion']);
    return KernelAttachRequest._(
      stringField(json['vmService'], _vmServiceAddress),
      json['runnerIsolate'] == null
          ? null
          : stringField(json['runnerIsolate'], _isolateId),
    );
  }

  factory KernelAttachRequest.decode(List<int> bytes) =>
      KernelAttachRequest.fromJson(decodeBundleManifest(bytes));

  Map<String, Object?> toJson() => {
    'schemaVersion': 1,
    'vmService': vmService,
    'runnerIsolate': runnerIsolate,
  };
}
