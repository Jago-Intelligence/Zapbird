import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'package:zapbird_runtime/zapbird_runtime.dart';
import 'package:zapbird_server/src/project/source_graph.dart';

Future<void> main(List<String> args) async {
  if (args.length != 1) throw ArgumentError('Expected output JSON path');
  final root = Directory.fromUri(Platform.script.resolve('../../../'));
  final bindingsUri = await Isolate.resolvePackageUri(
    Uri.parse('package:zapbird_runtime/src/application/bindings.json'),
  );
  final bindings = await File.fromUri(bindingsUri!).readAsString();
  final control = await compilePreviewBounded(
    await File(
      '${root.path}/packages/zapbird_flutter_adapter/test/fixtures/counter.dart.txt',
    ).readAsString(),
    'demo',
    bindings: bindings,
  );
  final results = <Map<String, Object?>>[];
  for (final name in ['native_preview']) {
    var stage = 'source-loading';
    try {
      final path = await Directory(
        '${root.path}/examples/$name',
      ).resolveSymbolicLinks();
      final graph = await SourceGraph.read(path, name, 'lib/main.dart', 'main');
      stage = 'bytecode-compilation';
      final bytes = await compileProjectBounded(
        graph.sources,
        name,
        entrypoint: graph.entrypoint,
        bindings: bindings,
        dependencies: graph.dependencies,
      );
      results.add({
        'project': name,
        'status': 'compiled',
        'bytecodeBytes': bytes.length,
      });
    } catch (error) {
      final message = error.toString().replaceAll(root.path, '<repo>');
      results.add({
        'project': name,
        'status': 'blocked',
        'stage': stage,
        'diagnostic': message.length > 1000
            ? message.substring(0, 1000)
            : message,
      });
    }
  }
  final report = {
    'candidate': applicationProfile.toJson(),
    'dartVersion': Platform.version.split(' ').first,
    'controlBytecodeBytes': control.length,
    'scope': 'existing source loader and interpreter compiler',
    'sourceRewritten': false,
    'flutterExecutionTested': false,
    'releaseDeviceTested': false,
    'results': results,
  };
  final output = File(args.single);
  await output.parent.create(recursive: true);
  await output.writeAsString(
    '${const JsonEncoder.withIndent('  ').convert(report)}\n',
  );
  stdout.writeln(
    'Interpreter source audit: ${results.where((row) => row['status'] == 'compiled').length}/${results.length} compiled.',
  );
  exitCode = results.any((row) => row['status'] != 'compiled') ? 1 : 0;
}
