import 'dart:convert';
import 'dart:io';
import 'package:path_provider/path_provider.dart';

class RecentProjectStore {
  RecentProjectStore({Future<Directory> Function()? directory})
    : _directory = directory ?? getApplicationSupportDirectory;
  final Future<Directory> Function() _directory;
  static const limit = 10;
  static bool validName(Object? name) =>
      name is String &&
      name.trim().isNotEmpty &&
      name.length <= 128 &&
      !RegExp(r'[\x00-\x1f\x7f]').hasMatch(name);
  Future<List<String>> load() async {
    try {
      final file = File('${(await _directory()).path}/recent_projects.json');
      if (!await file.exists() || await file.length() > 32 * 1024) return [];
      final data = jsonDecode(await file.readAsString());
      if (data is! Map || data['version'] != 1 || data['projects'] is! List)
        return [];
      return (data['projects'] as List)
          .where(validName)
          .cast<String>()
          .toSet()
          .take(limit)
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<bool> save(List<String> projects) async {
    File? temporary;
    try {
      final directory = await _directory();
      await directory.create(recursive: true);
      final file = File('${directory.path}/recent_projects.json');
      temporary = File('${file.path}.tmp');
      await temporary.writeAsString(
        jsonEncode({
          'version': 1,
          'projects': projects.where(validName).toSet().take(limit).toList(),
        }),
        flush: true,
      );
      await temporary.rename(file.path);
      return true;
    } catch (_) {
      return false;
    } finally {
      try {
        if (temporary != null && await temporary.exists())
          await temporary.delete();
      } catch (_) {}
    }
  }
}
