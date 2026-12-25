import 'dart:io';
import 'package:zapbird_cli/zapbird_cli.dart';

Future<void> main(List<String> args) async {
  // A Windows upgrade leaves the old program behind; this removes it.
  SelfUpdate.cleanUp();
  exitCode = await ZapbirdCli().run(args);
}
