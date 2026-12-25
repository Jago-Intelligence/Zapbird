import 'package:dart_eval/dart_eval_bridge.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_eval/painting.dart';
import 'package:flutter_eval/src/foundation/key.dart';
import 'package:flutter_eval/ui.dart';
import 'package:flutter_eval/widgets.dart';
import 'native_value.dart';
import 'scroll_options.dart';

abstract final class SingleChildScrollBinding {
  static const library =
      'package:flutter/src/widgets/single_child_scroll_view.dart';
  static const type = BridgeTypeRef(
    BridgeTypeSpec(library, 'SingleChildScrollView'),
  );
  static const declaration = BridgeClassDef(
    BridgeClassType(type, $extends: $StatelessWidget$bridge.$type),
    constructors: {
      '': BridgeConstructorDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(type),
          namedParams: [
            BridgeParameter(
              'key',
              BridgeTypeAnnotation($Key.$type, nullable: true),
              true,
            ),
            BridgeParameter(
              'scrollDirection',
              BridgeTypeAnnotation($Axis.$type),
              true,
            ),
            BridgeParameter(
              'reverse',
              BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.bool)),
              true,
            ),
            BridgeParameter(
              'padding',
              BridgeTypeAnnotation($EdgeInsetsGeometry.$type, nullable: true),
              true,
            ),
            BridgeParameter(
              'primary',
              BridgeTypeAnnotation(
                BridgeTypeRef(CoreTypes.bool),
                nullable: true,
              ),
              true,
            ),
            BridgeParameter(
              'physics',
              BridgeTypeAnnotation(ScrollOptions.type, nullable: true),
              true,
            ),
            BridgeParameter(
              'controller',
              BridgeTypeAnnotation($ScrollController.$type, nullable: true),
              true,
            ),
            BridgeParameter(
              'child',
              BridgeTypeAnnotation($Widget.$type, nullable: true),
              true,
            ),
            BridgeParameter(
              'clipBehavior',
              BridgeTypeAnnotation($Clip.$type),
              true,
            ),
            BridgeParameter(
              'restorationId',
              BridgeTypeAnnotation(
                BridgeTypeRef(CoreTypes.string),
                nullable: true,
              ),
              true,
            ),
            BridgeParameter(
              'keyboardDismissBehavior',
              BridgeTypeAnnotation(ScrollOptions.keyboardType, nullable: true),
              true,
            ),
          ],
        ),
      ),
    },
    wrap: true,
  );
  static void register(Runtime runtime) {
    runtime.registerBridgeFunc(
      library,
      'SingleChildScrollView.',
      (_, _, args) => NativeValue(
        SingleChildScrollView(
          key: args[0]?.$value as Key?,
          scrollDirection: args[1]?.$value as Axis? ?? Axis.vertical,
          reverse: args[2]?.$value as bool? ?? false,
          padding: args[3]?.$value as EdgeInsetsGeometry?,
          primary: args[4]?.$value as bool?,
          physics: args[5]?.$value as ScrollPhysics?,
          controller: args[6]?.$value as ScrollController?,
          child: args[7]?.$value as Widget?,
          clipBehavior: args[8]?.$value as Clip? ?? Clip.hardEdge,
          restorationId: args[9]?.$value as String?,
          keyboardDismissBehavior:
              args[10]?.$value as ScrollViewKeyboardDismissBehavior?,
        ),
        type,
      ),
    );
  }
}
