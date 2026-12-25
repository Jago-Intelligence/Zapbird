import 'package:dart_eval/dart_eval_bridge.dart';
import 'package:flutter/widgets.dart';
import 'native_value.dart';

abstract final class TextOptions {
  static const type = BridgeTypeRef(BridgeTypeSpec('dart:ui', 'TextAlign'));
  static void configureForCompile(BridgeDeclarationRegistry registry) {
    registry.defineBridgeEnum(
      const BridgeEnumDef(
        type,
        values: ['left', 'right', 'center', 'justify', 'start', 'end'],
      ),
    );
  }

  static void configureForRuntime(Runtime runtime) {
    runtime.registerBridgeEnumValues('dart:ui', 'TextAlign', {
      for (final value in TextAlign.values)
        value.name: NativeValue(value, type),
    });
  }
}
