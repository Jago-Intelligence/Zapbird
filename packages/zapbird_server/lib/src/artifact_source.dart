import 'package:zapbird_protocol/zapbird_protocol.dart';

abstract interface class ArtifactSource {
  Future<ArtifactManifest?> currentManifest();
  Stream<List<int>> read(String digest);
}

/// A source whose published build can be read without scanning project files.
abstract interface class PublishedArtifactSource implements ArtifactSource {
  Future<ArtifactManifest?> publishedManifest();
}

/// For servers that only offer a kernel bundle.
final class NoArtifactSource implements ArtifactSource {
  const NoArtifactSource();
  @override
  Future<ArtifactManifest?> currentManifest() async => null;
  @override
  Stream<List<int>> read(String digest) => const Stream.empty();
}

/// A source that can say whether its newest build can replace one a runner holds
/// by patching the code that runs, instead of starting it again.
abstract interface class PatchSource implements ArtifactSource {
  /// Finishes any build in progress, then answers for [base], the build the
  /// runner runs, whose classes are those of [root], the build it loaded last.
  Future<PatchVerdict> patchVerdict(
    String base,
    String root,
    Set<String> supported,
  );

  /// The patch module with this digest, which a verdict named.
  Stream<List<int>> readPatch(String digest);
}
