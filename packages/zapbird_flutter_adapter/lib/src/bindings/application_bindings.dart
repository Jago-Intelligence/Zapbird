import 'package:dart_eval/dart_eval_bridge.dart';
import 'directional_alignment.dart';
import 'input_borders.dart';
import 'input_decoration.dart';
import 'scroll_options.dart';
import 'single_child_scroll_view.dart';
import 'text_options.dart';

final class ApplicationBindings implements EvalPlugin {
  const ApplicationBindings();
  @override
  String get identifier => 'zapbird_application_bindings_v1';
  @override
  void configureForCompile(BridgeDeclarationRegistry registry) {
    registry.defineBridgeClass(DirectionalAlignment.declaration);
    registry.defineBridgeClass(SingleChildScrollBinding.declaration);
    registry.defineBridgeClass(InputDecorationBinding.declaration);
    ScrollOptions.configureForCompile(registry);
    InputBorders.configureForCompile(registry);
    TextOptions.configureForCompile(registry);
  }

  @override
  void configureForRuntime(Runtime runtime) {
    DirectionalAlignment.register(runtime);
    SingleChildScrollBinding.register(runtime);
    InputDecorationBinding.register(runtime);
    ScrollOptions.configureForRuntime(runtime);
    InputBorders.configureForRuntime(runtime);
    TextOptions.configureForRuntime(runtime);
  }
}
