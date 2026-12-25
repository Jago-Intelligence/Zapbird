import 'dart:io';
import 'package:zapbird_protocol/zapbird_protocol.dart';
import 'kernel_bundle_store.dart';
import 'plugin_check.dart';
import 'version_check.dart';

final class KernelEnvironment {
  const KernelEnvironment({
    required this.platform,
    required this.flutterVersion,
    required this.dartVersion,
    required this.engineRevision,
  });
  factory KernelEnvironment.current() => KernelEnvironment(
    platform: Platform.operatingSystem,
    flutterVersion: const String.fromEnvironment('FLUTTER_VERSION'),
    dartVersion: dartVersionOf(Platform.version),
    engineRevision: const String.fromEnvironment('FLUTTER_ENGINE_REVISION'),
  );
  final String platform, flutterVersion, dartVersion, engineRevision;
  Future<void> verify(
    KernelBundleManifest manifest,
    BundleFileOpener open,
  ) async {
    final mismatch = versionMismatch(
      runnerDartVersion: dartVersion,
      runnerFlutterVersion: flutterVersion,
      runnerEngineRevision: engineRevision,
      manifest: manifest,
    );
    if (mismatch != null) throw KernelVersionException(mismatch);
    await checkNativePlugins(manifest, open, platform: platform);
  }
}
