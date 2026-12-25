import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:zapbird_flutter_adapter/zapbird_flutter_adapter.dart';
import 'package:zapbird_protocol/zapbird_protocol.dart';
import 'package:zapbird_runtime/zapbird_runtime.dart';

String counterSource() =>
    File('test/fixtures/counter.dart.txt').readAsStringSync();
VerifiedArtifact artifact(
  String source, {
  Map<String, Map<String, String>> dependencies = const {},
}) {
  final bindings = File(
    '../zapbird_runtime/lib/src/application/bindings.json',
  ).readAsStringSync();
  final bytes = ApplicationBundle(
    compileProject(
      {'main.dart': source},
      'demo',
      bindings: bindings,
      dependencies: dependencies,
    ),
    {},
  ).encode();
  final manifest = ArtifactManifest.fromJson({
    'schemaVersion': 1,
    'runtime': applicationProfile.toJson(),
    'size': bytes.length,
    'digest': sha256.convert(bytes).toString(),
    'capabilities': applicationCapabilities.toList(),
    'entrypoint': {'library': 'package:demo/main.dart', 'function': 'main'},
  });
  return ArtifactVerifier(
    runtime: applicationProfile,
    capabilities: applicationCapabilities,
  ).verify(manifest, bytes);
}

ApplicationSession load(String source) =>
    ApplicationSession.load(artifact(source));
