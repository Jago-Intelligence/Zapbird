import 'dart:io';
import 'package:dart_eval/dart_eval.dart';

void main(List<String> args) {
  if (args.length != 2)
    throw ArgumentError('Expected source and bytecode paths');
  final compiler = Compiler()..entrypoints.add('package:probe/main.dart');
  final program = compiler.compile({
    'probe': {'main.dart': File(args[0]).readAsStringSync()},
  });
  File(args[1]).writeAsBytesSync(program.write());
}
