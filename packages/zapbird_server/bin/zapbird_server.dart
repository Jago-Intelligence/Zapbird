import 'dart:io';
import 'package:zapbird_server/zapbird_server.dart';

Future<void> main(List<String> args) async {
  try {
    await runDevelopmentServer(args);
  } catch (_) {
    stderr.writeln(
      'Zapbird could not start. Check project, local address, port and OpenSSL.',
    );
    exitCode = 1;
  }
}
