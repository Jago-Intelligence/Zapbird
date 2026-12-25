import 'dart:io';
import 'package:zapbird_protocol/zapbird_protocol.dart';
import 'package:zapbird_runtime/zapbird_runtime.dart';
import 'package:zapbird_transport/zapbird_transport.dart';

/// Does what a phone does after a scan: pairs with the pairing link given as
/// the first argument and downloads the build. With a project folder as the
/// second, it then edits `lib/main.dart` three times, the last putting the file
/// back as it was, and asks for the patch after each, as the phone does.
Future<void> main(List<String> args) async {
  final ticket = PairingLink.decode(args.first);
  final connection = RunnerConnection(ticket, bytecodeProfile);
  final clock = Stopwatch()..start();
  await connection.pair();
  stdout.writeln('Paired in ${clock.elapsedMilliseconds} ms');
  final download = await connection.fetch();
  stdout.writeln(
    'Got ${download.manifest.size} bytes in ${clock.elapsedMilliseconds} ms',
  );
  var failed = false;
  if (args.length > 1) {
    final main = File('${args[1]}/lib/main.dart');
    final original = main.readAsStringSync();
    final root = download.manifest.digest;
    var base = root;
    // The pause stands for the moment before the developer's first edit.
    await Future<void>.delayed(const Duration(seconds: 3));
    final edits = [
      original.replaceFirst('Flutter Demo Home Page', 'edit one'),
      original.replaceFirst('Flutter Demo Home Page', 'edit two'),
      original,
    ];
    for (var i = 0; i < edits.length; i++) {
      main.writeAsStringSync(edits[i]);
      final saved = Stopwatch()..start();
      // Asked at once, as the phone does; the server waits for the build.
      final verdict = await connection.patchVerdict(
        base,
        root,
        PatchFeature.all,
      );
      stdout.writeln(
        'edit ${i + 1}: ${verdict.runtimeType} ${saved.elapsedMilliseconds} ms after the save',
      );
      if (verdict is PatchAvailable) {
        base = verdict.patch.target;
      } else {
        failed = true;
      }
      await Future<void>.delayed(const Duration(seconds: 2));
    }
  }
  await connection.disconnect();
  exit(failed ? 2 : 0);
}
