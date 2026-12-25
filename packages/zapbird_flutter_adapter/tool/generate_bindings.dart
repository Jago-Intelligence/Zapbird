import 'dart:convert';
import 'dart:io';

import 'package:dart_eval/dart_eval_bridge.dart';
import 'package:flutter_eval/flutter_eval.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zapbird_flutter_adapter/src/bindings/application_bindings.dart';
import 'package:zapbird_flutter_adapter/src/root_capture.dart';

void main() {
  test('serialize the pinned compiler bindings', () {
    final target = Platform.environment['ZAPBIRD_BINDINGS_OUTPUT'];
    if (target == null) throw StateError('Bindings output is required');
    final serializer = BridgeSerializer()
      ..addPlugin(const FlutterEvalPlugin())
      ..addPlugin(const ApplicationBindings())
      ..addPlugin(RootCapture((_) {}));
    File(target).writeAsStringSync(jsonEncode(serializer.serialize()));
  });
}
