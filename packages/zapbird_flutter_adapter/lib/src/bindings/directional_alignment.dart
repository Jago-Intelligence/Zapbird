import 'package:dart_eval/dart_eval_bridge.dart';
import 'package:dart_eval/stdlib/core.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_eval/painting.dart';

final class DirectionalAlignment extends $AlignmentGeometry {
  DirectionalAlignment(AlignmentDirectional value) : super.wrap(value);
  static const library = 'package:flutter/src/painting/alignment.dart';
  static const type = BridgeTypeRef(
    BridgeTypeSpec(library, 'AlignmentDirectional'),
  );
  static const _number = BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.double));
  static const _constant = BridgeMethodDef(
    BridgeFunctionDef(returns: BridgeTypeAnnotation(type)),
    isStatic: true,
  );
  static const declaration = BridgeClassDef(
    BridgeClassType(type, $extends: $AlignmentGeometry.$type),
    constructors: {
      '': BridgeConstructorDef(
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(type),
          params: [
            BridgeParameter('start', _number, false),
            BridgeParameter('y', _number, false),
          ],
        ),
      ),
    },
    getters: {
      'start': BridgeMethodDef(BridgeFunctionDef(returns: _number)),
      'y': BridgeMethodDef(BridgeFunctionDef(returns: _number)),
      'topStart': _constant,
      'topCenter': _constant,
      'topEnd': _constant,
      'centerStart': _constant,
      'center': _constant,
      'centerEnd': _constant,
      'bottomStart': _constant,
      'bottomCenter': _constant,
      'bottomEnd': _constant,
    },
    wrap: true,
  );
  static const constants = {
    'topStart': AlignmentDirectional.topStart,
    'topCenter': AlignmentDirectional.topCenter,
    'topEnd': AlignmentDirectional.topEnd,
    'centerStart': AlignmentDirectional.centerStart,
    'center': AlignmentDirectional.center,
    'centerEnd': AlignmentDirectional.centerEnd,
    'bottomStart': AlignmentDirectional.bottomStart,
    'bottomCenter': AlignmentDirectional.bottomCenter,
    'bottomEnd': AlignmentDirectional.bottomEnd,
  };

  static void register(Runtime runtime) {
    runtime.registerBridgeFunc(
      library,
      'AlignmentDirectional.',
      (_, _, args) => DirectionalAlignment(
        AlignmentDirectional(
          (args[0]!.$value as num).toDouble(),
          (args[1]!.$value as num).toDouble(),
        ),
      ),
    );
    for (final entry in constants.entries) {
      runtime.registerBridgeFunc(
        library,
        'AlignmentDirectional.${entry.key}*g',
        (_, _, _) => DirectionalAlignment(entry.value),
      );
    }
  }

  @override
  int $getRuntimeType(Runtime runtime) => runtime.lookupType(type.spec!);
  @override
  $Value? $getProperty(Runtime runtime, String identifier) {
    final alignment = $value as AlignmentDirectional;
    return switch (identifier) {
      'start' => $double(alignment.start),
      'y' => $double(alignment.y),
      _ => super.$getProperty(runtime, identifier),
    };
  }
}
