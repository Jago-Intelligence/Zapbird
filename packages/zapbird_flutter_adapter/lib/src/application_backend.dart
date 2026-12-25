import 'package:zapbird_protocol/zapbird_protocol.dart';
import 'package:zapbird_runtime/zapbird_runtime.dart';
import 'application_session.dart';

final class ApplicationBackend implements RuntimeBackend {
  @override
  RuntimeDescriptor get descriptor => applicationProfile;
  @override
  Set<String> get capabilities => applicationCapabilities;
  @override
  Future<ApplicationSession> load(VerifiedArtifact artifact) async {
    if (!descriptor.matches(artifact.manifest.runtime) ||
        artifact.manifest.entrypoint.function != 'main' ||
        !capabilities.containsAll(artifact.manifest.capabilities)) {
      throw StateError('Unsupported application artifact');
    }
    return ApplicationSession.load(artifact);
  }
}
