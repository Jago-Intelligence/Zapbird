import 'package:dart_eval/dart_eval_bridge.dart';

const widgetLibrary = 'package:flutter/widgets.dart';
const widgetType = BridgeTypeRef(BridgeTypeSpec(widgetLibrary, 'Widget'));
const textType = BridgeTypeRef(BridgeTypeSpec(widgetLibrary, 'Text'));
const centerType = BridgeTypeRef(BridgeTypeSpec(widgetLibrary, 'Center'));
const widgetDeclaration = BridgeClassDef(
  BridgeClassType(widgetType, isAbstract: true),
  constructors: {},
  wrap: true,
);
const textDeclaration = BridgeClassDef(
  BridgeClassType(textType, $extends: widgetType),
  constructors: {
    '': BridgeConstructorDef(
      BridgeFunctionDef(
        returns: BridgeTypeAnnotation(textType),
        params: [
          BridgeParameter(
            'data',
            BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.string)),
            false,
          ),
        ],
      ),
    ),
  },
  wrap: true,
);
const centerDeclaration = BridgeClassDef(
  BridgeClassType(centerType, $extends: widgetType),
  constructors: {
    '': BridgeConstructorDef(
      BridgeFunctionDef(
        returns: BridgeTypeAnnotation(centerType),
        namedParams: [
          BridgeParameter('child', BridgeTypeAnnotation(widgetType), false),
        ],
      ),
    ),
  },
  wrap: true,
);
