import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import 'package:zapbird_protocol/zapbird_protocol.dart';
import 'artifact_source.dart';

final class MemoryArtifactSource implements ArtifactSource {
  MemoryArtifactSource(
    ArtifactManifest manifest,
    Uint8List bytes, {
    Set<String> capabilities = const {},
  }) : capabilities = Set.unmodifiable(capabilities) {
    replace(manifest, bytes);
  }
  final Set<String> capabilities;
  late ArtifactManifest _manifest;
  late Uint8List _bytes;

  void replace(ArtifactManifest manifest, Uint8List bytes) {
    if (manifest.size != bytes.length ||
        sha256.convert(bytes).toString() != manifest.digest) {
      throw ArgumentError('Artifact does not match manifest');
    }
    if (!capabilities.containsAll(manifest.capabilities))
      throw ArgumentError('Native modules are unavailable');
    _bytes = Uint8List.fromList(bytes).asUnmodifiableView();
    _manifest = manifest;
  }

  @override
  Future<ArtifactManifest?> currentManifest() async => _manifest;
  @override
  Stream<List<int>> read(String digest) async* {
    if (digest != _manifest.digest) throw StateError('Artifact unavailable');
    yield _bytes;
  }
}
