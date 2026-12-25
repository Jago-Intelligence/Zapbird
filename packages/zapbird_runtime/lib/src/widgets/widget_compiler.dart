import 'dart:convert';
import 'dart:typed_data';
import 'package:dart_eval/dart_eval.dart';
import '../application/binding_compiler.dart';
import '../application/project_limits.dart';
import 'widget_plugin.dart';

Uint8List compilePreview(
  String source,
  String packageName, {
  String? bindings,
}) {
  return compileProject({'main.dart': source}, packageName, bindings: bindings);
}

Uint8List compileProject(
  Map<String, String> sources,
  String packageName, {
  String entrypoint = 'main.dart',
  String? bindings,
  Map<String, Map<String, String>> dependencies = const {},
}) {
  final packages = {packageName: sources, ...dependencies};
  if (dependencies.containsKey(packageName) ||
      packages.length > 16 ||
      packages.keys.any(
        (name) =>
            {'flutter', 'flutter_eval', 'dart_eval'}.contains(name) ||
            !RegExp(r'^[a-z][a-z0-9_]{0,63}$').hasMatch(name),
      ) ||
      sources.isEmpty ||
      !sources.containsKey(entrypoint) ||
      packages.values.any((files) => files.isEmpty) ||
      packages.values.fold<int>(0, (count, files) => count + files.length) >
          ProjectLimits.files ||
      packages.values
          .expand((files) => files.entries)
          .any(
            (entry) =>
                !safeProjectPath(entry.key) ||
                !entry.key.endsWith('.dart') ||
                utf8.encode(entry.value).length > ProjectLimits.fileBytes,
          ) ||
      packages.values
              .expand((files) => files.values)
              .fold<int>(0, (size, text) => size + utf8.encode(text).length) >
          ProjectLimits.sourceBytes) {
    throw ArgumentError(
      'Project source paths or sizes are outside the preview limits.',
    );
  }
  final compiler = bindings == null
      ? (Compiler()..addPlugin(WidgetPlugin()))
      : applicationCompiler(bindings);
  compiler.entrypoints.add('package:$packageName/$entrypoint');
  final program = compiler.compile(packages);
  return Uint8List.fromList(program.write());
}
