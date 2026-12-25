import 'dart:typed_data';
import 'package:dart_eval/dart_eval_bridge.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_eval/widgets.dart';

$Value assetImage(List<$Value?> args, Map<String, Uint8List> assets) {
  final path = args[0]!.$value as String;
  final bytes = assets[path];
  if (bytes == null)
    throw StateError('Asset "$path" is not declared in pubspec.yaml.');
  final scale = (args[2]?.$value as num?)?.toDouble() ?? 1;
  if (!scale.isFinite || scale <= 0)
    throw StateError('Image scale must be positive.');
  return $Image.wrap(
    Image.memory(
      bytes,
      key: args[1]?.$value as Key?,
      scale: scale,
      width: (args[3]?.$value as num?)?.toDouble(),
      height: (args[4]?.$value as num?)?.toDouble(),
      color: args[5]?.$value as Color?,
      fit: args[6]?.$value as BoxFit?,
      alignment: args[7]?.$value as AlignmentGeometry? ?? Alignment.center,
      filterQuality: args[8]?.$value as FilterQuality? ?? FilterQuality.medium,
    ),
  );
}
