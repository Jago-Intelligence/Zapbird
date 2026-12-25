import 'package:dart_eval/dart_eval_bridge.dart';
import 'package:dart_eval/stdlib/core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_eval/src/painting/text_style.dart';
import 'package:flutter_eval/src/foundation/key.dart';
import 'package:flutter_eval/src/painting/edge_insets.dart';
import 'package:flutter_eval/src/sky_engine/ui/painting.dart';
import 'package:flutter_eval/src/services/text_input.dart';
import 'package:flutter_eval/src/widgets/scroll_controller.dart';
import 'package:flutter_eval/src/widgets/editable_text.dart';
import 'package:flutter_eval/src/widgets/framework.dart';

class $TextField implements $Instance {
  static const $type = BridgeTypeRef(BridgeTypeSpec(
      'package:flutter/src/material/text_field.dart', 'TextField'));

  static const $declaration = BridgeClassDef(
      BridgeClassType($type,
          isAbstract: false, $extends: $StatefulWidget$bridge.$type),
      constructors: {
        '': BridgeConstructorDef(BridgeFunctionDef(
            returns: BridgeTypeAnnotation($type),
            namedParams: [
              BridgeParameter(
                  'controller',
                  BridgeTypeAnnotation($TextEditingController.$type,
                      nullable: true),
                  true),
              BridgeParameter(
                  'enabled',
                  BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.bool),
                      nullable: true),
                  true),
              BridgeParameter('style',
                  BridgeTypeAnnotation($TextStyle.$type, nullable: true), true),
              BridgeParameter(
                  'onChanged',
                  BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.function),
                      nullable: true),
                  true),
              BridgeParameter(
                  'onSubmitted',
                  BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.function),
                      nullable: true),
                  true),
              BridgeParameter('key', BridgeTypeAnnotation($Key.$type, nullable: true), true),
              BridgeParameter('decoration', BridgeTypeAnnotation(BridgeTypeRef(BridgeTypeSpec('package:flutter/src/material/input_decorator.dart', 'InputDecoration')), nullable: true), true),
              BridgeParameter('keyboardType', BridgeTypeAnnotation($TextInputType.$type, nullable: true), true),
              BridgeParameter('textInputAction', BridgeTypeAnnotation($TextInputAction.$type, nullable: true), true),
              BridgeParameter('autofocus', BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.bool), nullable: false), true),
              BridgeParameter('obscureText', BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.bool), nullable: false), true),
              BridgeParameter('obscuringCharacter', BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.string), nullable: false), true),
              BridgeParameter('autocorrect', BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.bool), nullable: false), true),
              BridgeParameter('enableSuggestions', BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.bool), nullable: false), true),
              BridgeParameter('readOnly', BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.bool), nullable: false), true),
              BridgeParameter('maxLines', BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.int), nullable: true), true),
              BridgeParameter('minLines', BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.int), nullable: true), true),
              BridgeParameter('expands', BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.bool), nullable: false), true),
              BridgeParameter('maxLength', BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.int), nullable: true), true),
              BridgeParameter('showCursor', BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.bool), nullable: true), true),
              BridgeParameter('cursorColor', BridgeTypeAnnotation($Color.$type, nullable: true), true),
              BridgeParameter('cursorWidth', BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.double), nullable: false), true),
              BridgeParameter('cursorHeight', BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.double), nullable: true), true),
              BridgeParameter('scrollPadding', BridgeTypeAnnotation($EdgeInsets.$type, nullable: false), true),
              BridgeParameter('scrollController', BridgeTypeAnnotation($ScrollController.$type, nullable: true), true),
              BridgeParameter('textAlign', BridgeTypeAnnotation(BridgeTypeRef(BridgeTypeSpec('dart:ui', 'TextAlign')), nullable: false), true),
              BridgeParameter('enableInteractiveSelection', BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.bool), nullable: true), true),
              BridgeParameter('onEditingComplete', BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.function), nullable: true), true),
              BridgeParameter('onTap', BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.function), nullable: true), true),
            ]))
      },
      wrap: true);

  $TextField.wrap(this.$value);

  static $Value? $new(Runtime runtime, $Value? target, List<$Value?> args) {
    return $TextField.wrap(TextField(
      key: args[5]?.$value as Key?,
      decoration: args[6] == null ? const InputDecoration() : args[6]!.$value as InputDecoration?,
      keyboardType: args[7]?.$value as TextInputType?,
      textInputAction: args[8]?.$value as TextInputAction?,
      autofocus: args[9]?.$value as bool? ?? false,
      obscureText: args[10]?.$value as bool? ?? false,
      obscuringCharacter: args[11]?.$value as String? ?? '•',
      autocorrect: args[12]?.$value as bool? ?? true,
      enableSuggestions: args[13]?.$value as bool? ?? true,
      readOnly: args[14]?.$value as bool? ?? false,
      maxLines: args[15] == null ? 1 : args[15]!.$value as int?,
      minLines: args[16]?.$value as int?,
      expands: args[17]?.$value as bool? ?? false,
      maxLength: args[18]?.$value as int?,
      showCursor: args[19]?.$value as bool?,
      cursorColor: args[20]?.$value as Color?,
      cursorWidth: args[21]?.$value as double? ?? 2.0,
      cursorHeight: args[22]?.$value as double?,
      scrollPadding: args[23]?.$value as EdgeInsets? ?? const EdgeInsets.all(20),
      scrollController: args[24]?.$value as ScrollController?,
      textAlign: args[25]?.$value as TextAlign? ?? TextAlign.start,
      enableInteractiveSelection: args[26]?.$value as bool? ?? true,
      onEditingComplete: args[27] == null || args[27] is $null ? null : () { (args[27] as EvalCallable).call(runtime, null, []); },
      onTap: args[28] == null || args[28] is $null ? null : () { (args[28] as EvalCallable).call(runtime, null, []); },
      controller: args[0]?.$value,
      enabled: args[1]?.$value,
      style: args[2]?.$value,
      onChanged: args[3] == null || args[3] is $null
          ? null
          : (value) =>
              (args[3]! as EvalCallable).call(runtime, null, [$String(value)]),
      onSubmitted: args[4] == null || args[4] is $null
          ? null
          : (value) =>
              (args[4]! as EvalCallable).call(runtime, null, [$String(value)]),
    ));
  }

  @override
  final TextField $value;

  @override
  get $reified => $value;

  @override
  $Value? $getProperty(Runtime runtime, String identifier) {
    throw UnimplementedError();
  }

  @override
  int $getRuntimeType(Runtime runtime) => runtime.lookupType($type.spec!);

  @override
  void $setProperty(Runtime runtime, String identifier, $Value value) {
    throw UnimplementedError();
  }
}
