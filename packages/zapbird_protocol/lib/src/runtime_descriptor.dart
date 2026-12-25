import 'json_fields.dart';

final class RuntimeDescriptor {
  const RuntimeDescriptor._(this.id, this.version);
  final String id;
  final String version;

  factory RuntimeDescriptor.fromJson(Object? input) {
    final json = objectFields(input, {'id', 'version'});
    return RuntimeDescriptor._(
      stringField(json['id'], RegExp(r'^[a-z][a-z0-9_]{0,31}$')),
      stringField(
        json['version'],
        RegExp(
          r'^(0|[1-9][0-9]{0,3})\.(0|[1-9][0-9]{0,3})\.(0|[1-9][0-9]{0,3})$',
        ),
      ),
    );
  }

  bool matches(RuntimeDescriptor other) =>
      id == other.id && version == other.version;
  Map<String, Object?> toJson() => {'id': id, 'version': version};
}
