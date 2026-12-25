import 'dart:io';
import 'package:zapbird_server/zapbird_server.dart';

String startupErrorMessage(Object error) => switch (error) {
  ArgumentError() => '${error.message}\nRun zapbird --help for examples.',
  DevelopmentException() => error.message,
  SdkException() => error.message,
  BytecodeHostException() => error.message,
  FlutterCommandException() =>
    '${error.message}\nRun zapbird doctor --project <app-folder> to check your setup.',
  SocketException() =>
    'Could not bind the server address. If zapbird is already running in another terminal, stop it with Ctrl+C. Otherwise check that --host belongs to this computer and choose an unused --port.',
  FileSystemException() =>
    'Cannot access ${error.path ?? 'a required file'}. Check the project path and file permissions.',
  ProcessException() =>
    'Could not run ${error.executable}. Check that it is installed and available on PATH.',
  StateError() =>
    '${error.message}\nRun zapbird doctor --project <app-folder> for setup checks.',
  _ =>
    'Could not start Zapbird (${error.runtimeType}). Run zapbird doctor --project <app-folder>.',
};
