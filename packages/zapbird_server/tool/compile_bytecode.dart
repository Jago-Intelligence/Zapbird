// Compiles Flutter projects to bytecode against a prepared runner host and
// reports each result, without starting a server.
//
//   dart run tool/compile_bytecode.dart /path/to/host ../../examples/demoapp ...
import 'dart:io';
import 'package:zapbird_server/zapbird_server.dart';

Future<void> main(List<String> arguments) async {
  var args = arguments;
  final all = args.contains('--all');
  final saveTo = args
      .where((arg) => arg.startsWith('--save-to='))
      .map((arg) => arg.substring('--save-to='.length))
      .firstOrNull;
  args = [
    for (final arg in args)
      if (arg != '--all' && !arg.startsWith('--save-to=')) arg,
  ];
  if (args.length < 2) {
    stderr.writeln(
      'Usage: compile_bytecode.dart [--all] [--save-to=dir] <host folder> <project>...',
    );
    exitCode = 64;
    return;
  }
  final BytecodeHost host;
  try {
    host = await BytecodeHost.open(Directory(args.first));
  } on BytecodeHostException catch (error) {
    stderr.writeln('Host: ${error.message}');
    exitCode = 1;
    return;
  }
  stdout.writeln(
    'Host ${host.digest.substring(0, 12)} · '
    '${host.bundled.entries.map((e) => '${e.key} ${e.value}').join(', ')}',
  );
  final compiler = PinnedBytecodeCompiler(
    host,
    maxDiagnostics: all ? 1000 : 12,
  );
  var failed = 0;
  for (final path in args.skip(1)) {
    final project = Directory(path);
    final work = await Directory.systemTemp.createTemp('zapbird_compile_');
    final name = path.split('/').where((part) => part.isNotEmpty).last;
    final timer = Stopwatch()..start();
    try {
      final bytes = await compiler.compile(
        project: Directory(await project.resolveSymbolicLinks()),
        package: name,
        work: work,
        module: 'm${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}',
      );
      stdout.writeln(
        '$name: compiled ${bytes.length} bytes in ${timer.elapsedMilliseconds} ms',
      );
      if (saveTo != null) {
        await File('$saveTo/$name.bytecode').writeAsBytes(bytes);
      }
      timer.reset();
      final assets = await const FlutterProjectAssetBuilder(
        FlutterCommandToolchain(),
      ).build(Directory(await project.resolveSymbolicLinks()), work);
      final size = assets.manifest.files.fold<int>(0, (sum, f) => sum + f.size);
      stdout.writeln(
        '  assets: ${assets.manifest.files.length} files, $size bytes in '
        '${timer.elapsedMilliseconds} ms',
      );
    } on FlutterCommandException catch (error) {
      failed++;
      stdout.writeln('$name: assets failed\n  ${error.message}');
    } on BytecodeCompileException catch (error) {
      failed++;
      final lines = error.message.split('\n');
      stdout.writeln('$name: blocked');
      for (final line in all ? lines : lines.take(8)) {
        stdout.writeln('  $line');
      }
    } finally {
      await work.delete(recursive: true);
    }
  }
  exitCode = failed == 0 ? 0 : 1;
}
