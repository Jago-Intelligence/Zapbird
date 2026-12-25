import 'json_fields.dart';
import 'pairing_ticket.dart';
import 'runtime_descriptor.dart';

final class PairRequest {
  PairRequest._(this.secret, this.runtime);
  final String secret;
  final RuntimeDescriptor runtime;
  factory PairRequest.fromJson(Object? value) {
    final json = objectFields(value, {'schemaVersion', 'secret', 'runtime'});
    schemaVersion(json['schemaVersion']);
    return PairRequest._(
      stringField(json['secret'], credentialPattern),
      RuntimeDescriptor.fromJson(json['runtime']),
    );
  }
  factory PairRequest.decode(List<int> bytes) =>
      PairRequest.fromJson(decodeManifest(bytes));
  Map<String, Object?> toJson() => {
    'schemaVersion': 1,
    'secret': secret,
    'runtime': runtime.toJson(),
  };
}

final class PairResponse {
  PairResponse._(this.token, this.expiresAt);
  final String token;
  final DateTime expiresAt;
  factory PairResponse.fromJson(Object? value) {
    final json = objectFields(value, {'schemaVersion', 'token', 'expiresAt'});
    schemaVersion(json['schemaVersion']);
    return PairResponse._(
      stringField(json['token'], credentialPattern),
      DateTime.fromMillisecondsSinceEpoch(
        integerField(json['expiresAt'], 1, 253402300799999),
        isUtc: true,
      ),
    );
  }
  factory PairResponse.decode(List<int> bytes) =>
      PairResponse.fromJson(decodeManifest(bytes));
  Map<String, Object?> toJson() => {
    'schemaVersion': 1,
    'token': token,
    'expiresAt': expiresAt.millisecondsSinceEpoch,
  };
}

/// A runner that lost its session, for example after a network drop, asking
/// for a new one with the credential it was given earlier.
final class ResumeRequest {
  ResumeRequest._(this.resume, this.runtime);
  final String resume;
  final RuntimeDescriptor runtime;
  factory ResumeRequest.fromJson(Object? value) {
    final json = objectFields(value, {'schemaVersion', 'resume', 'runtime'});
    schemaVersion(json['schemaVersion']);
    return ResumeRequest._(
      stringField(json['resume'], credentialPattern),
      RuntimeDescriptor.fromJson(json['runtime']),
    );
  }
  factory ResumeRequest.decode(List<int> bytes) =>
      ResumeRequest.fromJson(decodeManifest(bytes));
  Map<String, Object?> toJson() => {
    'schemaVersion': 1,
    'resume': resume,
    'runtime': runtime.toJson(),
  };
}

/// The credential a paired runner keeps so it can rejoin.
final class ResumeGrant {
  ResumeGrant._(this.resume);
  final String resume;
  factory ResumeGrant.fromJson(Object? value) {
    final json = objectFields(value, {'schemaVersion', 'resume'});
    schemaVersion(json['schemaVersion']);
    return ResumeGrant._(stringField(json['resume'], credentialPattern));
  }
  factory ResumeGrant.decode(List<int> bytes) =>
      ResumeGrant.fromJson(decodeManifest(bytes));
  Map<String, Object?> toJson() => {'schemaVersion': 1, 'resume': resume};
}
