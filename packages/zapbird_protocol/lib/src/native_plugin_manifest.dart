import 'dart:convert';
import 'contract_exception.dart';
import 'json_fields.dart';

final class NativePluginManifest {
  const NativePluginManifest._(this.platforms);
  static const bundlePath = 'zapbird_plugins.json';
  static const maxBytes = 64 * 1024;

  /// Plugins listed for one platform. A runner with many packages has more than 64.
  static const maxPluginsPerPlatform = 256;
  final Map<String, Map<String, String>> platforms;

  factory NativePluginManifest.decode(List<int> bytes) {
    if (bytes.length > maxBytes) {
      throw const ContractException(ContractError.limitExceeded);
    }
    return NativePluginManifest.fromJson(decodeBundleManifest(bytes));
  }

  factory NativePluginManifest.fromJson(Object? input) {
    final json = objectFields(input, {'schemaVersion', 'platforms'});
    schemaVersion(json['schemaVersion']);
    final targets = objectFields(json['platforms'], {'ios', 'android'});
    final parsed = <String, Map<String, String>>{};
    for (final platform in targets.keys) {
      final values = targets[platform];
      if (values is! Map<String, Object?> ||
          values.length > maxPluginsPerPlatform) {
        throw const ContractException(ContractError.limitExceeded);
      }
      final plugins = <String, String>{};
      for (final name in values.keys.toList()..sort()) {
        stringField(name, RegExp(r'^[a-z][a-z0-9_]{0,63}$'));
        plugins[name] = stringField(
          values[name],
          RegExp(
            r'^[0-9]{1,6}\.[0-9]{1,6}\.[0-9]{1,6}(?:[-+][0-9A-Za-z.+-]{1,60})?$',
          ),
        );
      }
      parsed[platform] = Map.unmodifiable(plugins);
    }
    return NativePluginManifest._(Map.unmodifiable(parsed));
  }

  Map<String, Object?> toJson() => {'schemaVersion': 1, 'platforms': platforms};
  List<int> encode() => utf8.encode(jsonEncode(toJson()));

  List<String> incompatibilities(
    NativePluginManifest available,
    String platform,
  ) {
    final required = platforms[platform];
    final bundled = available.platforms[platform];
    if (required == null || bundled == null)
      return ['Unsupported platform: $platform'];
    return [
      for (final plugin in required.entries)
        if (bundled[plugin.key] != plugin.value)
          '${plugin.key} ${plugin.value} (runner: ${bundled[plugin.key] ?? "not bundled"})',
    ];
  }
}
