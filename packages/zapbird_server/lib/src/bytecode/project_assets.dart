import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:zapbird_protocol/zapbird_protocol.dart';
import 'package:zapbird_runtime/zapbird_runtime.dart';
import '../kernel/flutter_toolchain.dart';

/// What the server offers of a project's assets.
abstract interface class AssetBundleSource {
  /// The current assets, or null before the first build succeeds.
  Future<AssetBundleManifest?> currentAssets();

  /// The content of one asset file of the current bundle.
  Stream<List<int>> openAsset(String digest);
}

/// A project's assets on disk, addressed by content. The files are only valid
/// while [directory] exists.
final class ProjectAssets {
  ProjectAssets._(this.manifest, this.directory, this._paths);
  final AssetBundleManifest manifest;
  final Directory directory;
  final Map<String, String> _paths;

  /// What the Flutter tool writes that is not an asset: build bookkeeping,
  /// legal notices, shaders compiled for another platform and the native-assets
  /// manifest. The runner has its own, and a debug program would not run anyway.
  /// The Material icon font is in every runner, and 1.6 MB in every project.
  static bool _skipped(String path) =>
      path == '.last_build_id' ||
      path == 'fonts/MaterialIcons-Regular.otf' ||
      path == 'NOTICES.Z' ||
      path == 'NativeAssetsManifest.json' ||
      path == 'kernel_blob.bin' ||
      path == 'vm_snapshot_data' ||
      path == 'isolate_snapshot_data' ||
      path.startsWith('shaders/');

  /// Describes the files in [directory] as an asset bundle.
  static Future<ProjectAssets> describe(Directory directory) async {
    final files = <BundleFile>[];
    final paths = <String, String>{};
    await for (final entity in directory.list(
      recursive: true,
      followLinks: false,
    )) {
      if (entity is Link) {
        throw StateError('The assets contain a link: ${entity.path}');
      }
      if (entity is! File) continue;
      final relative = entity.path
          .substring(directory.path.length + 1)
          .replaceAll(Platform.pathSeparator, '/');
      if (_skipped(relative)) continue;
      final digest = (await sha256.bind(entity.openRead()).first).toString();
      files.add(
        BundleFile.fromJson({
          'path': relative,
          'digest': digest,
          'size': await entity.length(),
        }),
      );
      paths.putIfAbsent(digest, () => relative);
    }
    files.sort((a, b) => a.path.compareTo(b.path));
    final manifest = AssetBundleManifest.fromJson({
      'schemaVersion': 1,
      'digest': kernelBundleDigest(files),
      'files': [for (final file in files) file.toJson()],
    });
    return ProjectAssets._(manifest, directory, paths);
  }

  File? fileFor(String digest) {
    final path = _paths[digest];
    return path == null ? null : File('${directory.path}/$path');
  }

  Future<void> delete() async {
    try {
      await directory.delete(recursive: true);
    } on FileSystemException {}
  }
}

/// Builds the assets of a project.
abstract interface class ProjectAssetBuilder {
  /// Builds [project]'s assets into a new folder inside [work].
  Future<ProjectAssets> build(Directory project, Directory work);
}

/// Uses the Flutter tool, which knows the project's pubspec and its packages'
/// assets. The bundle is built for Android because an iOS one needs Xcode's SDK
/// to run the build hooks of some packages; the assets are the same.
final class FlutterProjectAssetBuilder implements ProjectAssetBuilder {
  const FlutterProjectAssetBuilder(this.toolchain);
  final FlutterCommandToolchain toolchain;

  @override
  Future<ProjectAssets> build(Directory project, Directory work) async {
    final output = await work.createTemp('assets_');
    try {
      await toolchain.buildAssets(project, output);
      return await ProjectAssets.describe(output);
    } catch (_) {
      await output.delete(recursive: true).catchError((Object _) => output);
      rethrow;
    }
  }
}
