import 'dart:io';
import 'dart:typed_data';

import 'package:zapbird_runtime/zapbird_runtime.dart';
import 'package:zapbird_transport/zapbird_transport.dart';

import '../portable_path.dart';
import 'project_issue.dart';

Future<Uint8List> readProjectFile(
  String root,
  String relative,
  int limit,
) async {
  if (!safeProjectPath(relative))
    throw ProjectIssue('Invalid project path: $relative.');
  try {
    final canonicalRoot = await Directory(root).resolveSymbolicLinks();
    final path = await File('$root/$relative').resolveSymbolicLinks();
    if (!path.startsWith('$canonicalRoot${Platform.pathSeparator}')) {
      throw ProjectIssue('$relative points outside this project.');
    }
    if (relative.startsWith('lib/') &&
        !(relativeTo(path, canonicalRoot)?.startsWith('lib/') ?? false)) {
      throw ProjectIssue(
        '$relative points outside its package lib/ directory.',
      );
    }
    return await readBounded(File(path).openRead(), limit);
  } on FileSystemException {
    throw ProjectIssue('Cannot read $relative. Check that the file exists.');
  }
}
