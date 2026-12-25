import 'package:dart_eval/dart_eval_bridge.dart';
import 'preview_node.dart';
import 'widget_types.dart';
import 'widget_value.dart';

final class WidgetPlugin implements EvalPlugin {
  int _allocations = 0;
  @override
  String get identifier => 'zapbird_widgets_v1';
  @override
  void configureForCompile(BridgeDeclarationRegistry registry) {
    for (final declaration in [
      widgetDeclaration,
      textDeclaration,
      centerDeclaration,
    ]) {
      registry.defineBridgeClass(declaration);
    }
  }

  void _allocate() {
    if (++_allocations > 256) throw StateError('Widget budget exceeded');
  }

  @override
  void configureForRuntime(Runtime runtime) {
    runtime.registerBridgeFunc(widgetLibrary, 'Text.', (runtime, target, args) {
      _allocate();
      return WidgetValue(PreviewNode.text(args[0]!.$value as String), textType);
    });
    runtime.registerBridgeFunc(widgetLibrary, 'Center.', (
      runtime,
      target,
      args,
    ) {
      _allocate();
      return WidgetValue(
        PreviewNode.center((args[0] as WidgetValue).$value),
        centerType,
      );
    });
  }
}
