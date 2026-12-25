import 'dart:async';
import 'dart:isolate';
import 'dart:typed_data';
import 'package:dart_eval/dart_eval.dart';
import 'package:zapbird_protocol/zapbird_protocol.dart';
import '../artifact_verifier.dart';
import '../runtime_backend.dart';
import 'preview_node.dart';
import 'widget_plugin.dart';
import 'widget_profile.dart';
import 'widget_value.dart';

final class WidgetPreviewSession implements PreviewSession {
  WidgetPreviewSession(this.root);
  final PreviewNode root;
  @override
  Future<void> dispose() async {}
}

final class WidgetBackend implements RuntimeBackend {
  @override
  RuntimeDescriptor get descriptor => widgetProfile;
  @override
  Set<String> get capabilities => const {};
  @override
  Future<WidgetPreviewSession> load(VerifiedArtifact artifact) async {
    if (!descriptor.matches(artifact.manifest.runtime) ||
        artifact.manifest.capabilities.isNotEmpty) {
      throw StateError('Unsupported runtime profile');
    }
    final result = ReceivePort();
    Isolate? worker;
    try {
      worker = await Isolate.spawn(_evaluate, [
        result.sendPort,
        Uint8List.fromList(artifact.bytes),
        artifact.manifest.entrypoint.library,
        artifact.manifest.entrypoint.function,
      ]);
      final value = await result.first.timeout(const Duration(seconds: 2));
      if (value is! Map<String, Object?>)
        throw StateError('Preview execution failed');
      return WidgetPreviewSession(PreviewNode.fromJson(value));
    } finally {
      worker?.kill(priority: Isolate.immediate);
      result.close();
    }
  }
}

void _evaluate(List<Object> message) {
  final reply = message[0] as SendPort;
  try {
    final bytes = message[1] as Uint8List;
    final runtime = Runtime(ByteData.sublistView(bytes))
      ..addPlugin(WidgetPlugin());
    final Object? value = runtime.executeLib(
      message[2] as String,
      message[3] as String,
    );
    if (value is! WidgetValue) throw StateError('Expected Widget factory');
    reply.send(value.$value.toJson());
  } catch (_) {
    reply.send(null);
  }
}
