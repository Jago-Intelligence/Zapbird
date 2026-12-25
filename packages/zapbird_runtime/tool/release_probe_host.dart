import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:dart_eval/dart_eval_bridge.dart';

Object? unwrap(Object? value) => value is $Value ? value.$reified : value;

Future<void> main(List<String> args) async {
  if (args.length != 1) throw ArgumentError('Expected one bytecode file');
  final bytes = File(args.single).readAsBytesSync();
  if (bytes.isEmpty || bytes.length > 1048576) {
    throw ArgumentError('Invalid probe size');
  }
  final runtime = Runtime(ByteData.sublistView(Uint8List.fromList(bytes)));
  var value = unwrap(runtime.executeLib('package:probe/main.dart', 'main'));
  if (value is Future) value = unwrap(await value);
  stdout.writeln(
    jsonEncode({
      'product': const bool.fromEnvironment('dart.vm.product'),
      'value': value,
    }),
  );
}
