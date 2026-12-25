import 'dart:typed_data';
import 'package:dart_eval/dart_eval_bridge.dart';
import 'package:dart_eval/stdlib/core.dart';
import 'asset_image.dart';
import 'bindings/keyboard_values.dart';

final class RestrictedFlutterRuntime extends Runtime {
  RestrictedFlutterRuntime(
    ByteData bytes, {
    Map<String, Uint8List> assets = const {},
  }) : _assets = Map.unmodifiable(assets),
       super(bytes);
  final Map<String, Uint8List> _assets;
  @override
  void registerBridgeFunc(
    String library,
    String name,
    EvalCallableFunc fn, {
    bool isBridge = false,
  }) {
    if (library == 'package:flutter/src/widgets/image.dart' &&
        name == 'Image.asset') {
      super.registerBridgeFunc(
        library,
        name,
        (runtime, target, args) => assetImage(args, _assets),
        isBridge: isBridge,
      );
      return;
    }
    if (library == 'package:flutter/src/widgets/basic.dart' &&
        name == 'Expanded.') {
      super.registerBridgeFunc(library, name, (runtime, target, args) {
        final values = List<$Value?>.of(args);
        values[1] ??= $int(1);
        return fn(runtime, target, values);
      }, isBridge: isBridge);
      return;
    }
    final flutter =
        library.startsWith('package:flutter/') || library == 'dart:ui';
    final blocked =
        flutter &&
        ((library.contains('services') &&
                !keyboardValueAllowed(library, name)) ||
            library.contains('image') ||
            library.contains('asset') ||
            library.contains('network') ||
            name.contains('Image') ||
            name.contains('Asset') ||
            name.contains('Channel') ||
            name.contains('Clipboard'));
    super.registerBridgeFunc(
      library,
      name,
      blocked
          ? (runtime, target, args) =>
                throw StateError('Native API unavailable in Flutter preview')
          : fn,
      isBridge: isBridge,
    );
  }
}
