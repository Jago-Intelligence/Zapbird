import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';
import 'package:zapbird_protocol/zapbird_protocol.dart';
import 'package:zapbird_runtime/zapbird_runtime.dart';

/// The assets of the running project, held in memory.
///
/// A project reads its images, data files and fonts through Flutter's asset
/// loading, which only knows the runner's own bundle. These are served in front of
/// it while the project runs.
final class ProjectAssets {
  ProjectAssets(Map<String, Uint8List> files, {this.digest})
    : _files = Map.unmodifiable(files);

  /// The digest of the manifest these were downloaded for, if they were.
  final String? digest;
  final Map<String, Uint8List> _files;
  Iterable<String> get keys => _files.keys;
  int get length => _files.length;
  Uint8List? operator [](String key) => _files[key];

  /// Downloads and checks every file of [manifest]. A file with the wrong size or
  /// digest, or a manifest that does not match its digest, is refused.
  static Future<ProjectAssets> download(
    AssetBundleManifest manifest,
    Stream<List<int>> Function(BundleFile file) open, {
    void Function(int done, int total)? onProgress,
  }) async {
    if (kernelBundleDigest(manifest.files) != manifest.digest) {
      throw const FormatException(
        'The asset manifest does not match its digest',
      );
    }
    final total = manifest.files.fold<int>(0, (sum, file) => sum + file.size);
    final files = <String, Uint8List>{};
    final byDigest = <String, Uint8List>{};
    var done = 0;
    for (final file in manifest.files) {
      // The same content under two names is fetched once.
      var bytes = byDigest[file.digest];
      if (bytes == null) {
        final builder = BytesBuilder(copy: false);
        final digest = StreamingDigest();
        await for (final chunk in open(file)) {
          builder.add(chunk);
          digest.add(chunk);
          if (builder.length > file.size) {
            throw const FormatException('An asset is larger than announced');
          }
        }
        bytes = builder.takeBytes();
        if (bytes.length != file.size || digest.close() != file.digest) {
          throw const FormatException('An asset does not match its digest');
        }
        byDigest[file.digest] = bytes;
      }
      files[file.path] = bytes;
      done += file.size;
      onProgress?.call(done, total);
    }
    return ProjectAssets(files, digest: manifest.digest);
  }

  /// The families the project's `FontManifest.json` names and the files to load
  /// for each, leaving out the fonts every runner has.
  Map<String, List<Uint8List>> fonts() {
    final manifest = _files['FontManifest.json'];
    if (manifest == null) return const {};
    final Object? json;
    try {
      json = jsonDecode(utf8.decode(manifest));
    } on FormatException {
      return const {};
    }
    final result = <String, List<Uint8List>>{};
    if (json is! List) return result;
    for (final entry in json) {
      if (entry is! Map || entry['family'] is! String) continue;
      final family = entry['family'] as String;
      if (_runnerFonts.contains(family) || entry['fonts'] is! List) continue;
      for (final font in entry['fonts'] as List) {
        final asset = font is Map ? font['asset'] : null;
        final bytes = asset is String ? _files[asset] : null;
        if (bytes != null) result.putIfAbsent(family, () => []).add(bytes);
      }
    }
    return result;
  }

  static const _runnerFonts = {'MaterialIcons'};
}

/// The assets that Flutter's asset loading looks at first. Set while a project
/// runs, and cleared when it ends.
abstract final class ProjectAssetOverlay {
  static ProjectAssets? active;

  /// The manifests describe a bundle as a whole. The runner keeps its own, so the
  /// project's are only used through its own [ProjectAssetBundle].
  static const _bundleLevel = {
    'AssetManifest.bin',
    'AssetManifest.json',
    'FontManifest.json',
  };

  /// The bytes of an asset the project has under [key], if it has one.
  static Uint8List? lookup(String key) =>
      _bundleLevel.contains(key) ? null : active?[key];

  /// Makes [next] the project's assets and drops what was cached from the last
  /// project, so the new one never reads the old one's data.
  static void replace(ProjectAssets? next) {
    final previous = active;
    active = next;
    final bundle = rootBundle;
    if (bundle is CachingAssetBundle) {
      for (final key in [...?previous?.keys, ...?next?.keys]) {
        bundle.evict(key);
      }
    }
    PaintingBinding.instance.imageCache.clear();
    PaintingBinding.instance.imageCache.clearLiveImages();
  }

  static final _loadedFonts = <String, String>{};

  /// Forgets which fonts were registered. Only for tests.
  static void forgetFonts() => _loadedFonts.clear();

  /// Registers the project's fonts with the engine. The engine keeps every font
  /// it is given, so a font whose content was registered already is not given
  /// again on the next save.
  static Future<int> loadFonts(
    ProjectAssets assets, {
    Future<void> Function(String family, List<Uint8List> files)? register,
  }) async {
    var registered = 0;
    for (final entry in assets.fonts().entries) {
      final digest = StreamingDigest();
      for (final bytes in entry.value) {
        digest.add(bytes);
        digest.add(utf8.encode('|${bytes.length};'));
      }
      final identity = digest.close();
      if (_loadedFonts[entry.key] == identity) continue;
      if (register != null) {
        await register(entry.key, entry.value);
      } else {
        final loader = FontLoader(entry.key);
        for (final bytes in entry.value) {
          loader.addFont(Future.value(ByteData.sublistView(bytes)));
        }
        await loader.load();
      }
      _loadedFonts[entry.key] = identity;
      registered++;
    }
    return registered;
  }
}

/// An asset bundle that serves a project's assets and leaves everything else to
/// [fallback]. Widgets inside the project use it through `DefaultAssetBundle`.
final class ProjectAssetBundle extends CachingAssetBundle {
  ProjectAssetBundle(this.assets, this.fallback);
  final ProjectAssets assets;
  final AssetBundle fallback;

  @override
  Future<ByteData> load(String key) {
    final bytes = assets[key];
    if (bytes != null) return Future.value(ByteData.sublistView(bytes));
    return fallback.load(key);
  }

  @override
  Future<ui.ImmutableBuffer> loadBuffer(String key) {
    final bytes = assets[key];
    if (bytes != null) return ui.ImmutableBuffer.fromUint8List(bytes);
    return fallback.loadBuffer(key);
  }
}

/// Answers `flutter/assets` from the project's assets, so code that reads
/// `rootBundle` directly finds them too. Everything else goes on unchanged.
final class AssetOverlayMessenger implements BinaryMessenger {
  const AssetOverlayMessenger(this._inner);
  final BinaryMessenger _inner;

  @override
  Future<void> handlePlatformMessage(
    String channel,
    ByteData? data,
    ui.PlatformMessageResponseCallback? callback,
  ) =>
      // ignore: deprecated_member_use
      _inner.handlePlatformMessage(channel, data, callback);

  @override
  Future<ByteData?>? send(String channel, ByteData? message) {
    if (channel == 'flutter/assets' && message != null) {
      final key = Uri.decodeFull(
        utf8.decode(
          message.buffer.asUint8List(
            message.offsetInBytes,
            message.lengthInBytes,
          ),
        ),
      );
      final bytes = ProjectAssetOverlay.lookup(key);
      if (bytes != null) return Future.value(ByteData.sublistView(bytes));
    }
    return _inner.send(channel, message);
  }

  @override
  void setMessageHandler(String channel, MessageHandler? handler) =>
      _inner.setMessageHandler(channel, handler);
}
