import 'package:dart_eval/dart_eval_bridge.dart';
import 'package:flutter/material.dart';
import 'package:flutter_eval/painting.dart';
import 'native_value.dart';

abstract final class InputBorders {
  static const library = 'package:flutter/src/material/input_border.dart';
  static const type = BridgeTypeRef(BridgeTypeSpec(library, 'InputBorder'));
  static const outline = BridgeTypeRef(
    BridgeTypeSpec(library, 'OutlineInputBorder'),
  );
  static const underline = BridgeTypeRef(
    BridgeTypeSpec(library, 'UnderlineInputBorder'),
  );
  static void configureForCompile(BridgeDeclarationRegistry registry) {
    registry.defineBridgeClass(
      const BridgeClassDef(
        BridgeClassType(type, isAbstract: true),
        constructors: {},
        getters: {
          'none': BridgeMethodDef(
            BridgeFunctionDef(returns: BridgeTypeAnnotation(type)),
            isStatic: true,
          ),
        },
        wrap: true,
      ),
    );
    for (final current in [outline, underline]) {
      registry.defineBridgeClass(
        BridgeClassDef(
          BridgeClassType(current, $extends: type),
          constructors: {
            '': BridgeConstructorDef(
              BridgeFunctionDef(
                returns: BridgeTypeAnnotation(current),
                namedParams: [
                  const BridgeParameter(
                    'borderSide',
                    BridgeTypeAnnotation($BorderSide.$type),
                    true,
                  ),
                  const BridgeParameter(
                    'borderRadius',
                    BridgeTypeAnnotation($BorderRadius.$type),
                    true,
                  ),
                  if (current == outline)
                    const BridgeParameter(
                      'gapPadding',
                      BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.double)),
                      true,
                    ),
                ],
              ),
            ),
          },
          wrap: true,
        ),
      );
    }
  }

  static void configureForRuntime(Runtime runtime) {
    runtime.registerBridgeFunc(
      library,
      'InputBorder.none*g',
      (_, _, _) => NativeValue(InputBorder.none, type),
    );
    runtime.registerBridgeFunc(
      library,
      'OutlineInputBorder.',
      (_, _, args) => NativeValue(
        OutlineInputBorder(
          borderSide: args[0]?.$value as BorderSide? ?? const BorderSide(),
          borderRadius:
              args[1]?.$value as BorderRadius? ??
              const BorderRadius.all(Radius.circular(4)),
          gapPadding: (args[2]?.$value as num?)?.toDouble() ?? 4,
        ),
        outline,
      ),
    );
    runtime.registerBridgeFunc(
      library,
      'UnderlineInputBorder.',
      (_, _, args) => NativeValue(
        UnderlineInputBorder(
          borderSide: args[0]?.$value as BorderSide? ?? const BorderSide(),
          borderRadius:
              args[1]?.$value as BorderRadius? ??
              const BorderRadius.vertical(top: Radius.circular(4)),
        ),
        underline,
      ),
    );
  }
}
