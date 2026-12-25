abstract final class ProtocolLimits {
  static const schemaVersion = 1;
  static const maxManifestBytes = 8192;
  static const maxArtifactBytes = 1024 * 1024;

  /// A project compiled to bytecode is a whole Flutter app, not a widget tree.
  static const maxBytecodeArtifactBytes = 16 * 1024 * 1024;
  static const maxCapabilities = 32;

  /// Kernel bundles are whole Flutter projects, so they have their own limits.
  static const maxBundleManifestBytes = 1024 * 1024;
  static const maxBundleFiles = 4096;
  static const maxBundlePathLength = 240;
  static const maxBundleFileBytes = 256 * 1024 * 1024;
  static const maxBundleBytes = 512 * 1024 * 1024;

  /// A project's assets when it runs as bytecode. They are held in memory on the
  /// phone, so the limits are smaller than for a kernel bundle.
  static const maxAssetFiles = 1024;
  static const maxAssetBytes = 64 * 1024 * 1024;

  /// Incremental kernel files kept on top of a bundle.
  static const maxUpdates = 64;
  static const maxUpdateBytes = 32 * 1024 * 1024;

  /// Methods one in-place patch may replace, and reasons a restart may list.
  static const maxPatchMembers = 512;
  static const maxRestartCauses = 32;
  static const maxPatchVerdictBytes = 256 * 1024;
}
