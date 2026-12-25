import 'dart:io';

import '../portable_path.dart';
import 'bytecode_compiler.dart';

/// A `FirebaseOptions` in a project whose API key iOS would reject by crashing.
///
/// Firebase on iOS raises an exception, not an error a project can catch, when the API
/// key is not 39 characters of letters, digits, `-` or `_` starting with `A`. That
/// closes the whole runner. A key from the Firebase console always has that shape, so
/// a key that does not is a typo or a placeholder, and it is found here first.
final class UnsafeFirebaseOptions extends BytecodeCompileException {
  UnsafeFirebaseOptions(this.places)
    : super(
        'A FirebaseOptions in this project has an API key iOS would crash on:\n'
        '${places.map((p) => '  $p').join('\n')}\n'
        'A real key is 39 characters, starts with "A" and has only letters, digits, "-" '
        'and "_". Copy it from the Firebase console, from the iOS app\'s settings.',
      );
  final List<String> places;
}

final _options = RegExp(r'FirebaseOptions\s*\(');
final _apiKey = RegExp(r'''apiKey\s*:\s*(['"])(.*?)\1''', dotAll: false);
final _valid = RegExp(r'^A[A-Za-z0-9_-]{38}$');

/// Looks in the project's Dart code for `FirebaseOptions(apiKey: '…')` with a key of
/// the wrong shape. Keys that are not written out in the code, such as one read from
/// a define, cannot be checked here.
Future<List<String>> badFirebaseKeys(Directory project) async {
  final found = <String>[];
  final root = project.absolute.path;
  final lib = Directory('$root/lib');
  if (!await lib.exists()) return found;
  await for (final entity in lib.list(recursive: true, followLinks: false)) {
    if (entity is! File || !entity.path.endsWith('.dart')) continue;
    if (await entity.length() > 1024 * 1024) continue;
    final String text;
    try {
      text = await entity.readAsString();
    } on FormatException {
      continue;
    }
    for (final start in _options.allMatches(text)) {
      final window = text.substring(
        start.end,
        (start.end + 800).clamp(0, text.length),
      );
      final key = _apiKey.firstMatch(window);
      if (key == null || _valid.hasMatch(key.group(2)!)) continue;
      final line = '\n'.allMatches(text.substring(0, start.start)).length + 1;
      found.add(
        '${portablePath(entity.path.substring(root.length + 1))}:$line',
      );
    }
  }
  return found;
}
