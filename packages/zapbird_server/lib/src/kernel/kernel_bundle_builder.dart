import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:zapbird_protocol/zapbird_protocol.dart';
import 'package:zapbird_runtime/zapbird_runtime.dart';
import 'flutter_toolchain.dart';
import 'plugin_inventory.dart';

/// A compiled project on disk. Files are read by digest, so a bundle is only
/// valid while [directory] exists.
final class BuiltBundle {
  BuiltBundle(this.manifest, this.directory, this._paths);
  final KernelBundleManifest manifest;
  final Directory directory;
  final Map<String, String> _paths;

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

/// Compiles a Flutter project and describes the result as a bundle manifest.
final class KernelBundleBuilder {
  KernelBundleBuilder(this.toolchain, {Directory? workspace})
    : _workspace = workspace;
  final FlutterToolchain toolchain;
  final Directory? _workspace;

  /// Files the build writes that are not part of the program.
  static const _ignored = {'.last_build_id'};

  /// Builds [project]. When [kernel] is given it replaces the program the
  /// Flutter tool compiled, so the bundle matches the compiler that later
  /// produces incremental updates. [compileKernel] runs after the Flutter tool
  /// prepares assets and Dart plugin registration.
  Future<BuiltBundle> build(
    Directory project, {
    File? kernel,
    Future<File?> Function()? compileKernel,
  }) async {
    final flutter = await toolchain.describe();
    final parent = _workspace ?? Directory.systemTemp;
    final output = await parent.createTemp('zapbird_bundle_');
    try {
      await toolchain.buildBundle(project, output);
      final program = compileKernel == null ? kernel : await compileKernel();
      if (program != null) {
        await program.copy('${output.path}/${KernelBundleManifest.kernelPath}');
      }
      final plugins = await projectPlugins(project);
      await File(
        '${output.path}/${NativePluginManifest.bundlePath}',
      ).writeAsBytes(plugins.encode());
      return await _describe(output, flutter);
    } catch (_) {
      await output.delete(recursive: true).catchError((Object _) => output);
      rethrow;
    }
  }

  /// A copy of [previous] with a different program and the same assets.
  Future<BuiltBundle> replaceKernel(BuiltBundle previous, File kernel) async {
    final flutter = await toolchain.describe();
    final output = await (_workspace ?? Directory.systemTemp).createTemp(
      'zapbird_bundle_',
    );
    try {
      for (final file in previous.manifest.files) {
        if (file.path == KernelBundleManifest.kernelPath) continue;
        final target = File('${output.path}/${file.path}');
        await target.parent.create(recursive: true);
        await File('${previous.directory.path}/${file.path}').copy(target.path);
      }
      await kernel.copy('${output.path}/${KernelBundleManifest.kernelPath}');
      return await _describe(output, flutter);
    } catch (_) {
      await output.delete(recursive: true).catchError((Object _) => output);
      rethrow;
    }
  }

  Future<BuiltBundle> _describe(Directory output, FlutterBuild flutter) async {
    final files = <BundleFile>[];
    final paths = <String, String>{};
    await for (final entity in output.list(
      recursive: true,
      followLinks: false,
    )) {
      if (entity is Link) {
        throw StateError('The bundle contains a link: ${entity.path}');
      }
      if (entity is! File) continue;
      final relative = entity.path
          .substring(output.path.length + 1)
          .replaceAll(Platform.pathSeparator, '/');
      if (_ignored.contains(relative)) continue;
      final digest = (await sha256.bind(entity.openRead()).first).toString();
      final file = BundleFile.fromJson({
        'path': relative,
        'digest': digest,
        'size': await entity.length(),
      });
      files.add(file);
      paths.putIfAbsent(digest, () => relative);
    }
    if (files.isEmpty) throw StateError('The build produced no files');
    // Folders list in a different order on each system; the bundle and its
    // digest must not.
    files.sort((a, b) => a.path.compareTo(b.path));
    final manifest = KernelBundleManifest.fromJson({
      'schemaVersion': 1,
      'digest': kernelBundleDigest(files),
      'runtime': kernelProfile.toJson(),
      'flutter': {
        'version': flutter.version,
        'engine': flutter.engineRevision,
        'dart': flutter.dartVersion,
      },
      'files': [for (final file in files) file.toJson()],
    });
    return BuiltBundle(manifest, output, paths);
  }
}
