import 'capabilities.dart' as validation;
import 'entrypoint.dart';
import 'json_fields.dart';
import 'protocol_limits.dart';
import 'runtime_descriptor.dart';

/// The runtime id of projects compiled to bytecode, which may be larger.
const bytecodeRuntimeId = 'zapbird_bytecode';

final class ArtifactManifest {
  const ArtifactManifest._(
    this.digest,
    this.size,
    this.runtime,
    this.entrypoint,
    this.capabilities,
    this.host,
    this.assets,
  );
  final String digest;
  final int size;
  final RuntimeDescriptor runtime;
  final Entrypoint entrypoint;
  final List<String> capabilities;

  /// The digest of the runner build a compiled artifact was made for. Only
  /// bytecode artifacts have one: it only fits the runner whose bundled
  /// packages and interface it was compiled against.
  final String? host;

  /// The digest of the project's asset bundle, when it has one to fetch.
  final String? assets;

  factory ArtifactManifest.decode(List<int> bytes) =>
      ArtifactManifest.fromJson(decodeManifest(bytes));

  factory ArtifactManifest.fromJson(Object? input) {
    final hasHost = input is Map<String, Object?> && input.containsKey('host');
    final hasAssets =
        input is Map<String, Object?> && input.containsKey('assets');
    final json = objectFields(input, {
      'schemaVersion',
      'digest',
      'size',
      'runtime',
      'entrypoint',
      'capabilities',
      if (hasHost) 'host',
      if (hasAssets) 'assets',
    });
    schemaVersion(json['schemaVersion']);
    final runtime = RuntimeDescriptor.fromJson(json['runtime']);
    final limit = runtime.id == bytecodeRuntimeId
        ? ProtocolLimits.maxBytecodeArtifactBytes
        : ProtocolLimits.maxArtifactBytes;
    return ArtifactManifest._(
      stringField(json['digest'], RegExp(r'^[a-f0-9]{64}$')),
      integerField(json['size'], 1, limit),
      runtime,
      Entrypoint.fromJson(json['entrypoint']),
      validation.capabilities(json['capabilities']),
      hasHost ? stringField(json['host'], RegExp(r'^[a-f0-9]{64}$')) : null,
      hasAssets ? stringField(json['assets'], RegExp(r'^[a-f0-9]{64}$')) : null,
    );
  }

  Map<String, Object?> toJson() => {
    'schemaVersion': ProtocolLimits.schemaVersion,
    'digest': digest,
    'size': size,
    'runtime': runtime.toJson(),
    'entrypoint': entrypoint.toJson(),
    'capabilities': capabilities,
    if (host != null) 'host': host,
    if (assets != null) 'assets': assets,
  };
}
