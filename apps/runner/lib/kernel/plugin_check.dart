import 'dart:convert';
import 'package:zapbird_protocol/zapbird_protocol.dart';
import 'package:zapbird_runtime/zapbird_runtime.dart';
import 'bundled_plugins.dart';
import 'kernel_bundle_store.dart';

final class NativePluginException implements Exception {
  const NativePluginException(this.message);
  final String message;
  @override
  String toString() => message;
}

Future<void> checkNativePlugins(
  KernelBundleManifest bundle,
  BundleFileOpener open, {
  required String platform,
  NativePluginManifest? available,
}) async {
  final candidates = bundle.files.where(
    (file) => file.path == NativePluginManifest.bundlePath,
  );
  if (candidates.isEmpty) {
    throw const NativePluginException(
      'Plugin information is missing. Update and restart the Zapbird server before opening this project.',
    );
  }
  final file = candidates.single;
  if (file.size > NativePluginManifest.maxBytes) {
    throw const NativePluginException(
      'Plugin information exceeds the supported limit.',
    );
  }
  final bytes = <int>[];
  final digest = StreamingDigest();
  await for (final chunk in open(file)) {
    if (bytes.length + chunk.length > file.size) {
      throw const NativePluginException(
        'Plugin information failed its integrity check.',
      );
    }
    bytes.addAll(chunk);
    digest.add(chunk);
  }
  if (bytes.length != file.size || digest.close() != file.digest) {
    throw const NativePluginException(
      'Plugin information failed its integrity check.',
    );
  }
  final NativePluginManifest requiredPlugins;
  try {
    requiredPlugins = NativePluginManifest.decode(bytes);
  } on ContractException {
    throw const NativePluginException(
      'Plugin information is not supported. Update both the Zapbird server and runner.',
    );
  }
  final runner =
      available ?? NativePluginManifest.fromJson(jsonDecode(bundledPluginJson));
  final issues = requiredPlugins.incompatibilities(runner, platform);
  if (issues.isNotEmpty) {
    throw NativePluginException(
      'This project needs a custom Zapbird runner for $platform: '
      '${issues.join(", ")}. Match the plugin versions, regenerate the runner inventory and rebuild the runner.',
    );
  }
}
