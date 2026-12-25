import 'dart:convert';
import 'package:dart_eval/dart_eval.dart';
import 'package:dart_eval/dart_eval_bridge.dart';

Compiler applicationCompiler(String bindings) {
  if (bindings.length > 2097152) throw ArgumentError('Bindings size');
  final data = (jsonDecode(bindings) as Map<Object?, Object?>)
      .cast<String, Object?>();
  final compiler = Compiler();
  for (final value
      in (data['classes'] as List<Object?>).cast<Map<Object?, Object?>>()) {
    compiler.defineBridgeClass(
      BridgeClassDef.fromJson(value.cast<String, dynamic>()),
    );
  }
  for (final value
      in (data['enums'] as List<Object?>).cast<Map<Object?, Object?>>()) {
    compiler.defineBridgeEnum(
      BridgeEnumDef.fromJson(value.cast<String, dynamic>()),
    );
  }
  for (final value
      in (data['functions'] as List<Object?>).cast<Map<Object?, Object?>>()) {
    compiler.defineBridgeTopLevelFunction(
      BridgeFunctionDeclaration.fromJson(value.cast<String, dynamic>()),
    );
  }
  for (final value
      in (data['sources'] as List<Object?>).cast<Map<Object?, Object?>>()) {
    compiler.addSource(
      DartSource(value['uri'] as String, value['source'] as String),
    );
  }
  for (final value
      in (data['exportedLibMappings'] as Map<Object?, Object?>).entries) {
    compiler.addExportedLibraryMapping(
      value.key as String,
      value.value as String,
    );
  }
  return compiler;
}
