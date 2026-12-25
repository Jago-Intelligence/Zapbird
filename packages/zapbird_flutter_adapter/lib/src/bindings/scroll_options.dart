import 'package:dart_eval/dart_eval_bridge.dart';
import 'package:flutter/widgets.dart';
import 'native_value.dart';

abstract final class ScrollOptions {
  static const library = 'package:flutter/src/widgets/scroll_physics.dart';
  static const type = BridgeTypeRef(BridgeTypeSpec(library, 'ScrollPhysics'));
  static const keyboardLibrary = 'package:flutter/src/widgets/scroll_view.dart';
  static const keyboardType = BridgeTypeRef(
    BridgeTypeSpec(keyboardLibrary, 'ScrollViewKeyboardDismissBehavior'),
  );
  static const constructors = <String, ScrollPhysics Function(ScrollPhysics?)>{
    'ScrollPhysics': _base,
    'ClampingScrollPhysics': _clamping,
    'BouncingScrollPhysics': _bouncing,
    'NeverScrollableScrollPhysics': _never,
    'AlwaysScrollableScrollPhysics': _always,
  };
  static ScrollPhysics _base(ScrollPhysics? parent) =>
      ScrollPhysics(parent: parent);
  static ScrollPhysics _clamping(ScrollPhysics? parent) =>
      ClampingScrollPhysics(parent: parent);
  static ScrollPhysics _bouncing(ScrollPhysics? parent) =>
      BouncingScrollPhysics(parent: parent);
  static ScrollPhysics _never(ScrollPhysics? parent) =>
      NeverScrollableScrollPhysics(parent: parent);
  static ScrollPhysics _always(ScrollPhysics? parent) =>
      AlwaysScrollableScrollPhysics(parent: parent);

  static void configureForCompile(BridgeDeclarationRegistry registry) {
    for (final name in constructors.keys) {
      final current = BridgeTypeRef(BridgeTypeSpec(library, name));
      registry.defineBridgeClass(
        BridgeClassDef(
          BridgeClassType(
            current,
            $extends: name == 'ScrollPhysics' ? null : type,
          ),
          constructors: {
            '': BridgeConstructorDef(
              BridgeFunctionDef(
                returns: BridgeTypeAnnotation(current),
                namedParams: [
                  const BridgeParameter(
                    'parent',
                    BridgeTypeAnnotation(type, nullable: true),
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
    registry.defineBridgeEnum(
      const BridgeEnumDef(keyboardType, values: ['manual', 'onDrag']),
    );
  }

  static void configureForRuntime(Runtime runtime) {
    for (final entry in constructors.entries) {
      final current = BridgeTypeRef(BridgeTypeSpec(library, entry.key));
      runtime.registerBridgeFunc(
        library,
        '${entry.key}.',
        (_, _, args) => NativeValue(
          entry.value(args[0]?.$value as ScrollPhysics?),
          current,
        ),
      );
    }
    runtime.registerBridgeEnumValues(
      keyboardLibrary,
      'ScrollViewKeyboardDismissBehavior',
      {
        'manual': NativeValue(
          ScrollViewKeyboardDismissBehavior.manual,
          keyboardType,
        ),
        'onDrag': NativeValue(
          ScrollViewKeyboardDismissBehavior.onDrag,
          keyboardType,
        ),
      },
    );
  }
}
