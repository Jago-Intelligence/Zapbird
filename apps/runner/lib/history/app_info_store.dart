import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:zapbird_protocol/zapbird_protocol.dart';

/// What recent projects call themselves, kept between launches so the list shows
/// each one's name and icon even while its computer is off. Only what the
/// computer sent is kept, and a few projects at most.
final class AppInfoStore {
  static const limit = 12;

  Future<File?> _file() async {
    try {
      final directory = await getApplicationSupportDirectory();
      return File('${directory.path}/app_info.json');
    } on Object {
      return null;
    }
  }

  Future<Map<String, AppInfo>> load() async {
    try {
      final file = await _file();
      if (file == null ||
          !await file.exists() ||
          await file.length() > limit * AppInfo.maxMessageBytes) {
        return {};
      }
      final json = jsonDecode(await file.readAsString());
      if (json is! Map) return {};
      final result = <String, AppInfo>{};
      for (final entry in json.entries) {
        try {
          result['${entry.key}'] = AppInfo.fromJson(entry.value);
        } on Object {
          // One that no longer reads is left out.
        }
      }
      return result;
    } on Object {
      return {};
    }
  }

  Future<void> save(Map<String, AppInfo> infos) async {
    try {
      final file = await _file();
      if (file == null) return;
      await file.parent.create(recursive: true);
      await file.writeAsString(
        jsonEncode({for (final e in infos.entries) e.key: e.value.toJson()}),
        flush: true,
      );
    } on Object {
      // Only the names and icons are lost on the next launch.
    }
  }
}
