import 'package:zapbird_protocol/zapbird_protocol.dart';
import 'artifact_verifier.dart';

abstract interface class RuntimeBackend {
  RuntimeDescriptor get descriptor;
  Set<String> get capabilities;
  Future<PreviewSession> load(VerifiedArtifact artifact);
}

abstract interface class PreviewSession {
  Future<void> dispose();
}
