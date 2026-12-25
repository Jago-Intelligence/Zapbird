import 'capabilities.dart' as validation;
import 'json_fields.dart';
import 'protocol_limits.dart';

final class ProjectManifest {
  const ProjectManifest._(this.name, this.entrypoint, this.capabilities);
  final String name;
  final String entrypoint;
  final List<String> capabilities;

  factory ProjectManifest.decode(List<int> bytes) =>
      ProjectManifest.fromJson(decodeManifest(bytes));

  factory ProjectManifest.fromJson(Object? input) {
    final json = objectFields(input, {
      'schemaVersion',
      'name',
      'entrypoint',
      'capabilities',
    });
    schemaVersion(json['schemaVersion']);
    return ProjectManifest._(
      stringField(json['name'], RegExp(r'^[a-z][a-z0-9_]{0,63}$')),
      stringField(
        json['entrypoint'],
        RegExp(r'^lib/(?:[a-z][a-z0-9_]{0,63}/)*[a-z][a-z0-9_]{0,63}\.dart$'),
      ),
      validation.capabilities(json['capabilities']),
    );
  }

  Map<String, Object?> toJson() => {
    'schemaVersion': ProtocolLimits.schemaVersion,
    'name': name,
    'entrypoint': entrypoint,
    'capabilities': capabilities,
  };
}
