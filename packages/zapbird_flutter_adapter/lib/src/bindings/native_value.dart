import 'package:dart_eval/dart_eval_bridge.dart';
import 'package:dart_eval/stdlib/core.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_eval/widgets.dart';

final class NativeValue<T extends Object> implements $Instance {
  NativeValue(this.$value, this.type);
  final BridgeTypeRef type;
  @override
  final T $value;
  @override
  T get $reified => $value;
  late final $Instance _parent = $value is Widget
      ? $Widget.wrap($value as Widget)
      : $Object($value);
  @override
  int $getRuntimeType(Runtime runtime) => runtime.lookupType(type.spec!);
  @override
  $Value? $getProperty(Runtime runtime, String identifier) =>
      _parent.$getProperty(runtime, identifier);
  @override
  void $setProperty(Runtime runtime, String identifier, $Value value) =>
      _parent.$setProperty(runtime, identifier, value);
}
