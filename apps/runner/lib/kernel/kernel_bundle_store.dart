import 'dart:io';
import 'package:zapbird_protocol/zapbird_protocol.dart';
import 'package:zapbird_runtime/zapbird_runtime.dart';

/// Opens the bytes of one bundle file, for example from the server.
typedef BundleFileOpener = Stream<List<int>> Function(BundleFile file);

/// Keeps downloaded bundle files by content and lays them out as the asset
/// directory the Flutter engine expects. A file that is already stored is not
/// downloaded again, so an edit that changes only the program sends only the
/// program.
final class KernelBundleStore {
  KernelBundleStore(this.root);
  final Directory root;
  final _layouts = <String, Directory>{};

  Directory get _objects => Directory('${root.path}/objects');
  Directory get _partial => Directory('${root.path}/partial');
  Directory get _bundles => Directory('${root.path}/bundles');

  /// Brings the bundle described by [manifest] onto disk and returns the
  /// directory to start the engine from. It holds `flutter_assets/` and an
  /// `Info.plist` that tells the iOS engine where the assets are.
  Future<Directory> prepare(
    KernelBundleManifest manifest,
    BundleFileOpener open, {
    void Function(int done, int total)? onProgress,
  }) async {
    if (!kernelBundleDigestMatches(manifest)) {
      throw StateError('The bundle digest does not match its files');
    }
    await _objects.create(recursive: true);
    await _partial.create(recursive: true);
    final missing = <BundleFile>[
      for (final file in _unique(manifest.files))
        if (!await _has(file)) file,
    ];
    final total = missing.fold<int>(0, (sum, file) => sum + file.size);
    var done = 0;
    for (final file in missing) {
      await _download(file, open, (bytes) {
        done += bytes;
        onProgress?.call(done, total);
      });
    }
    return _assemble(manifest);
  }

  Iterable<BundleFile> _unique(List<BundleFile> files) {
    final seen = <String>{};
    return files.where((file) => seen.add(file.digest));
  }

  File _object(BundleFile file) => File('${_objects.path}/${file.digest}');

  Future<bool> _has(BundleFile file) async {
    final stored = _object(file);
    return _verified(stored, file);
  }

  Future<void> _download(
    BundleFile file,
    BundleFileOpener open,
    void Function(int bytes) progress,
  ) async {
    final part = File('${_partial.path}/${file.digest}');
    final sink = part.openWrite();
    final digest = StreamingDigest();
    var length = 0;
    try {
      await for (final chunk in open(file)) {
        length += chunk.length;
        if (length > file.size) throw StateError('${file.path} is too large');
        digest.add(chunk);
        sink.add(chunk);
        progress(chunk.length);
      }
      await sink.close();
    } catch (_) {
      await sink.close().catchError((Object _) {});
      await _delete(part);
      rethrow;
    }
    if (length != file.size || digest.close() != file.digest) {
      await _delete(part);
      throw StateError('${file.path} does not match its digest');
    }
    await part.rename(_object(file).path);
  }

  Future<Directory> _assemble(KernelBundleManifest manifest) async {
    var directory =
        _layouts[manifest.digest] ??
        Directory('${_bundles.path}/${manifest.digest}');
    final done = File('${directory.path}/.complete');
    if (await done.exists() && await _layoutMatches(directory, manifest)) {
      return directory;
    }
    await _bundles.create(recursive: true);
    if (await directory.exists()) {
      directory = await _bundles.createTemp('${manifest.digest}-');
    }
    final assets = Directory('${directory.path}/flutter_assets');
    await assets.create(recursive: true);
    final base = assets.absolute.path;
    for (final file in manifest.files) {
      final target = File('$base/${file.path}');
      if (!target.absolute.path.startsWith('$base/')) {
        throw StateError('${file.path} would leave the bundle');
      }
      await target.parent.create(recursive: true);
      await _object(file).copy(target.path);
    }
    await File('${directory.path}/Info.plist').writeAsString(_plist);
    await File('${directory.path}/.complete').writeAsString('');
    _layouts[manifest.digest] = directory;
    return directory;
  }

  Future<bool> _verified(File stored, BundleFile file) async {
    try {
      if (await FileSystemEntity.type(stored.path, followLinks: false) !=
              FileSystemEntityType.file ||
          await stored.length() != file.size) {
        return false;
      }
      final digest = StreamingDigest();
      await for (final chunk in stored.openRead()) {
        digest.add(chunk);
      }
      return digest.close() == file.digest;
    } on FileSystemException {
      return false;
    }
  }

  Future<bool> _layoutMatches(
    Directory directory,
    KernelBundleManifest manifest,
  ) async {
    try {
      if (await File('${directory.path}/Info.plist').readAsString() != _plist) {
        return false;
      }
      for (final file in manifest.files) {
        if (!await _verified(
          File('${directory.path}/flutter_assets/${file.path}'),
          file,
        ))
          return false;
      }
      return true;
    } on FileSystemException {
      return false;
    }
  }

  /// Keeps the previous bundle until [launch] completes successfully.
  Future<void> activate(
    KernelBundleManifest manifest,
    Directory directory, {
    required Future<void> Function() launch,
  }) async {
    await launch();
    await _collect(manifest, directory);
    _layouts.removeWhere((digest, _) => digest != manifest.digest);
  }

  /// Removes stored files the current bundle does not use, and old bundles.
  Future<void> _collect(KernelBundleManifest manifest, Directory keep) async {
    final used = {for (final file in manifest.files) file.digest};
    await for (final entity in _objects.list()) {
      final name = entity.uri.pathSegments.last;
      if (!used.contains(name)) await _delete(entity);
    }
    await for (final entity in _partial.list()) {
      await _delete(entity);
    }
    await for (final entity in _bundles.list()) {
      if (entity.absolute.path != keep.absolute.path) await _delete(entity);
    }
  }

  Future<void> _delete(FileSystemEntity entity) async {
    try {
      await entity.delete(recursive: true);
    } on FileSystemException {}
  }

  static const _plist = '''<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>FLTAssetsPath</key>
	<string>flutter_assets</string>
</dict>
</plist>
''';
}
