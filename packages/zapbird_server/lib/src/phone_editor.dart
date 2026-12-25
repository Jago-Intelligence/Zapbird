import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:zapbird_protocol/zapbird_protocol.dart';

import 'portable_path.dart';
import 'server_exception.dart';

/// Lets the phone read and change the Dart files of the project, and nothing else.
///
/// Only `.dart` files under `lib/` can be reached. A path is checked twice: by
/// its text, and by where it really leads, so a link inside the project cannot
/// lead out of it. A write must say which version of the file it started from,
/// so it cannot overwrite what was saved on the computer in the meantime.
final class PhoneEditor {
  PhoneEditor(this.root);

  final Directory root;

  Directory get _lib => Directory('${root.path}/lib');

  Future<FileListing> list() async {
    await _checkLib();
    final files = <EditableFile>[];
    if (!await _lib.exists()) return const FileListing([]);
    await for (final entity in _lib.list(recursive: true, followLinks: false)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      final relative =
          'lib/${portablePath(entity.path.substring(_lib.path.length + 1))}';
      if (!EditPaths.valid(relative)) continue;
      final size = await entity.length();
      if (size > EditLimits.maxFileBytes) continue;
      if (files.length >= EditLimits.maxFiles) break;
      final bytes = await entity.readAsBytes();
      files.add(EditableFile(relative, size, sha256.convert(bytes).toString()));
    }
    files.sort((a, b) => a.path.compareTo(b.path));
    return FileListing(files);
  }

  Future<FileContent> read(String path) async {
    final file = await _locate(path);
    if (!await file.exists()) throw const ServerException(404);
    if (await file.length() > EditLimits.maxFileBytes) {
      throw const ServerException(413);
    }
    final bytes = await file.readAsBytes();
    final String text;
    try {
      text = utf8.decode(bytes);
    } on FormatException {
      throw const ServerException(415);
    }
    return FileContent(path, text, sha256.convert(bytes).toString());
  }

  /// Writes happen one at a time. Two at once would check the same starting
  /// version, and the second would overwrite the first.
  Future<void> _turn = Future.value();
  var _counter = 0;

  Future<WriteResult> write(FileWrite request) {
    final done = _turn.then((_) => _write(request));
    _turn = done.then<void>((_) {}, onError: (Object _) {});
    return done;
  }

  Future<WriteResult> _write(FileWrite request) async {
    final file = await _locate(request.path);
    final exists = await file.exists();
    if (exists) {
      final current = sha256.convert(await file.readAsBytes()).toString();
      if (current != request.base) throw const ServerException(409);
    } else if (request.base.isNotEmpty) {
      throw const ServerException(409);
    }
    final bytes = utf8.encode(request.content);
    await file.parent.create(recursive: true);
    // A name of its own, so nothing else can be writing to it, and removed if
    // anything goes wrong so no half-written file is left in the project.
    final temporary = File(
      '${file.parent.path}/.zapbird_edit_${pid}_${++_counter}.tmp',
    );
    try {
      await temporary.writeAsBytes(bytes, flush: true);
      // The file may have been saved on the computer while this was written.
      if (exists) {
        final now = sha256.convert(await file.readAsBytes()).toString();
        if (now != request.base) throw const ServerException(409);
      } else if (await file.exists()) {
        throw const ServerException(409);
      }
      await temporary.rename(file.path);
    } finally {
      if (await temporary.exists()) await temporary.delete();
    }
    return WriteResult(sha256.convert(bytes).toString());
  }

  Future<File> _locate(String path) async {
    if (!EditPaths.valid(path)) throw const ServerException(400);
    await _checkLib();
    final file = File('${root.path}/$path');
    if (await FileSystemEntity.isLink(file.path)) {
      throw const ServerException(400);
    }
    final lib = await _lib.exists()
        ? await _lib.resolveSymbolicLinks()
        : _lib.path;
    var directory = file.parent;
    while (!await directory.exists()) {
      directory = directory.parent;
      if (directory.path.length <= root.path.length) {
        throw const ServerException(400);
      }
    }
    final real = await directory.resolveSymbolicLinks();
    if (real != lib && !real.startsWith('$lib${Platform.pathSeparator}')) {
      throw const ServerException(400);
    }
    return file;
  }

  Future<void> _checkLib() async {
    if (await FileSystemEntity.isLink(_lib.path)) {
      throw const ServerException(400);
    }
  }
}
