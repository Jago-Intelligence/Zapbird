import 'package:dart_eval/dart_eval_bridge.dart';
import 'package:dart_eval/stdlib/core.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_eval/widgets.dart';

final class RootCapture implements EvalPlugin {
  RootCapture(this.onRoot);
  final void Function(Widget) onRoot;
  bool _closed = false;
  static const library = 'package:flutter/src/widgets/framework.dart';

  @override
  String get identifier => 'zapbird_root_capture_v1';

  @override
  void configureForCompile(BridgeDeclarationRegistry registry) {
    registry.defineBridgeTopLevelFunction(
      const BridgeFunctionDeclaration(
        library,
        'runApp',
        BridgeFunctionDef(
          returns: BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.voidType)),
          params: [
            BridgeParameter('app', BridgeTypeAnnotation($Widget.$type), false),
          ],
        ),
      ),
    );
  }

  @override
  void configureForRuntime(Runtime runtime) {
    runtime.registerBridgeFunc(library, 'runApp', (runtime, target, args) {
      if (_closed) throw StateError('Preview session closed');
      final value = args.single?.$reified;
      if (value is! Widget) throw StateError('runApp requires a widget');
      onRoot(value);
      return const $null();
    });
  }

  void close() => _closed = true;
}
