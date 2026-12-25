import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:zapbird_protocol/zapbird_protocol.dart';

/// Reads what the project calls itself from its own files: the name under the
/// icon, the bundle identifiers and the icon. Nothing is written, and anything
/// that cannot be read is left out. The name is always there, since the project's
/// own name is the last thing to fall back on.
Future<AppInfo> readAppInfo(Directory project) async {
  Future<String?> text(String path) async {
    try {
      final file = File('${project.path}/$path');
      if (await file.exists() && await file.length() < 1024 * 1024) {
        return await file.readAsString();
      }
    } on Object catch (_) {}
    return null;
  }

  bool plain(String? value) =>
      value != null && value.trim().isNotEmpty && !value.contains(r'$(');

  // The name, from the most specific place that has one.
  String? name;
  final config = await text('zapbird.yaml');
  if (config != null) {
    final inApp = RegExp(
      r'^app:\s*\n((?:[ \t]+.*\n?|[ \t]*\n)*)',
      multiLine: true,
    ).firstMatch(config)?.group(1);
    final line = inApp == null
        ? null
        : RegExp(
            r'^[ \t]+name:[ \t]*(.+?)[ \t]*$',
            multiLine: true,
          ).firstMatch(inApp)?.group(1);
    name = _unquote(line);
  }
  final plist = await text('ios/Runner/Info.plist');
  String? plistValue(String key) => plist == null
      ? null
      : RegExp(
          '<key>$key</key>\\s*<string>([^<]*)</string>',
        ).firstMatch(plist)?.group(1);
  if (!plain(name)) {
    final display = plistValue('CFBundleDisplayName');
    final bundle = plistValue('CFBundleName');
    name = plain(display)
        ? display
        : plain(bundle)
        ? bundle
        : null;
  }
  if (!plain(name)) {
    final manifest = await text('android/app/src/main/AndroidManifest.xml');
    final label = manifest == null
        ? null
        : RegExp(r'android:label="([^"]*)"').firstMatch(manifest)?.group(1);
    if (plain(label) && !label!.startsWith('@')) name = label;
  }
  if (!plain(name)) {
    final pubspec = await text('pubspec.yaml');
    final package = pubspec == null
        ? null
        : RegExp(
            r'^name:\s*(\S+)',
            multiLine: true,
          ).firstMatch(pubspec)?.group(1);
    name = _title(
      package ??
          project.uri.pathSegments.lastWhere(
            (part) => part.isNotEmpty,
            orElse: () => 'App',
          ),
    );
  }

  String? id(String? value) =>
      value != null && RegExp(r'^[A-Za-z0-9._-]{1,160}$').hasMatch(value)
      ? value
      : null;

  // The iOS bundle identifier is in the Xcode project, not in the plist.
  final pbx = await text('ios/Runner.xcodeproj/project.pbxproj');
  String? bundleId;
  if (pbx != null) {
    for (final match in RegExp(
      r'PRODUCT_BUNDLE_IDENTIFIER\s*=\s*"?([^";\s]+)"?;',
    ).allMatches(pbx)) {
      final candidate = match.group(1)!;
      if (!candidate.endsWith('.RunnerTests') && !candidate.contains(r'$(')) {
        bundleId = id(candidate);
        break;
      }
    }
  }
  var androidId = id(null);
  for (final path in const [
    'android/app/build.gradle.kts',
    'android/app/build.gradle',
  ]) {
    final gradle = await text(path);
    final found = gradle == null
        ? null
        : RegExp(
            r'(?:applicationId|namespace)\s*(?:=\s*)?["'
            "'"
            r']([^"'
            "'"
            r']+)["'
            "'"
            r']',
          ).firstMatch(gradle)?.group(1);
    if (found != null) {
      androidId = id(found);
      break;
    }
  }

  return AppInfo(
    name: name!.length > AppInfo.maxName
        ? name.substring(0, AppInfo.maxName)
        : name,
    bundleId: bundleId,
    androidId: androidId,
    icon: await _icon(project),
  );
}

String? _unquote(String? value) {
  if (value == null) return null;
  final trimmed = value.trim();
  if (trimmed.length >= 2 &&
      (trimmed.startsWith('"') && trimmed.endsWith('"') ||
          trimmed.startsWith("'") && trimmed.endsWith("'"))) {
    return trimmed.substring(1, trimmed.length - 1);
  }
  return trimmed.startsWith('#') ? null : trimmed;
}

/// `my_cool_app` as `My Cool App`.
String _title(String package) => package
    .split(RegExp(r'[_\-\s]+'))
    .where((word) => word.isNotEmpty)
    .map((word) => word[0].toUpperCase() + word.substring(1))
    .join(' ');

/// A PNG small enough to send: the iOS app icon nearest 180 pixels, else the
/// Android launcher icon.
Future<Uint8List?> _icon(Directory project) async {
  Future<Uint8List?> read(String path) async {
    try {
      final file = File('${project.path}/$path');
      if (!await file.exists() || await file.length() > AppInfo.maxIconBytes) {
        return null;
      }
      final bytes = await file.readAsBytes();
      return bytes.length > 8 && bytes[0] == 0x89 && bytes[1] == 0x50
          ? bytes
          : null;
    } on Object catch (_) {
      return null;
    }
  }

  const set = 'ios/Runner/Assets.xcassets/AppIcon.appiconset';
  try {
    final contents = File('${project.path}/$set/Contents.json');
    if (await contents.exists()) {
      final json = jsonDecode(await contents.readAsString());
      final images = json is Map ? json['images'] : null;
      if (images is List) {
        final options = <(int, String)>[];
        for (final image in images) {
          if (image is! Map) continue;
          final file = image['filename'];
          final size = RegExp(r'^([0-9.]+)x').firstMatch('${image['size']}');
          final scale = RegExp(r'^(\d)x$').firstMatch('${image['scale']}');
          if (file is! String || size == null || scale == null) continue;
          final pixels =
              (double.parse(size.group(1)!) * int.parse(scale.group(1)!))
                  .round();
          // Not the huge store icon: it would not fit.
          if (pixels >= 120 && pixels <= 256) options.add((pixels, file));
        }
        options.sort(
          (a, b) => (a.$1 - 180).abs().compareTo((b.$1 - 180).abs()),
        );
        for (final (_, file) in options) {
          final bytes = await read('$set/$file');
          if (bytes != null) return bytes;
        }
      }
    }
  } on Object catch (_) {}
  for (final density in const ['xxxhdpi', 'xxhdpi', 'xhdpi']) {
    final bytes = await read(
      'android/app/src/main/res/mipmap-$density/ic_launcher.png',
    );
    if (bytes != null) return bytes;
  }
  return null;
}
