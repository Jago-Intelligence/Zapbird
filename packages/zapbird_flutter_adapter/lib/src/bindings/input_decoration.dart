import 'package:dart_eval/dart_eval_bridge.dart';
import 'package:flutter/material.dart';
import 'package:flutter_eval/painting.dart';
import 'package:flutter_eval/ui.dart';
import 'package:flutter_eval/widgets.dart';
import 'input_borders.dart';
import 'native_value.dart';

abstract final class InputDecorationBinding {
  static const library = 'package:flutter/src/material/input_decorator.dart';
  static const type = BridgeTypeRef(BridgeTypeSpec(library, 'InputDecoration'));
  static const declaration = BridgeClassDef(
    BridgeClassType(type),
    constructors: {
      '': BridgeConstructorDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(type),
          namedParams: [
            BridgeParameter(
              'labelText',
              BridgeTypeAnnotation(
                BridgeTypeRef(CoreTypes.string),
                nullable: true,
              ),
              true,
            ),
            BridgeParameter(
              'hintText',
              BridgeTypeAnnotation(
                BridgeTypeRef(CoreTypes.string),
                nullable: true,
              ),
              true,
            ),
            BridgeParameter(
              'errorText',
              BridgeTypeAnnotation(
                BridgeTypeRef(CoreTypes.string),
                nullable: true,
              ),
              true,
            ),
            BridgeParameter(
              'helperText',
              BridgeTypeAnnotation(
                BridgeTypeRef(CoreTypes.string),
                nullable: true,
              ),
              true,
            ),
            BridgeParameter(
              'counterText',
              BridgeTypeAnnotation(
                BridgeTypeRef(CoreTypes.string),
                nullable: true,
              ),
              true,
            ),
            BridgeParameter(
              'prefixText',
              BridgeTypeAnnotation(
                BridgeTypeRef(CoreTypes.string),
                nullable: true,
              ),
              true,
            ),
            BridgeParameter(
              'suffixText',
              BridgeTypeAnnotation(
                BridgeTypeRef(CoreTypes.string),
                nullable: true,
              ),
              true,
            ),
            BridgeParameter(
              'filled',
              BridgeTypeAnnotation(
                BridgeTypeRef(CoreTypes.bool),
                nullable: true,
              ),
              true,
            ),
            BridgeParameter(
              'fillColor',
              BridgeTypeAnnotation($Color.$type, nullable: true),
              true,
            ),
            BridgeParameter(
              'isDense',
              BridgeTypeAnnotation(
                BridgeTypeRef(CoreTypes.bool),
                nullable: true,
              ),
              true,
            ),
            BridgeParameter(
              'isCollapsed',
              BridgeTypeAnnotation(
                BridgeTypeRef(CoreTypes.bool),
                nullable: false,
              ),
              true,
            ),
            BridgeParameter(
              'enabled',
              BridgeTypeAnnotation(
                BridgeTypeRef(CoreTypes.bool),
                nullable: false,
              ),
              true,
            ),
            BridgeParameter(
              'contentPadding',
              BridgeTypeAnnotation($EdgeInsetsGeometry.$type, nullable: true),
              true,
            ),
            BridgeParameter(
              'prefixIcon',
              BridgeTypeAnnotation($Widget.$type, nullable: true),
              true,
            ),
            BridgeParameter(
              'suffixIcon',
              BridgeTypeAnnotation($Widget.$type, nullable: true),
              true,
            ),
            BridgeParameter(
              'labelStyle',
              BridgeTypeAnnotation($TextStyle.$type, nullable: true),
              true,
            ),
            BridgeParameter(
              'hintStyle',
              BridgeTypeAnnotation($TextStyle.$type, nullable: true),
              true,
            ),
            BridgeParameter(
              'border',
              BridgeTypeAnnotation(InputBorders.type, nullable: true),
              true,
            ),
            BridgeParameter(
              'enabledBorder',
              BridgeTypeAnnotation(InputBorders.type, nullable: true),
              true,
            ),
            BridgeParameter(
              'focusedBorder',
              BridgeTypeAnnotation(InputBorders.type, nullable: true),
              true,
            ),
            BridgeParameter(
              'errorBorder',
              BridgeTypeAnnotation(InputBorders.type, nullable: true),
              true,
            ),
            BridgeParameter(
              'disabledBorder',
              BridgeTypeAnnotation(InputBorders.type, nullable: true),
              true,
            ),
            BridgeParameter(
              'focusedErrorBorder',
              BridgeTypeAnnotation(InputBorders.type, nullable: true),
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
      'InputDecoration.',
      (_, _, args) => NativeValue(
        InputDecoration(
          labelText: args[0]?.$value as String?,
          hintText: args[1]?.$value as String?,
          errorText: args[2]?.$value as String?,
          helperText: args[3]?.$value as String?,
          counterText: args[4]?.$value as String?,
          prefixText: args[5]?.$value as String?,
          suffixText: args[6]?.$value as String?,
          filled: args[7]?.$value as bool?,
          fillColor: args[8]?.$value as Color?,
          isDense: args[9]?.$value as bool?,
          isCollapsed: args[10]?.$value as bool? ?? false,
          enabled: args[11]?.$value as bool? ?? true,
          contentPadding: args[12]?.$value as EdgeInsetsGeometry?,
          prefixIcon: args[13]?.$value as Widget?,
          suffixIcon: args[14]?.$value as Widget?,
          labelStyle: args[15]?.$value as TextStyle?,
          hintStyle: args[16]?.$value as TextStyle?,
          border: args[17]?.$value as InputBorder?,
          enabledBorder: args[18]?.$value as InputBorder?,
          focusedBorder: args[19]?.$value as InputBorder?,
          errorBorder: args[20]?.$value as InputBorder?,
          disabledBorder: args[21]?.$value as InputBorder?,
          focusedErrorBorder: args[22]?.$value as InputBorder?,
        ),
        type,
      ),
    );
  }
}
