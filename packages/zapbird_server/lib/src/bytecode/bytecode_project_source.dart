import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:yaml/yaml.dart';
import 'package:zapbird_protocol/zapbird_protocol.dart';
import 'package:zapbird_runtime/zapbird_runtime.dart';

import '../artifact_source.dart';
import '../kernel/project_files.dart';
import '../memory_artifact_source.dart';
import '../portable_path.dart';
import 'bytecode_compiler.dart';
import 'bytecode_host.dart';
import 'dart_defines.dart';
import 'firebase_options_check.dart';
import 'module_validator.dart';
import 'native_plugin_check.dart';
import 'parallel_reads.dart';
import 'patch_analyzer.dart';
import 'path_dependency_key.dart';
import 'project_assets.dart';
import 'secret_scan.dart';

/// Set ZAPBIRD_TRACE=1 to see how long each step of a build takes.
final _traceBuilds = Platform.environment['ZAPBIRD_TRACE'] == '1';

/// Compiles an ordinary Flutter project to bytecode and keeps it current.
///
/// A save compiles again and the runner downloads the new artifact, replacing
/// the one it runs. A failed compile leaves the last good artifact in place.
final class BytecodeProjectSource
    implements PublishedArtifactSource, AssetBundleSource, PatchSource {
  BytecodeProjectSource._(
    this.root,
    this.name,
    this.host,
    this._compiler,
    this._assetBuilder,
    this._defines,
    this.allowSecrets,
    this._work,
    this.onDiagnostic,
    this.onCompileError,
    this._validator,
    this.onPatch,
    this.refused,
    this.patchMode,
    this._warmUp,
  );
  final Directory root;
  final String name;
  final BytecodeHost host;
  final BytecodeCompiler _compiler;
  final ProjectAssetBuilder? _assetBuilder;
  final Future<DartDefines> Function() _defines;

  /// Send the project even when it holds keys that belong on a server.
  final bool allowSecrets;
  final Directory _work;
  final void Function(String)? onDiagnostic;
  final void Function()? onCompileError;
  final PatchModuleValidator? _validator;

  /// Told what became of each save the phone asked about, for the terminal.
  final void Function(String)? onPatch;

  /// Where refused patches are kept; none are without it.
  final Directory? refused;

  /// `off` never offers a patch; `on-request` compiles one only when a phone
  /// asks, instead of with the build; anything else is the default. A way to tell
  /// where a problem is, set with ZAPBIRD_PATCHES.
  final String? patchMode;
  final _patches = <String, Uint8List>{};

  /// Patches the module check has taken, by running build and patch.
  final _checked = <String>{};
  static const _patchesKept = 16;

  MemoryArtifactSource? _snapshot;
  ProjectAssets? _assets;
  ProjectFiles? _acceptedFiles;

  /// The files as they were when the compiler was last asked, which is what
  /// it has seen. What differs now is what it is told changed.
  ProjectFiles? _lastCompiled;
  String? _fingerprint;
  String? _attempted;

  /// What each Dart file held when it was last compiled. A save that leaves a
  /// file as it was, such as an editor writing twice, does not need a build.
  final _contents = <String, String>{};
  String? _definesAtBuild;
  String? _lastDiagnostic;
  bool _failed = false;
  Future<ArtifactManifest?>? _pending;
  var _modules = 0;

  /// Goes up each time a restart is asked for, so a runner that holds a build
  /// from before it loads the new one instead of patching.
  var _epoch = 0;

  /// The build the phone last said it runs. While saves are held back it falls
  /// behind the newest one, and is still needed to patch from.
  String? _running;

  /// The recent builds, so a runner that holds one of them can be told whether
  /// the newest can replace it without a restart.
  final _builds = <String, _Build>{};
  static const _buildsKept = 8;

  PreviewStatus get status => PreviewStatus.fromJson({
    'schemaVersion': 1,
    'digest': _snapshot == null ? null : _digest,
    'error': _failed ? 'compile_failed' : null,
  });
  String? _digest;

  static Future<BytecodeProjectSource> open(
    Directory directory, {
    required BytecodeHost host,
    BytecodeCompiler? compiler,
    ProjectAssetBuilder? assets,
    Future<DartDefines> Function()? defines,
    bool allowSecrets = false,
    void Function(String)? onDiagnostic,
    void Function()? onCompileError,
    PatchModuleValidator? patchValidator,
    void Function(String)? onPatch,
    Directory? refused,
    String? patchMode,
  }) async {
    final root = Directory(await directory.resolveSymbolicLinks());
    final pubspec = File('${root.path}/pubspec.yaml');
    if (!await pubspec.exists()) {
      throw StateError('Run this in a Flutter project: pubspec.yaml not found');
    }
    final Object? yaml;
    try {
      yaml = loadYaml(await pubspec.readAsString());
    } on YamlException {
      throw StateError('pubspec.yaml is not valid YAML');
    }
    final name = yaml is YamlMap ? yaml['name'] : null;
    if (name is! String || !RegExp(r'^[a-z][a-z0-9_]{0,63}$').hasMatch(name)) {
      throw StateError('pubspec.yaml needs a valid package name');
    }
    final dependencies = yaml is YamlMap ? yaml['dependencies'] : null;
    if (dependencies is! YamlMap || !dependencies.containsKey('flutter')) {
      throw StateError('This is not a Flutter project: no flutter dependency');
    }
    final work = await Directory.systemTemp.createTemp('zapbird_bytecode_');
    return BytecodeProjectSource._(
      root,
      name,
      host,
      compiler ?? ResidentBytecodeCompiler(host),
      assets,
      defines ?? () async => DartDefines.none,
      allowSecrets,
      work,
      onDiagnostic,
      onCompileError,
      patchValidator,
      onPatch,
      refused,
      patchMode,
      // Only the real compiler has a costly first rebuild to pay ahead.
      compiler == null,
    );
  }

  /// The text of the compiler's last complaint while the project does not build.
  String? get diagnostics => _failed ? _lastDiagnostic : null;

  /// Builds the project again whether or not anything changed, so that it starts
  /// afresh. A full restart also forgets the compiler's state and rebuilds the
  /// assets and the checks of the dependencies.
  Future<ArtifactManifest?> restart({required bool full}) async {
    try {
      await _pending;
    } on Object {
      // The build in progress failed; this one starts over.
    }
    _epoch++;
    _attempted = null;
    _fingerprint = null;
    _lastDiagnostic = null;
    _contents.clear();
    if (full) {
      await _compiler.restart();
      _acceptedFiles = null;
      _lastCompiled = null;
      _pluginsOk = null;
      _builds.clear();
    }
    return currentManifest();
  }

  /// Compiles again when the project changed. Overlapping calls share one run.
  @override
  Future<ArtifactManifest?> currentManifest() =>
      _pending ??= _refresh().whenComplete(() => _pending = null);

  @override
  Future<ArtifactManifest?> publishedManifest() async {
    await _pending;
    return _snapshot?.currentManifest() ?? currentManifest();
  }

  var _step = 'reading the project';

  /// The step of a build that finished last, for a note about a slow one.
  String get lastStep => _step;

  Future<ArtifactManifest?> _refresh() async {
    final clock = Stopwatch()..start();
    void mark(String step) {
      _step = step;
      if (_traceBuilds) {
        stderr.writeln('[build] $step at ${clock.elapsedMilliseconds} ms');
      }
    }

    final files = await ProjectFiles.read(root);
    final DartDefines defines;
    try {
      defines = await _defines();
    } on DefinesException catch (error) {
      _failed = true;
      if (_snapshot == null) throw BytecodeCompileException(error.message);
      final message = error.message;
      if (message != _lastDiagnostic) {
        _lastDiagnostic = message;
        onCompileError?.call();
        onDiagnostic?.call(message);
      }
      return _snapshot!.currentManifest();
    }
    // A new key in the defines file is a change to the project.
    final fingerprint = '${files.fingerprint}|${defines.digest}';
    if (fingerprint != _fingerprint &&
        fingerprint != _attempted &&
        await _sameContent(files, defines)) {
      _lastCompiled = files;
      _acceptedFiles = files;
      _fingerprint = fingerprint;
    }
    if (fingerprint != _fingerprint && fingerprint != _attempted) {
      _attempted = fingerprint;
      ProjectAssets? built;
      Future<ProjectAssets>? building;
      try {
        // A project the checks refuse is never handed to the compiler.
        await _runChecks(defines);
        mark('checks');
        // Assets are rebuilt when something other than Dart code changed.
        final builder = _assetBuilder;
        final accepted = _acceptedFiles;
        if (builder != null &&
            (_assets == null ||
                accepted == null ||
                files.changesSince(accepted).structural)) {
          // Made while the program compiles; neither waits for the other.
          building = builder.build(root, _work)..ignore();
        }
        final seen = _lastCompiled;
        _lastCompiled = files;
        final changes = seen == null ? null : files.changesSince(seen);
        final touched = changes == null
            ? files.dartPaths.toList()
            : [
                ...changes.dart,
                ...changes.structuralPaths.where((p) => p.endsWith('.dart')),
              ];
        final before = await _hashes(touched);
        final sources = await _librarySources(files);
        mark('sources of ${touched.length} files');
        final module = _nextModule();
        final changedUris = [
          if (changes != null)
            for (final path in [
              ...changes.dart,
              ...changes.structuralPaths.where((p) => p.endsWith('.dart')),
            ])
              Uri.file(path).toString(),
        ];
        // A phone that asked about patches runs a known module. If this save can
        // be a patch for it, the compiler makes the patch in the same pass.
        final plan = _plan(sources);
        final Uint8List bytes;
        Uint8List? patchBytes;
        if (plan == null) {
          bytes = await _compiler.compile(
            project: root,
            package: name,
            work: _work,
            module: module,
            defines: defines.values,
            changed: changedUris,
          );
        } else {
          final both = await _compiler.compileWithPatch(
            project: root,
            package: name,
            work: _work,
            module: module,
            patchRoot: plan.rootModule,
            patchModule: plan.patchModule,
            patchMembers: plan.specs,
            defines: defines.values,
            changed: changedUris,
          );
          bytes = both.module;
          patchBytes = both.patch;
        }
        mark('compiled ${bytes.length} bytes');
        if (building != null) {
          built = await building;
          mark('assets');
        }
        final assets = built ?? _assets;
        final manifest = ArtifactManifest.fromJson({
          'schemaVersion': 1,
          'digest': sha256.convert(bytes).toString(),
          'size': bytes.length,
          'runtime': bytecodeProfile.toJson(),
          'capabilities': <String>[],
          'entrypoint': {
            'library': 'package:$name/main.dart',
            'function': bytecodeEntryFunction,
          },
          'host': host.digest,
          if (assets != null) 'assets': assets.manifest.digest,
        });
        _snapshot = MemoryArtifactSource(manifest, Uint8List.fromList(bytes));
        // Only content that held still while the compiler read it is trusted.
        final after = await _hashes(touched);
        for (final path in touched) {
          if (before[path] != null && before[path] == after[path]) {
            _contents[path] = before[path]!;
          } else {
            _contents.remove(path);
          }
        }
        _definesAtBuild = defines.digest;
        if (plan != null && patchBytes != null) {
          _ready['${plan.baseDigest}|${plan.rootDigest}|${manifest.digest}'] =
              _Ready(plan.patchModule, patchBytes, plan.memberKeys);
          while (_ready.length > 4) {
            _ready.remove(_ready.keys.first);
          }
          // Checked now, while the phone is still hearing about the build, so
          // its question is answered from what is known.
          _checkAhead(plan.rootDigest, patchBytes);
        }
        _remember(
          manifest.digest,
          module,
          // A file that moved while it was compiled may not be what was built.
          touched.every((p) => before[p] != null && before[p] == after[p])
              ? sources
              : null,
          '${defines.digest}|${assets?.manifest.digest}|${await _pubspecKey()}'
          '|${files.outsideFingerprint(root.path)}'
          '|${await pathDependencyKey(root) ?? 'unreadable${_modules}'}',
          Uint8List.fromList(bytes),
        );
        if (built != null) {
          final previous = _assets;
          _assets = built;
          await previous?.delete();
        }
        // The Flutter tool rewrites its own bookkeeping while it builds assets.
        // That is not an edit, so it must not start another build.
        var baseline = files;
        if (built != null) {
          final after = await ProjectFiles.read(root);
          final changed = after.changesSince(files);
          if (changed.dart.isEmpty &&
              changed.structuralPaths.every(_isToolBookkeeping)) {
            baseline = after;
          }
        }
        mark('done');
        _acceptedFiles = baseline;
        _digest = manifest.digest;
        _fingerprint = '${baseline.fingerprint}|${defines.digest}';
        _failed = false;
        if (_warmUp && !_warmed) {
          _warmed = true;
          _warmCompiler(defines.values);
        }
        _lastDiagnostic = null;
      } on Object catch (error) {
        if (built == null && building != null) {
          built = await building.then<ProjectAssets?>(
            (a) => a,
            onError: (Object _) => null,
          );
        }
        await built?.delete();
        _failed = true;
        final message = error
            .toString()
            .replaceAll(RegExp(r'[\x00-\x08\x0b-\x1f\x7f-\x9f]'), ' ')
            .trim();
        final bounded = message.length > 4000
            ? message.substring(0, 4000)
            : message;
        if (bounded != _lastDiagnostic) {
          _lastDiagnostic = bounded;
          onCompileError?.call();
          onDiagnostic?.call(bounded);
        }
        if (_snapshot == null) rethrow;
      }
    } else if (fingerprint == _fingerprint) {
      _failed = false;
    }
    final snapshot = _snapshot;
    if (snapshot == null) throw StateError('No compiled project yet');
    return snapshot.currentManifest();
  }

  @override
  Future<PatchVerdict> patchVerdict(
    String base,
    String root,
    Set<String> supported,
  ) async {
    final clock = Stopwatch()..start();
    _running = base;
    var verdict = await _verdict(base, root, supported);
    final kept = _patchFor(base, root, supported).kept;
    final held = _holdBack(verdict, base, supported);
    if (held != null) {
      onPatch?.call(
        'Not applied yet: ${(verdict as RestartRequired).causes.join('; ')}. '
        'Your app has not changed. Undo that edit, or type R and press Enter '
        'to restart it. Later saves wait too.',
      );
      return held;
    }
    final tell = onPatch;
    if (tell != null) {
      tell(switch (verdict) {
        PatchAvailable(:final patch) =>
          'Patched ${patch.members.length} '
              '${patch.members.length == 1 ? 'method' : 'methods'} in place '
              '(${clock.elapsedMilliseconds} ms: compile $_compileMs, '
              'module check $_checkMs; ${patch.size} bytes)',
        PatchUnchanged() => 'No code change to apply',
        RestartRequired(:final causes) when causes.single.where == _asked =>
          'Restarting the app on the phone, as asked',
        RestartRequired(:final causes) =>
          'Full reload needed: ${causes.join('; ')}',
      });
      if (verdict is! RestartRequired && kept.isNotEmpty) {
        tell(
          'Kept your app\'s state. The change to ${kept.join(', ')} shows '
          'after a restart (type R and press Enter).',
        );
      }
    }
    return verdict;
  }

  static const _asked = 'restart asked';

  /// A save that cannot be patched does not take the running app away: the
  /// phone is told there is nothing to apply, and goes on with what it has.
  /// Returns null where it has to load the project again: when a restart was
  /// asked for, when the build it runs is not one that can be patched from, or
  /// when this setup patches nothing at all.
  PatchVerdict? _holdBack(
    PatchVerdict verdict,
    String base,
    Set<String> supported,
  ) {
    if (verdict is! RestartRequired ||
        _validator == null ||
        patchMode == 'off' ||
        !supported.contains(PatchFeature.generalBody) ||
        verdict.causes.any((c) => c.reason == RestartReason.staleBase)) {
      return null;
    }
    final from = _builds[base];
    final target = _builds[_digest];
    if (from == null || target == null || from.epoch != target.epoch) {
      return null;
    }
    return PatchUnchanged(target.digest);
  }

  var _compileMs = 0;
  var _checkMs = 0;

  Future<PatchVerdict> _verdict(
    String base,
    String root,
    Set<String> supported,
  ) async {
    await currentManifest();
    // A phone is running this build's module; later saves are patched for it.
    if (_builds.containsKey(root)) _pin(root);
    final planned = _patchFor(base, root, supported);
    final verdict = planned.verdict;
    if (verdict is! PatchAvailable) return verdict;
    if (patchMode == 'off') {
      return RestartRequired([
        const RestartCause(RestartReason.runtimeRejected, 'patches are off'),
      ]);
    }
    RestartRequired restart(RestartReason reason, String where) =>
        RestartRequired([RestartCause(reason, where)]);
    // A module the loader could abort on is never offered, so without a check
    // nothing is.
    final validator = _validator;
    if (validator == null) {
      return restart(RestartReason.runtimeRejected, 'no module check');
    }
    if (!supported.contains(PatchFeature.generalBody)) {
      return restart(RestartReason.unsupportedBody, PatchFeature.generalBody);
    }
    final running = _builds[root];
    if (running == null) return restart(RestartReason.staleBase, root);
    _pin(root);
    final patch = verdict.patch;
    final made = _ready['$base|$root|${patch.target}'];
    final String id;
    final Uint8List bytes;
    final compileClock = Stopwatch()..start();
    final wanted = _specKeys(planned.specs);
    if (made != null &&
        made.memberKeys.length == wanted.length &&
        made.memberKeys.containsAll(wanted)) {
      // Made with the build itself, a moment ago.
      id = made.module;
      bytes = made.bytes;
    } else {
      id = _nextModule();
      try {
        bytes = await _compiler.compilePatch(
          project: this.root,
          package: name,
          work: _work,
          module: id,
          rootModule: running.module,
          members: planned.specs,
          defines: (await _defines()).values,
        );
      } on BytecodePatchUnsupported catch (error) {
        return restart(RestartReason.unsupportedBody, _brief(error.message));
      } on BytecodeCompileException catch (error) {
        await _record(base, running, null, error.message);
        return restart(RestartReason.runtimeRejected, _brief(error.message));
      }
    }
    _compileMs = compileClock.elapsedMilliseconds;
    final checkClock = Stopwatch()..start();
    final digestOfPatch = sha256.convert(bytes).toString();
    final accepted =
        _checked.contains('${running.digest}|$digestOfPatch') ||
        await _accepts(validator, [running.bytes, bytes]);
    if (accepted) _checked.add('${running.digest}|$digestOfPatch');
    _checkMs = checkClock.elapsedMilliseconds;
    if (!accepted) {
      await _record(
        base,
        running,
        bytes,
        'The module check refused the patch.',
      );
      return restart(RestartReason.runtimeRejected, 'module check');
    }
    final digest = sha256.convert(bytes).toString();
    _patches[digest] = bytes;
    while (_patches.length > _patchesKept) {
      _patches.remove(_patches.keys.first);
    }
    if (_checked.length > 64) _checked.clear();
    return PatchAvailable(
      ReloadPatch(
        base: patch.base,
        target: patch.target,
        // The module the phone's objects came from, whatever it patched since.
        baseModule: running.module,
        targetModule: id,
        module: digest,
        size: bytes.length,
        members: [
          for (final member in patch.members)
            PatchMember(
              library: member.library,
              owner: member.owner,
              name: member.name,
              kind: member.kind,
              signature: member.signature,
              body: member.body,
              // The replacement is a function of the patch module.
              features: {...member.features, PatchFeature.generalBody},
            ),
        ],
      ),
    );
  }

  static const _recordsKept = 5;
  var _records = 0;

  /// Keeps what a refused patch was made from, so that it can be looked into.
  /// It holds the project's code and stays on this computer.
  Future<void> _record(
    String base,
    _Build running,
    Uint8List? patch,
    String reason,
  ) async {
    final folder = refused;
    if (folder == null) return;
    try {
      final name =
          '${DateTime.now().millisecondsSinceEpoch}-${_records++ % 1000}';
      final record = await Directory(
        '${folder.path}/$name',
      ).create(recursive: true);
      await File('${record.path}/reason.txt').writeAsString(reason);
      await File('${record.path}/root.bytecode').writeAsBytes(running.bytes);
      if (patch != null) {
        await File('${record.path}/patch.bytecode').writeAsBytes(patch);
      }
      final versions = {
        'root': running.sources,
        'phone': _builds[base]?.sources,
        'saved': _builds[_digest]?.sources,
      };
      for (final MapEntry(key: version, value: sources) in versions.entries) {
        for (final MapEntry(key: library, value: text)
            in (sources ?? const <String, String>{}).entries) {
          final file = File(
            '${record.path}/$version/${library.split('/').skip(1).join('/')}',
          );
          await file.parent.create(recursive: true);
          await file.writeAsString(text);
        }
      }
      final records = [
        await for (final entry in folder.list())
          if (entry is Directory) entry,
      ]..sort((a, b) => a.path.compareTo(b.path));
      for (var i = 0; i < records.length - _recordsKept; i++) {
        await records[i].delete(recursive: true);
      }
      onPatch?.call('Warning: saved the refused patch in ${record.path}');
    } on FileSystemException {
      // Only a record; the save goes on without it.
    }
  }

  /// The patch module with this digest, if it is still kept.
  @override
  Stream<List<int>> readPatch(String digest) {
    final bytes = _patches[digest];
    if (bytes == null) throw StateError('Patch unavailable');
    return Stream.value(bytes);
  }

  static String _brief(String text) {
    final line = text
        .split('\n')
        .firstWhere((l) => l.trim().isNotEmpty, orElse: () => 'failed');
    final clean = line.replaceAll(RegExp(r'[\x00-\x1f\x7f]'), ' ').trim();
    return clean.length > 200 ? clean.substring(0, 200) : clean;
  }

  Future<bool> _accepts(
    PatchModuleValidator validator,
    List<Uint8List> modules,
  ) async {
    try {
      return await validator.accepts(modules);
    } on Object {
      return false;
    }
  }

  /// What the runner needs to do to run the newest build when it holds the one
  /// with digest [base]: apply a patch to the code it has, or restart.
  ///
  /// Only the bodies of methods and functions may differ. The answer is
  /// computed from the sources of the two builds, so it is the same however
  /// many saves came between them.
  PatchVerdict patchSince(
    String base, {
    required Set<String> supported,
    String? root,
  }) => _patchFor(base, root ?? base, supported).verdict;

  /// What the phone that runs [base], with objects made by the build [root],
  /// needs for the current build, and what the patch compiler must put in the
  /// patch for it.
  ///
  /// Whether anything changed is judged from [base]. What the patch holds is
  /// judged from [root], since that is the module the phone loaded: every body
  /// changed since then is replaced again, so each calls the newest copy of
  /// what was added, and every declaration added since then travels with it.
  ({PatchVerdict verdict, List<Map<String, String>> specs, List<String> kept})
  _patchFor(String base, String root, Set<String> supported) {
    var kept = const <String>[];
    ({PatchVerdict verdict, List<Map<String, String>> specs, List<String> kept})
    only(PatchVerdict verdict) =>
        (verdict: verdict, specs: const [], kept: kept);
    final target = _builds[_digest];
    final from = _builds[base];
    final origin = _builds[root] ?? from;
    RestartRequired restart(RestartReason reason, String where) =>
        RestartRequired([RestartCause(reason, where)]);
    if (target == null) return only(restart(RestartReason.staleBase, base));
    if (base == target.digest) return only(PatchUnchanged(target.digest));
    if (from != null && from.epoch != target.epoch) {
      return only(restart(RestartReason.staleBase, _asked));
    }
    if (from == null ||
        origin == null ||
        from.sources == null ||
        origin.sources == null ||
        target.sources == null) {
      return only(restart(RestartReason.staleBase, base));
    }
    if (origin.project != target.project || from.project != target.project) {
      return only(restart(RestartReason.project, 'pubspec, assets or defines'));
    }
    final recent = PatchAnalyzer.analyze(
      before: from.sources!,
      after: target.sources!,
      supported: supported,
      renewFields: host.renewsFields,
    );
    if (recent.isInvalid) {
      return only(restart(RestartReason.declarations, 'source'));
    }
    if (recent.restartRequired) return only(RestartRequired(recent.causes));
    kept = recent.kept;
    // Same libraries, token for token, and the same pubspec, assets, defines and
    // local packages (checked above): the compiled code behaves the same. The
    // new digest only reflects the module id of the new compile.
    if (recent.unchanged) return only(PatchUnchanged(target.digest));
    final all = identical(origin, from)
        ? recent
        : PatchAnalyzer.analyze(
            before: origin.sources!,
            after: target.sources!,
            supported: supported,
            renewFields: host.renewsFields,
          );
    if (all.isInvalid) {
      return only(restart(RestartReason.declarations, 'source'));
    }
    if (all.restartRequired) return only(RestartRequired(all.causes));
    // The phone holds the root with its earlier patches applied. A body it was
    // patched to, and the new source has put back as it was in the root, is
    // missing from the root-to-target difference, so it is added here. Without
    // this, saving a change and then undoing it left the phone on the change.
    final members = _withApplied(
      all.members,
      identical(origin, from)
          ? null
          : PatchAnalyzer.analyze(
              before: origin.sources!,
              after: from.sources!,
              supported: supported,
              renewFields: host.renewsFields,
            ),
    );
    // Only additions, which nothing calls yet.
    if (members.isEmpty) return only(PatchUnchanged(target.digest));
    return (
      verdict: PatchAvailable(
        ReloadPatch(
          base: from.digest,
          target: target.digest,
          baseModule: from.module,
          targetModule: target.module,
          members: members,
        ),
      ),
      specs: _specs(all, members),
      kept: kept,
    );
  }

  /// [now] with the bodies [applied] changed, which are replaced again so the
  /// phone gets them as the new source has them.
  static List<PatchMember> _withApplied(
    List<PatchMember> now,
    PatchAnalysis? applied,
  ) {
    if (applied == null || applied.isInvalid || applied.restartRequired) {
      return now;
    }
    String key(PatchMember m) =>
        '${m.library}|${m.owner}|${m.kind.name}|${m.name}';
    final have = {for (final m in now) key(m)};
    return [
      ...now,
      for (final m in applied.members)
        if (have.add(key(m))) m,
    ];
  }

  static List<Map<String, String>> _specs(
    PatchAnalysis analysis,
    List<PatchMember> members,
  ) => [
    for (final member in members)
      {
        'library': member.library,
        'owner': member.owner,
        'kind': member.kind.name,
        'name': member.name,
      },
    for (final addition in analysis.added) addition.toSpec(),
  ];

  static Set<String> _specKeys(List<Map<String, String>> specs) => {
    for (final s in specs)
      '${s['library']}|${s['owner']}|${s['kind']}|${s['name']}',
  };

  void _remember(
    String digest,
    String module,
    Map<String, String>? sources,
    String project,
    Uint8List bytes,
  ) {
    _builds.remove(digest);
    _builds[digest] = _Build(digest, module, sources, project, bytes, _epoch);
    // The build a runner loaded afresh is kept while patches are made against
    // it, however many saves follow.
    for (final key in _builds.keys.toList()) {
      if (_builds.length <= _buildsKept) break;
      if (!_pinned.contains(key) && key != _running) _builds.remove(key);
    }
  }

  /// Patches made together with their build, for the phone that is likely to
  /// ask: the one whose running build is the one before this and whose module
  /// is the one most recently asked about.
  final _ready = <String, _Ready>{};

  _Plan? _plan(Map<String, String>? sources) {
    if (sources == null || _pinned.isEmpty || patchMode != null) return null;
    final previous = _builds[_digest];
    final rootBuild = _builds[_pinned.last];
    if (previous == null || rootBuild == null || previous.sources == null) {
      return null;
    }
    final recent = PatchAnalyzer.analyze(
      before: previous.sources!,
      after: sources,
      supported: PatchFeature.all,
      renewFields: host.renewsFields,
    );
    if (recent.restartRequired || recent.isInvalid || recent.unchanged) {
      return null;
    }
    if (rootBuild.sources == null) return null;
    final all = identical(previous, rootBuild)
        ? recent
        : PatchAnalyzer.analyze(
            before: rootBuild.sources!,
            after: sources,
            supported: PatchFeature.all,
            renewFields: host.renewsFields,
          );
    if (all.restartRequired || all.isInvalid) return null;
    final members = _withApplied(
      all.members,
      identical(previous, rootBuild)
          ? null
          : PatchAnalyzer.analyze(
              before: rootBuild.sources!,
              after: previous.sources!,
              supported: PatchFeature.all,
              renewFields: host.renewsFields,
            ),
    );
    if (members.isEmpty) return null;
    final specs = _specs(all, members);
    return _Plan(
      baseDigest: previous.digest,
      rootDigest: rootBuild.digest,
      rootModule: rootBuild.module,
      patchModule: _nextModule(),
      specs: specs,
      memberKeys: _specKeys(specs),
    );
  }

  /// Builds that runners hold as their running module. A few are enough: a
  /// runner holds one, and a restart replaces it.
  final _pinned = <String>[];
  static const _pinnedKept = 4;

  void _pin(String digest) {
    _pinned.remove(digest);
    _pinned.add(digest);
    while (_pinned.length > _pinnedKept) {
      _pinned.removeAt(0);
    }
  }

  /// The project's libraries by URI. Part files and non-UTF-8 files make the
  /// build impossible to patch, so they are left out of the answer entirely.
  Future<Map<String, String>?> _librarySources(ProjectFiles files) async {
    final prefix = '${portablePath(root.path)}/lib/';
    final result = <String, String>{};
    try {
      for (final path in files.dartPaths) {
        if (!path.startsWith(prefix)) continue;
        result['package:$name/${path.substring(prefix.length)}'] = await File(
          path,
        ).readAsString();
      }
    } on Object {
      return null;
    }
    return result;
  }

  Future<String> _pubspecKey() async {
    final text = StringBuffer();
    for (final file in const ['pubspec.yaml', 'pubspec.lock']) {
      final f = File('${root.path}/$file');
      if (await f.exists()) text.write(await f.readAsString());
    }
    return sha256.convert(utf8.encode(text.toString())).toString();
  }

  /// True when the files that changed hold exactly what was compiled before.
  Future<bool> _sameContent(ProjectFiles files, DartDefines defines) async {
    final seen = _lastCompiled;
    if (_snapshot == null ||
        _fingerprint == null ||
        _failed ||
        seen == null ||
        _acceptedFiles == null ||
        _definesAtBuild != defines.digest) {
      return false;
    }
    final changes = files.changesSince(seen);
    if (changes.structural) return false;
    if (changes.dart.isEmpty) return true;
    final now = await _hashes(changes.dart);
    for (final path in changes.dart) {
      final known = _contents[path];
      if (known == null || now[path] != known) return false;
    }
    return true;
  }

  Future<Map<String, String?>> _hashes(List<String> paths) async {
    final result = <String, String?>{};
    for (final path in paths) {
      try {
        result[path] = sha256
            .convert(await File(path).readAsBytes())
            .toString();
      } on FileSystemException {
        result[path] = null;
      }
    }
    return result;
  }

  Future<void> _runChecks(DartDefines defines) async {
    await _checkPlugins();
    final unsafe = await badFirebaseKeys(root);
    if (unsafe.isNotEmpty) throw UnsafeFirebaseOptions(unsafe);
    if (allowSecrets) return;
    final found = await scanForSecrets(root, defines: defines);
    if (found.isNotEmpty) throw SecretsInProject(found);
  }

  String? _pluginsOk;

  /// The native packages a project needs change only when its dependencies do,
  /// and finding them reads every package's pubspec, which is most of the time
  /// of a save. The check is repeated when the pubspec, the lock file, the package
  /// configuration or any package's pubspec changed, and always after a failure.
  Future<void> _checkPlugins() async {
    final key = await _dependencyKey();
    if (key != null && key == _pluginsOk) return;
    _pluginsOk = null;
    await checkNativePlugins(host, root, platform: host.targetPlatform);
    _pluginsOk = key;
  }

  Future<String?> _dependencyKey() async {
    try {
      final parts = <String>[host.digest];
      for (final name in const ['pubspec.yaml', 'pubspec.lock']) {
        final file = File('${root.path}/$name');
        parts.add(await file.exists() ? await file.readAsString() : 'no $name');
      }
      final config = await findPackageConfig(root);
      if (config == null) return null;
      final text = await config.readAsString();
      parts.add(text);
      final json = jsonDecode(text);
      final packages = json is Map ? json['packages'] : null;
      if (packages is List) {
        final roots = [
          for (final package in packages)
            if (package is Map && package['rootUri'] is String)
              package['rootUri'] as String,
        ];
        parts.addAll(
          await parallelReads(roots, (uri) async {
            final pubspec = File.fromUri(
              config.uri.resolve('$uri/pubspec.yaml'),
            );
            final stat = await pubspec.stat();
            return '$uri ${stat.modified.microsecondsSinceEpoch} ${stat.size}';
          }),
        );
      }
      return sha256.convert(utf8.encode(parts.join('\u0000'))).toString();
    } on Object {
      return null;
    }
  }

  static bool _isToolBookkeeping(String path) =>
      path.contains('/.dart_tool/') || path.endsWith('/pubspec.lock');

  /// A name no other compile of this source has had, in this run or an earlier
  /// one, since a runner keeps every module it has loaded until it restarts.
  String _nextModule() =>
      'm${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}${_modules++}';

  @override
  Future<AssetBundleManifest?> currentAssets() async {
    await publishedManifest();
    return _assets?.manifest;
  }

  @override
  Stream<List<int>> openAsset(String digest) {
    final file = _assets?.fileFor(digest);
    if (file == null) throw StateError('Asset unavailable');
    return file.openRead();
  }

  @override
  Stream<List<int>> read(String digest) {
    final snapshot = _snapshot;
    if (snapshot == null) throw StateError('No compiled artifact');
    final stream = snapshot.read(digest);
    // A phone is loading this build, so its next save is a patch for it. Know
    // that now rather than at that save, which then needs no extra compile.
    _expectRunning(digest);
    return stream;
  }

  var _warmed = false;
  final bool _warmUp;

  /// The compiler's first rebuild costs more than later ones. One rebuild of
  /// the same sources, made right after the first build and thrown away, pays
  /// that before the first save instead of during it. The compiler takes one
  /// request at a time, so a save made meanwhile waits for it.
  void _warmCompiler(Map<String, String> defines) {
    final entry = File('${root.path}/lib/main.dart');
    unawaited(
      _compiler
          .compile(
            project: root,
            package: name,
            work: _work,
            module: _nextModule(),
            defines: defines,
            changed: [if (entry.existsSync()) entry.uri.toString()],
          )
          .then<void>((_) {}, onError: (Object _) {}),
    );
  }

  /// Gets ready to patch the phone that runs [digest]: later builds make their
  /// patch for it in the same pass, and the module check holds it loaded.
  void _expectRunning(String digest) {
    final build = _builds[digest];
    if (build == null || patchMode == 'off') return;
    _pin(digest);
    final validator = _validator;
    if (validator is ResidentModuleValidator) {
      unawaited(validator.warm(build.bytes));
    }
  }

  /// Runs the module check on a patch made ahead of time and remembers a pass.
  void _checkAhead(String rootDigest, Uint8List patch) {
    final validator = _validator;
    final running = _builds[rootDigest];
    if (validator == null || running == null) return;
    final key = '$rootDigest|${sha256.convert(patch)}';
    unawaited(
      _accepts(validator, [running.bytes, patch]).then((ok) {
        if (ok) _checked.add(key);
      }),
    );
  }

  Future<void> close() async {
    await _validator?.close();
    await _compiler.close();
    await _assets?.delete();
    try {
      await _work.delete(recursive: true);
    } on FileSystemException {}
  }
}

final class _Plan {
  const _Plan({
    required this.baseDigest,
    required this.rootDigest,
    required this.rootModule,
    required this.patchModule,
    required this.specs,
    required this.memberKeys,
  });
  final String baseDigest;
  final String rootDigest;
  final String rootModule;
  final String patchModule;
  final List<Map<String, String>> specs;
  final Set<String> memberKeys;
}

final class _Ready {
  const _Ready(this.module, this.bytes, this.memberKeys);
  final String module;
  final Uint8List bytes;
  final Set<String> memberKeys;
}

final class _Build {
  const _Build(
    this.digest,
    this.module,
    this.sources,
    this.project,
    this.bytes,
    this.epoch,
  );
  final int epoch;
  final String digest;
  final String module;
  final Uint8List bytes;

  /// Null when the sources could not be trusted to match what was compiled.
  final Map<String, String>? sources;

  /// Everything outside the Dart libraries that a patch cannot change.
  final String project;
}
