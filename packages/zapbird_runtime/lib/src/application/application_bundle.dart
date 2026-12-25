import 'dart:convert';
import 'dart:typed_data';
import 'package:zapbird_protocol/zapbird_protocol.dart';
import 'png_asset.dart';
import 'project_limits.dart';

final class ApplicationBundle {
  ApplicationBundle(Uint8List code, Map<String, Uint8List> input)
    : bytecode = Uint8List.fromList(code).asUnmodifiableView(),
      assets = Map.unmodifiable(
        input.map(
          (key, bytes) =>
              MapEntry(key, Uint8List.fromList(bytes).asUnmodifiableView()),
        ),
      ) {
    if (bytecode.isEmpty ||
        bytecode.length > ProtocolLimits.maxArtifactBytes ||
        assets.length > ProjectLimits.assets)
      throw FormatException('The preview bundle is too large.');
    var size = 0, pixels = 0;
    for (final entry in assets.entries) {
      if (!safeProjectPath(entry.key) ||
          !entry.key.endsWith('.png') ||
          entry.value.length > ProjectLimits.assetBytes)
        throw FormatException('Invalid PNG asset.');
      size += entry.value.length;
      pixels += pngPixelCount(entry.value);
    }
    if (size > ProjectLimits.totalAssetBytes ||
        pixels > ProjectLimits.assetPixels) {
      throw FormatException('The PNG assets exceed the preview limits.');
    }
  }
  final Uint8List bytecode;
  final Map<String, Uint8List> assets;

  Uint8List encode() {
    final bytes = Uint8List.fromList(
      utf8.encode(
        jsonEncode({
          'version': 1,
          'bytecode': base64Encode(bytecode),
          'assets': assets.map(
            (key, value) => MapEntry(key, base64Encode(value)),
          ),
        }),
      ),
    );
    if (bytes.length > ProtocolLimits.maxArtifactBytes)
      throw FormatException('The preview bundle is too large.');
    return bytes;
  }

  factory ApplicationBundle.decode(Uint8List bytes) {
    if (bytes.length > ProtocolLimits.maxArtifactBytes)
      throw FormatException('The preview bundle is too large.');
    final value = jsonDecode(utf8.decode(bytes));
    if (value is! Map<String, dynamic> ||
        value.length != 3 ||
        value['version'] is! int ||
        value['version'] != 1 ||
        value['bytecode'] is! String ||
        value['assets'] is! Map<String, dynamic>) {
      throw FormatException('Invalid preview bundle.');
    }
    final assets = value['assets'] as Map<String, dynamic>;
    if (assets.length > ProjectLimits.assets ||
        assets.values.any((value) => value is! String)) {
      throw FormatException('Invalid preview assets.');
    }
    return ApplicationBundle(
      base64Decode(value['bytecode'] as String),
      assets.map((key, value) => MapEntry(key, base64Decode(value as String))),
    );
  }
}
