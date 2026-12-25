// A stand-in for the resident compiler, for tests of how the server talks to it.
// It follows the same protocol: a ready line, then one reply per request line.
// FAKE_MODE chooses how it behaves; FAKE_MARKER is a file shared by its runs.
import 'dart:convert';
import 'dart:io';

Future<void> main() async {
  final mode = Platform.environment['FAKE_MODE'] ?? 'ok';
  final marker = File(Platform.environment['FAKE_MARKER'] ?? '/nonexistent');
  stderr.writeln('worker args: ${Platform.executableArguments}');
  if (mode == 'silent-start') {
    await Future<void>.delayed(const Duration(minutes: 5));
    return;
  }
  stdout.writeln(jsonEncode({'ready': true, 'loadedLibraries': 1}));
  var served = 0;
  await for (final line
      in stdin.transform(utf8.decoder).transform(const LineSplitter())) {
    final request = jsonDecode(line) as Map<String, Object?>;
    final id = request['id'];
    served++;
    switch (mode) {
      case 'error':
        stdout.writeln(
          jsonEncode({
            'id': id,
            'ok': false,
            'messages': ['lib/main.dart:1:1: Error: boom', 'int x = "a";'],
          }),
        );
      case 'hang':
        await Future<void>.delayed(const Duration(minutes: 5));
      case 'fatal-once':
        if (!marker.existsSync()) {
          marker.writeAsStringSync('seen');
          stdout.writeln(
            jsonEncode({
              'id': id,
              'ok': false,
              'fatal': true,
              'messages': ['state lost'],
            }),
          );
          await stdout.flush();
          exit(70);
        }
        _ok(request, id, served);
      case 'fatal-always':
        stdout.writeln(
          jsonEncode({
            'id': id,
            'ok': false,
            'fatal': true,
            'messages': ['state lost'],
          }),
        );
        await stdout.flush();
        exit(70);
      case 'die-after-first':
        _ok(request, id, served);
        await stdout.flush();
        exit(0);
      default:
        _ok(request, id, served);
    }
  }
}

void _ok(Map<String, Object?> request, Object? id, int served) {
  File(request['output'] as String).writeAsStringSync(
    'module=${request['module']} served=$served changed=${request['changed']}',
  );
  stdout.writeln(jsonEncode({'id': id, 'ok': true, 'libraries': 1}));
}
