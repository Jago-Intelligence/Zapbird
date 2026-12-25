import 'dart:typed_data';
import 'package:dart_eval/dart_eval.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_eval/flutter_eval.dart';
import 'package:zapbird_runtime/zapbird_runtime.dart';
import 'bindings/application_bindings.dart';
import 'restricted_runtime.dart';
import 'root_capture.dart';

final class ApplicationSession implements PreviewSession {
  ApplicationSession._();
  Runtime? _runtime;
  RootCapture? _capture;
  Widget? _root;
  bool _closed = false;
  Widget get root {
    if (_closed || _runtime == null || _root == null)
      throw StateError('Preview has no active root');
    return _root!;
  }

  static ApplicationSession load(VerifiedArtifact artifact) {
    if (!applicationProfile.matches(artifact.manifest.runtime) ||
        artifact.manifest.entrypoint.function != 'main' ||
        artifact.manifest.capabilities.length != 1 ||
        !artifact.manifest.capabilities.contains('flutter.ui')) {
      throw StateError('Unsupported application artifact');
    }
    final bundle = ApplicationBundle.decode(artifact.bytes);
    final bytes = bundle.bytecode;
    final library = artifact.manifest.entrypoint.library;
    if (bytes.isEmpty || bytes.length > 1048576)
      throw ArgumentError('Bytecode size');
    final session = ApplicationSession._();
    try {
      final capture = RootCapture((root) {
        if (session._root != null)
          throw StateError('Only one startup root is supported');
        session._root = root;
      });
      session._capture = capture;
      final runtime =
          RestrictedFlutterRuntime(
              ByteData.sublistView(Uint8List.fromList(bytes)),
              assets: bundle.assets,
            )
            ..addPlugin(const FlutterEvalPlugin())
            ..addPlugin(const ApplicationBindings())
            ..addPlugin(capture);
      session._runtime = runtime;
      runtime.executeLib(library, 'main');
      session.root;
      return session;
    } catch (_) {
      session.close();
      rethrow;
    }
  }

  @override
  Future<void> dispose() async => close();

  void close() {
    if (_closed) return;
    _closed = true;
    _capture?.close();
    _root = null;
    _capture = null;
    _runtime = null;
  }
}
