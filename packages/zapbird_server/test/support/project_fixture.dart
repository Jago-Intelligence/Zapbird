import 'dart:convert';
import 'dart:io';

Future<Directory> projectFixture(
  Map<String, String> files, {
  bool application = false,
  String entrypoint = 'lib/main.dart',
}) async {
  final directory = await Directory.systemTemp.createTemp('zapbird_files_');
  await File('${directory.path}/app.json').writeAsString(
    jsonEncode({
      'schemaVersion': 1,
      'name': 'demo',
      'entrypoint': entrypoint,
      'capabilities': application ? ['flutter.ui'] : <String>[],
    }),
  );
  for (final entry in files.entries) {
    final file = File('${directory.path}/${entry.key}');
    await file.parent.create(recursive: true);
    await file.writeAsString(entry.value);
  }
  return directory;
}
