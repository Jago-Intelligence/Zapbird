import 'dart:async';
import 'dart:isolate';
import 'dart:typed_data';
import 'widget_compiler.dart';

Future<Uint8List> compilePreviewBounded(
  String source,
  String name, {
  String? bindings,
}) async {
  return compileProjectBounded({'main.dart': source}, name, bindings: bindings);
}

Future<Uint8List> compileProjectBounded(
  Map<String, String> sources,
  String name, {
  String entrypoint = 'main.dart',
  String? bindings,
  Map<String, Map<String, String>> dependencies = const {},
}) async {
  final result = ReceivePort();
  Isolate? worker;
  try {
    worker = await Isolate.spawn(_compile, [
      result.sendPort,
      Map<String, String>.from(sources),
      name,
      bindings ?? '',
      entrypoint,
      dependencies,
    ]);
    final value = await result.first.timeout(const Duration(seconds: 10));
    if (value is! Uint8List) {
      throw StateError(value is String ? value : 'Preview compilation failed');
    }
    return value;
  } finally {
    worker?.kill(priority: Isolate.immediate);
    result.close();
  }
}

void _compile(List<Object> args) {
  final reply = args[0] as SendPort;
  try {
    reply.send(
      compileProject(
        args[1] as Map<String, String>,
        args[2] as String,
        bindings: (args[3] as String).isEmpty ? null : args[3] as String,
        entrypoint: args[4] as String,
        dependencies: args[5] as Map<String, Map<String, String>>,
      ),
    );
  } catch (error) {
    final message = error.toString().replaceAll(
      RegExp(r'[\x00-\x1f\x7f-\x9f]'),
      ' ',
    );
    reply.send(message.length > 2000 ? message.substring(0, 2000) : message);
  }
}
