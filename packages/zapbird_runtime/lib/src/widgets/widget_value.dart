import 'package:dart_eval/dart_eval_bridge.dart';
import 'preview_node.dart';

final class WidgetValue implements $Instance {
  WidgetValue(this.$value, this.type);
  final BridgeTypeRef type;
  @override
  final PreviewNode $value;
  @override
  PreviewNode get $reified => $value;
  @override
  int $getRuntimeType(Runtime runtime) => runtime.lookupType(type.spec!);
  @override
  $Value? $getProperty(Runtime runtime, String identifier) =>
      throw StateError('Widget properties are unavailable');
  @override
  void $setProperty(Runtime runtime, String identifier, $Value value) =>
      throw StateError('Widgets are immutable');
}
