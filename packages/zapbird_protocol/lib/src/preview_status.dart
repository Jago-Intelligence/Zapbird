import 'json_fields.dart';

final class PreviewStatus {
  PreviewStatus._(this.digest, this.error);
  final String? digest;
  final String? error;
  factory PreviewStatus.fromJson(Object? value) {
    final json = objectFields(value, {'schemaVersion', 'digest', 'error'});
    schemaVersion(json['schemaVersion']);
    return PreviewStatus._(
      json['digest'] == null
          ? null
          : stringField(json['digest'], RegExp(r'^[a-f0-9]{64}$')),
      json['error'] == null
          ? null
          : stringField(json['error'], RegExp(r'^compile_failed$')),
    );
  }
  factory PreviewStatus.decode(List<int> bytes) =>
      PreviewStatus.fromJson(decodeManifest(bytes));
  Map<String, Object?> toJson() => {
    'schemaVersion': 1,
    'digest': digest,
    'error': error,
  };
}
