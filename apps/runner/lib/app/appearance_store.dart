import 'dart:io';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

final class AppearanceStore {
  Future<ThemeMode?> load() async {
    try {
      final directory = await getApplicationSupportDirectory();
      final file = File('${directory.path}/appearance');
      if (!await file.exists() || await file.length() > 32) return null;
      return ThemeMode.values.byName((await file.readAsString()).trim());
    } catch (_) {
      return null;
    }
  }

  Future<void> save(ThemeMode mode) async {
    try {
      final directory = await getApplicationSupportDirectory();
      await directory.create(recursive: true);
      await File(
        '${directory.path}/appearance',
      ).writeAsString(mode.name, flush: true);
    } catch (_) {}
  }
}
