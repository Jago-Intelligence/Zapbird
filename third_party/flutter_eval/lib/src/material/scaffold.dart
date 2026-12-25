import 'package:dart_eval/dart_eval_bridge.dart';
import 'package:flutter/material.dart';
import 'package:flutter_eval/ui.dart';
import 'package:flutter_eval/src/material/app_bar.dart';
import 'package:flutter_eval/src/material/floating_action_button.dart';
import 'package:flutter_eval/src/material/snack_bar.dart';

import '../widgets/framework.dart';
import '../foundation/key.dart';
import '../painting/decoration.dart';

/// dart_eval wrapper for [Scaffold]
class $Scaffold implements $Instance {
  /// Bridge type reference for [$Scaffold]
  static const $type = BridgeTypeRef(
      BridgeTypeSpec('package:flutter/src/material/scaffold.dart', 'Scaffold'));

  /// Bridge class definition for [$Scaffold]
  static const $declaration = BridgeClassDef(
      BridgeClassType($type, isAbstract: false, $extends: $Widget.$type),
      constructors: {
        '': BridgeConstructorDef(BridgeFunctionDef(
            returns: BridgeTypeAnnotation($type),
            namedParams: [
              BridgeParameter(
                  'appBar', BridgeTypeAnnotation($AppBar.$type), true),
              BridgeParameter(
                  'body', BridgeTypeAnnotation($Widget.$type), true),
              BridgeParameter('floatingActionButton',
                  BridgeTypeAnnotation($FloatingActionButton.$type), true),
              BridgeParameter('backgroundColor',
                  BridgeTypeAnnotation($Color.$type, nullable: true), true),
              BridgeParameter('key', BridgeTypeAnnotation($Key.$type, nullable: true), true),
              BridgeParameter('bottomNavigationBar', BridgeTypeAnnotation($Widget.$type, nullable: true), true),
              BridgeParameter('bottomSheet', BridgeTypeAnnotation($Widget.$type, nullable: true), true),
              BridgeParameter('drawer', BridgeTypeAnnotation($Widget.$type, nullable: true), true),
              BridgeParameter('endDrawer', BridgeTypeAnnotation($Widget.$type, nullable: true), true),
              BridgeParameter('extendBody', BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.bool), nullable: false), true),
              BridgeParameter('extendBodyBehindAppBar', BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.bool), nullable: false), true),
              BridgeParameter('primary', BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.bool), nullable: false), true),
              BridgeParameter('resizeToAvoidBottomInset', BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.bool), nullable: true), true),
              BridgeParameter('drawerScrimColor', BridgeTypeAnnotation($Color.$type, nullable: true), true),
              BridgeParameter('drawerEdgeDragWidth', BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.double), nullable: true), true),
              BridgeParameter('drawerEnableOpenDragGesture', BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.bool), nullable: false), true),
              BridgeParameter('endDrawerEnableOpenDragGesture', BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.bool), nullable: false), true),
              BridgeParameter('restorationId', BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.string), nullable: true), true),
              BridgeParameter('drawerBarrierDismissible', BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.bool), nullable: false), true),
              BridgeParameter('persistentFooterButtons', BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.list, [BridgeTypeAnnotation($Widget.$type)]), nullable: true), true),
              BridgeParameter('persistentFooterAlignment', BridgeTypeAnnotation(BridgeTypeRef(BridgeTypeSpec('package:flutter/src/painting/alignment.dart', 'AlignmentDirectional')), nullable: false), true),
              BridgeParameter('persistentFooterDecoration', BridgeTypeAnnotation($Decoration.$type, nullable: true), true),
            ]))
      },
      wrap: true);

  static $Value? $new(Runtime runtime, $Value? target, List<$Value?> args) {
    return $Scaffold.wrap(Scaffold(
      appBar: args[0]?.$value,
      body: args[1]?.$value,
      floatingActionButton: args[2]?.$value,
      backgroundColor: args[3]?.$value,
      key: args[4]?.$value,
      bottomNavigationBar: args[5]?.$value,
      bottomSheet: args[6]?.$value,
      drawer: args[7]?.$value,
      endDrawer: args[8]?.$value,
      extendBody: args[9]?.$value ?? false,
      extendBodyBehindAppBar: args[10]?.$value ?? false,
      primary: args[11]?.$value ?? true,
      resizeToAvoidBottomInset: args[12]?.$value,
      drawerScrimColor: args[13]?.$value,
      drawerEdgeDragWidth: args[14]?.$value,
      drawerEnableOpenDragGesture: args[15]?.$value ?? true,
      endDrawerEnableOpenDragGesture: args[16]?.$value ?? true,
      restorationId: args[17]?.$value,
      drawerBarrierDismissible: args[18]?.$value ?? true,
      persistentFooterButtons: (args[19]?.$reified as List?)?.cast<Widget>(),
      persistentFooterAlignment: args[20]?.$value ?? AlignmentDirectional.centerEnd,
      persistentFooterDecoration: args[21]?.$value,

    ));
  }

  /// Wrap a [Scaffold] in a [$Scaffold]
  $Scaffold.wrap(this.$value);

  @override
  final Scaffold $value;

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

class $ScaffoldMessenger implements $Instance {
  static const $type = BridgeTypeRef(BridgeTypeSpec(
      'package:flutter/src/material/scaffold.dart', 'ScaffoldMessenger'));
  static const $declaration = BridgeClassDef(
      BridgeClassType($type,
          isAbstract: false, $extends: $StatefulWidget$bridge.$type),
      constructors: {
        '': BridgeConstructorDef(BridgeFunctionDef(
            returns: BridgeTypeAnnotation($type),
            namedParams: [
              BridgeParameter(
                  'child', BridgeTypeAnnotation($Widget.$type), false),
            ]))
      },
      methods: {
        'of': BridgeMethodDef(
            BridgeFunctionDef(
                returns: BridgeTypeAnnotation($ScaffoldMessengerState.$type),
                namedParams: [
                  BridgeParameter('context',
                      BridgeTypeAnnotation($BuildContext.$type), true),
                ]),
            isStatic: true)
      },
      wrap: true);

  $ScaffoldMessenger.wrap(this.$value);

  static $Value? $new(Runtime runtime, $Value? target, List<$Value?> args) {
    return $ScaffoldMessenger.wrap(ScaffoldMessenger(
      child: args[0]!.$value,
    ));
  }

  static $Value? $of(Runtime runtime, $Value? target, List<$Value?> args) {
    return $ScaffoldMessengerState.wrap(ScaffoldMessenger.of(args[0]!.$value));
  }

  @override
  final ScaffoldMessenger $value;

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

class $ScaffoldMessengerState implements $Instance {
  static const $type = BridgeTypeRef(BridgeTypeSpec(
      'package:flutter/src/material/scaffold.dart', 'ScaffoldMessengerState'));

  static const $declaration = BridgeClassDef(
      BridgeClassType($type, isAbstract: false, $extends: $State$bridge.$type),
      constructors: {},
      methods: {
        'showSnackBar': BridgeMethodDef(
            BridgeFunctionDef(
                returns:
                    BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.voidType)),
                namedParams: [
                  BridgeParameter(
                      'snackBar', BridgeTypeAnnotation($SnackBar.$type), true),
                ]),
            isStatic: true)
      },
      wrap: true);

  $ScaffoldMessengerState.wrap(this.$value);

  @override
  final ScaffoldMessengerState $value;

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
