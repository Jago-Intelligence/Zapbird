import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'package:crypto/crypto.dart';
import 'package:zapbird_protocol/zapbird_protocol.dart';
import 'package:zapbird_runtime/zapbird_runtime.dart';
import 'package:zapbird_transport/zapbird_transport.dart';
import 'artifact_source.dart';
import 'memory_artifact_source.dart';
import 'project/compatibility_catalog.dart';
import 'project/project_snapshot.dart';

final class ProjectArtifactSource implements ArtifactSource {
  ProjectArtifactSource._(
    this.root,
    this.project,
    this.onCompileError,
    this.onDiagnostic,
    this.bindings,
  ) : _catalog = bindings == null ? null : CompatibilityCatalog(bindings);
  final String root;
  final ProjectManifest project;
  final String? bindings;
  final CompatibilityCatalog? _catalog;
  RuntimeDescriptor get runtime =>
      bindings == null ? widgetProfile : applicationProfile;
  String get entrypointFunction => bindings == null ? 'createPreview' : 'main';
  Set<String> get capabilities =>
      bindings == null ? const {} : applicationCapabilities;
  final void Function()? onCompileError;
  final void Function(String)? onDiagnostic;
  String? _artifactDigest;
  bool _failed = false;
  PreviewStatus get status => PreviewStatus.fromJson({
    'schemaVersion': 1,
    'digest': _artifactDigest,
    'error': _failed ? 'compile_failed' : null,
  });
  MemoryArtifactSource? _snapshot;
  String? _sourceDigest;
  String? _compiledSourceDigest;
  String? _lastDiagnostic;
  Future<ArtifactManifest?>? _pending;

  static Future<ProjectArtifactSource> open(
    Directory directory, {
    void Function()? onCompileError,
    void Function(String)? onDiagnostic,
    bool flutterApplication = false,
    File? compilerBindings,
  }) async {
    final root = await directory.resolveSymbolicLinks();
    final config = await _file(root, 'app.json');
    final bytes = await readBounded(
      config.openRead(),
      ProtocolLimits.maxManifestBytes,
    );
    final project = ProjectManifest.decode(bytes);
    final expected = flutterApplication ? applicationCapabilities : <String>{};
    if (project.capabilities.length != expected.length ||
        !expected.containsAll(project.capabilities)) {
      throw StateError('Project capabilities do not match the chosen runtime');
    }
    String? bindings;
    if (flutterApplication) {
      final uri =
          compilerBindings?.uri ??
          await Isolate.resolvePackageUri(
            Uri.parse('package:zapbird_runtime/src/application/bindings.json'),
          );
      if (uri == null) throw StateError('Application bindings unavailable');
      final bytes = await readBounded(File.fromUri(uri).openRead(), 2097152);
      if (sha256.convert(bytes).toString() != applicationBindingsSha256) {
        throw StateError(
          'Application bindings do not match the runtime profile',
        );
      }
      bindings = utf8.decode(bytes);
    }
    return ProjectArtifactSource._(
      root,
      project,
      onCompileError,
      onDiagnostic,
      bindings,
    );
  }

  static Future<File> _file(String root, String relative) async {
    final path = await File('$root/$relative').resolveSymbolicLinks();
    if (!path.startsWith('$root${Platform.pathSeparator}'))
      throw StateError('Project path escaped root');
    return File(path);
  }

  @override
  Future<ArtifactManifest?> currentManifest() =>
      _pending ??= _refresh().whenComplete(() => _pending = null);
  Future<ArtifactManifest?> _refresh() async {
    try {
      final input = await ProjectSnapshot.read(
        root,
        project,
        application: bindings != null,
      );
      final digest = input.digest;
      if (digest == _compiledSourceDigest) {
        _failed = false;
        _lastDiagnostic = null;
      }
      if (digest != _sourceDigest) {
        _sourceDigest = digest;
        _catalog?.check(input.graph, assets: input.assets.keys.toSet());
        final code = await compileProjectBounded(
          input.graph.sources,
          project.name,
          bindings: bindings,
          entrypoint: input.graph.entrypoint,
          dependencies: input.graph.dependencies,
        );
        final bytes = bindings == null
            ? code
            : ApplicationBundle(code, input.assets).encode();
        final manifest = ArtifactManifest.fromJson({
          'schemaVersion': 1,
          'digest': sha256.convert(bytes).toString(),
          'size': bytes.length,
          'runtime': runtime.toJson(),
          'capabilities': capabilities.toList(),
          'entrypoint': {
            'library': 'package:${project.name}/${input.graph.entrypoint}',
            'function': entrypointFunction,
          },
        });
        final next = MemoryArtifactSource(
          manifest,
          bytes,
          capabilities: capabilities,
        );
        _snapshot = next;
        _artifactDigest = manifest.digest;
        _compiledSourceDigest = digest;
        _lastDiagnostic = null;
        _failed = false;
      }
    } catch (error) {
      _failed = true;
      final message = error.toString().replaceAll(
        RegExp(r'[\x00-\x1f\x7f-\x9f]'),
        ' ',
      );
      final bounded = message.length > 2000
          ? message.substring(0, 2000)
          : message;
      if (bounded != _lastDiagnostic) {
        _lastDiagnostic = bounded;
        onCompileError?.call();
        onDiagnostic?.call(bounded);
      }
      if (_snapshot == null) rethrow;
    }
    final snapshot = _snapshot;
    if (snapshot == null)
      throw StateError('No compiled preview; correct the source');
    return snapshot.currentManifest();
  }

  @override
  Stream<List<int>> read(String digest) {
    final snapshot = _snapshot;
    if (snapshot == null) throw StateError('No compiled artifact');
    return snapshot.read(digest);
  }
}
