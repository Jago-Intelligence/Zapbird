import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import 'package:zapbird_protocol/zapbird_protocol.dart';
import 'verification_exception.dart';

final class VerifiedArtifact {
  VerifiedArtifact._(this.manifest, Uint8List bytes)
    : bytes = bytes.asUnmodifiableView();
  final ArtifactManifest manifest;
  final Uint8List bytes;
}

final class ArtifactVerifier {
  ArtifactVerifier({
    required this.runtime,
    Set<String> capabilities = const {},
    this.host,
  }) : capabilities = Set.unmodifiable(capabilities);
  final RuntimeDescriptor runtime;
  final Set<String> capabilities;

  /// When set, the artifact must have been made for this runner build.
  final String? host;

  VerifiedArtifact verify(ArtifactManifest manifest, Uint8List bytes) {
    if (!runtime.matches(manifest.runtime)) {
      throw const VerificationException(VerificationError.incompatibleRuntime);
    }
    if (host != null && manifest.host != host) {
      throw VerificationException(
        VerificationError.incompatibleHost,
        ours: host,
        theirs: manifest.host,
      );
    }
    if (!capabilities.containsAll(manifest.capabilities)) {
      throw const VerificationException(VerificationError.missingCapability);
    }
    if (bytes.length != manifest.size) {
      throw const VerificationException(VerificationError.sizeMismatch);
    }
    final owned = Uint8List.fromList(bytes);
    if (sha256.convert(owned).toString() != manifest.digest) {
      throw const VerificationException(VerificationError.digestMismatch);
    }
    return VerifiedArtifact._(manifest, owned);
  }
}
