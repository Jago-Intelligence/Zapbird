import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zapbird_protocol/zapbird_protocol.dart';
import 'package:zapbird_runner/bytecode/bytecode_environment.dart';
import 'package:zapbird_runner/bytecode/project_assets.dart';
import 'package:zapbird_runner/bytecode/project_error.dart';
import 'package:zapbird_runner/connection/preview_controller.dart';
import 'package:zapbird_runtime/zapbird_runtime.dart';
import 'package:zapbird_transport/zapbird_transport.dart';

import 'support/project_switch_fixture.dart';

final host = 'a' * 64;

PairingTicket bytecodeTicket() => PairingTicket.fromJson({
  'schemaVersion': 1,
  'project': 'demo',
  'endpoint': 'https://192.168.1.10:8443',
  'runtime': bytecodeProfile.toJson(),
  'secret': 'a' * 43,
  'expiresAt': DateTime.now()
      .add(const Duration(minutes: 1))
      .millisecondsSinceEpoch,
  'certificate': base64Encode([1, 2, 3]),
});

ArtifactManifest manifestFor(
  List<int> bytes, {
  String? forHost,
  String? assets,
}) => ArtifactManifest.fromJson({
  'schemaVersion': 1,
  'digest': (StreamingDigest()..add(bytes)).close(),
  'size': bytes.length,
  'runtime': bytecodeProfile.toJson(),
  'capabilities': <String>[],
  'entrypoint': {
    'library': 'package:demo/main.dart',
    'function': bytecodeEntryFunction,
  },
  'host': forHost ?? host,
  if (assets != null) 'assets': assets,
});

class _Module implements BytecodeModule {
  _Module(this.entry);
  @override
  final Object? entry;
  bool disposed = false;
  @override
  Future<void> dispose() async => disposed = true;
}

class _Target implements PatchTarget {
  final prepared = <ReloadPatch>[];
  final applied = <ReloadPatch>[];
  bool failApply = false;
  @override
  Set<String> get features => PatchFeature.all;
  @override
  Future<PreparedPatch> prepare(ReloadPatch patch, Uint8List module) async {
    prepared.add(patch);
    return _Prepared(this, patch);
  }
}

class _Prepared implements PreparedPatch {
  _Prepared(this.target, this.patch);
  final _Target target;
  final ReloadPatch patch;
  @override
  Future<AppliedPatch> apply() async {
    if (target.failApply) throw StateError('engine refused');
    target.applied.add(patch);
    return _Applied();
  }

  @override
  Future<void> discard() async {}
}

class _Applied implements AppliedPatch {
  @override
  Future<void> revert() async {}
}

class _Loader implements BytecodeLoader {
  final modules = <_Module>[];
  final loaded = <List<int>>[];
  Object? entry = 'zapbird:application-started';
  void Function()? onLoad;
  @override
  Future<BytecodeModule> load(Uint8List bytes) async {
    onLoad?.call();
    loaded.add(List.of(bytes));
    final module = _Module(entry);
    modules.add(module);
    return module;
  }
}

class _Link implements RunnerLink, AssetLink, PatchLink {
  _Link(List<int> bytes, {String? forHost}) {
    serve(bytes, forHost: forHost);
  }
  late ArtifactManifest manifest;
  late Uint8List bytes;
  PatchVerdict? verdict;
  final patchAsks = <String>[];
  final patchRoots = <String>[];
  bool paired = false;
  Map<String, String>? files;
  AssetBundleManifest? bundle;
  Object? assetFailure;
  int assetDownloads = 0;
  bool buildFailed = false;
  String diagnosticsText = '';
  final restarts = <RestartMode>[];
  FileListing? listing;
  final contents = <String, String>{};
  final writes = <FileWrite>[];
  Object? writeFailure;
  void serve(List<int> next, {String? forHost, Map<String, String>? assets}) {
    bytes = Uint8List.fromList(next);
    files = assets;
    bundle = assets == null ? null : assetManifest_(assets);
    manifest = manifestFor(next, forHost: forHost, assets: bundle?.digest);
  }

  @override
  Future<Uint8List> fetchPatchModule(String digest, int size) async {
    patchDownloads.add(digest);
    return patchModules[digest] ?? Uint8List(size);
  }

  final patchModules = <String, Uint8List>{};
  final patchDownloads = <String>[];
  int fetches = 0;

  @override
  Future<PatchVerdict> patchVerdict(
    String base,
    String root,
    Set<String> features,
  ) async {
    patchAsks.add(base);
    patchRoots.add(root);
    return verdict ??
        RestartRequired([const RestartCause(RestartReason.members, 'x')]);
  }

  @override
  Future<AssetBundleManifest> assetManifest() async => bundle!;
  @override
  Stream<List<int>> assetFile(BundleFile file) {
    assetDownloads++;
    final failure = assetFailure;
    if (failure != null) return Stream.error(failure);
    return Stream.value(utf8.encode(files![file.path]!));
  }

  @override
  bool isClosed = false;
  @override
  bool get canResume => false;
  @override
  bool get canRepair => false;
  @override
  Future<void> repair() async =>
      throw const TransportException('cannot_repair');
  @override
  DateTime? get expiresAt => DateTime.now().add(const Duration(minutes: 15));
  @override
  Future<void> pair() async => paired = true;
  @override
  Future<PreviewStatus> previewStatus() async => PreviewStatus.fromJson({
    'schemaVersion': 1,
    'digest': manifest.digest,
    'error': buildFailed ? 'compile_failed' : null,
  });
  @override
  Future<String> fetchDiagnostics() async => buildFailed ? diagnosticsText : '';
  @override
  Future<PreviewStatus> restart(RestartMode mode) async {
    restarts.add(mode);
    serve([...bytes, 100 + restarts.length], assets: files);
    return previewStatus();
  }

  @override
  Future<FileListing?> listFiles() async => listing;
  @override
  Future<FileContent> readFile(String path) async {
    final text = contents[path]!;
    return FileContent(path, text, 'd' * 64);
  }

  @override
  Future<WriteResult> writeFile(FileWrite write) async {
    final failure = writeFailure;
    if (failure != null) throw failure;
    writes.add(write);
    contents[write.path] = write.content;
    return WriteResult('e' * 64);
  }

  @override
  Future<void> sendLogs(ProjectLogBatch batch) async {}
  @override
  Future<PreviewStatus> waitForPreview({
    String? digest,
    bool failed = false,
  }) async {
    await Future<void>.delayed(const Duration(seconds: 1));
    return previewStatus();
  }

  @override
  Future<ArtifactDownload> fetch() async {
    fetches++;
    return ArtifactDownload(manifest, bytes);
  }

  @override
  Future<void> disconnect() async => isClosed = true;
  @override
  void close() => isClosed = true;
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnsupportedError('${invocation.memberName} is not used');
}

AssetBundleManifest assetManifest_(Map<String, String> files) {
  final entries = [
    for (final entry in files.entries)
      BundleFile.fromJson({
        'path': entry.key,
        'digest': (StreamingDigest()..add(utf8.encode(entry.value))).close(),
        'size': utf8.encode(entry.value).length,
      }),
  ]..sort((a, b) => a.path.compareTo(b.path));
  return AssetBundleManifest.fromJson({
    'schemaVersion': 1,
    'digest': kernelBundleDigest(entries),
    'files': [for (final file in entries) file.toJson()],
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _Loader loader;
  late _Link link;
  late PreviewController controller;
  var created = 0;

  PreviewController build({BytecodeEnvironment? environment}) =>
      PreviewController(
        recentStore: ProjectHistoryStore(),
        bytecode:
            environment ?? BytecodeEnvironment(loader: loader, host: host),
        connectionFactory: (ticket, descriptor) {
          created++;
          expect(descriptor.matches(bytecodeProfile), isTrue);
          return link;
        },
      )..allowApplications = true;

  setUp(() {
    loader = _Loader();
    link = _Link([1, 2, 3]);
    created = 0;
    controller = build();
  });
  tearDown(() {
    controller.dispose();
    ProjectAssetOverlay.replace(null);
  });

  test('a bytecode project is downloaded, verified and loaded', () async {
    expect(await controller.connect(bytecodeTicket()), isTrue);
    expect(link.paired, isTrue);
    expect(loader.loaded, [
      [1, 2, 3],
    ]);
    expect(controller.bytecode, isNotNull);
    expect(controller.runtimeLabel, 'Bytecode app');
    expect(controller.status, startsWith('Verified preview'));
    expect(controller.diagnostic, isNull);
    expect(controller.isKernel, isFalse);
  });

  test('a widget returned by the project can be shown in the runner', () async {
    loader.entry = const SizedBox();
    await controller.connect(bytecodeTicket());
    expect(controller.bytecode!.entry, isA<SizedBox>());
  });

  test('a saved change replaces the running module', () async {
    await controller.connect(bytecodeTicket());
    final first = loader.modules.single;
    link.serve([4, 5, 6, 7]);
    await controller.checkUpdates();
    expect(loader.loaded.last, [4, 5, 6, 7]);
    expect(loader.modules, hasLength(2));
    expect(first.disposed, isTrue);
    expect(loader.modules.last.disposed, isFalse);
  });

  group('a save that can be patched', () {
    late _Target target;
    var reassembled = 0;
    setUp(() {
      controller.dispose();
      target = _Target();
      reassembled = 0;
      controller = PreviewController(
        recentStore: ProjectHistoryStore(),
        bytecode: BytecodeEnvironment(loader: loader, host: host),
        connectionFactory: (ticket, descriptor) => link,
        patchTarget: target,
        reassemble: () async => reassembled++,
      )..allowApplications = true;
    });

    PatchVerdict patchTo(List<int> next) {
      final digest = manifestFor(next).digest;
      return PatchAvailable(
        ReloadPatch(
          base: link.manifest.digest,
          target: digest,
          baseModule: 'm1',
          targetModule: 'm2',
          members: [
            PatchMember(
              library: 'package:demo/main.dart',
              owner: 'Home',
              name: 'build',
              kind: PatchMemberKind.method,
              signature: 'a' * 64,
              body: 'b' * 64,
              features: const {PatchFeature.generalBody},
            ),
          ],
        ),
      );
    }

    test('keeps the session and loads nothing', () async {
      await controller.connect(bytecodeTicket());
      final session = controller.bytecode;
      final first = loader.modules.single;
      final base = link.manifest.digest;
      link.verdict = patchTo([4, 5, 6, 7]);
      link.serve([4, 5, 6, 7]);
      await controller.checkUpdates();
      expect(link.patchAsks, [base]);
      expect(target.applied, hasLength(1));
      expect(loader.loaded, hasLength(1));
      expect(controller.bytecode, same(session));
      expect(first.disposed, isFalse);
      expect(controller.status, contains('state kept'));
      expect(reassembled, 1);
    });

    test('a target supplied by the environment is used', () async {
      controller.dispose();
      controller = PreviewController(
        recentStore: ProjectHistoryStore(),
        bytecode: BytecodeEnvironment(
          loader: loader,
          host: host,
          patchTarget: target,
        ),
        connectionFactory: (ticket, descriptor) => link,
        reassemble: () async => reassembled++,
      )..allowApplications = true;
      await controller.connect(bytecodeTicket());
      link.verdict = patchTo([4, 5, 6, 7]);
      link.serve([4, 5, 6, 7]);
      await controller.checkUpdates();
      expect(target.applied, hasLength(1));
      expect(loader.loaded, hasLength(1));
    });

    test('a patch module is downloaded alone, not the whole build', () async {
      await controller.connect(bytecodeTicket());
      final fetched = link.fetches;
      final module = Uint8List.fromList([9, 8, 7, 6]);
      final digest = (StreamingDigest()..add(module)).close();
      link.patchModules[digest] = module;
      final next = manifestFor([4, 5, 6, 7]);
      link.verdict = PatchAvailable(
        ReloadPatch(
          base: link.manifest.digest,
          target: next.digest,
          baseModule: 'm1',
          targetModule: 'p1',
          module: digest,
          size: module.length,
          members: (patchTo([4, 5, 6, 7]) as PatchAvailable).patch.members,
        ),
      );
      link.serve([4, 5, 6, 7]);
      await controller.checkUpdates();
      expect(target.applied, hasLength(1));
      expect(link.patchDownloads, [digest]);
      expect(link.fetches, fetched, reason: 'no full download');
      expect(link.patchRoots.single, link.patchRoots.first);
      expect(loader.loaded, hasLength(1));
    });

    test('a patch module that does not match its digest is not used', () async {
      await controller.connect(bytecodeTicket());
      final module = Uint8List.fromList([9, 8, 7, 6]);
      final digest = (StreamingDigest()..add(module)).close();
      link.patchModules[digest] = Uint8List.fromList([1, 1, 1, 1]);
      final next = manifestFor([4, 5, 6, 7]);
      link.verdict = PatchAvailable(
        ReloadPatch(
          base: link.manifest.digest,
          target: next.digest,
          baseModule: 'm1',
          targetModule: 'p1',
          module: digest,
          size: module.length,
          members: (patchTo([4, 5, 6, 7]) as PatchAvailable).patch.members,
        ),
      );
      link.serve([4, 5, 6, 7]);
      await controller.checkUpdates();
      expect(target.applied, isEmpty);
      expect(loader.loaded.last, [4, 5, 6, 7]);
    });

    test(
      'an unchanged verdict that names its build needs no download',
      () async {
        await controller.connect(bytecodeTicket());
        final fetched = link.fetches;
        final next = manifestFor([4, 5, 6, 7]);
        link.verdict = PatchUnchanged(next.digest);
        link.serve([4, 5, 6, 7]);
        await controller.checkUpdates();
        expect(link.fetches, fetched);
        expect(loader.loaded, hasLength(1));
        expect(controller.status, contains('no code change'));
      },
    );

    test('restart-required loads the project again as before', () async {
      await controller.connect(bytecodeTicket());
      link.serve([4, 5, 6, 7]);
      await controller.checkUpdates();
      expect(target.applied, isEmpty);
      expect(loader.loaded.last, [4, 5, 6, 7]);
      expect(loader.modules.first.disposed, isTrue);
    });

    test('a refused patch keeps the running preview', () async {
      await controller.connect(bytecodeTicket());
      final session = controller.bytecode;
      target.failApply = true;
      link.verdict = patchTo([4, 5, 6, 7]);
      link.serve([4, 5, 6, 7]);
      await controller.checkUpdates();
      expect(loader.loaded, hasLength(1));
      expect(controller.bytecode, same(session));
      expect(controller.status, contains('previous preview'));
    });

    test(
      'a patch for a different build than the one downloaded is not used',
      () async {
        await controller.connect(bytecodeTicket());
        link.serve([4, 5, 6, 7]);
        link.verdict = patchTo([9, 9, 9]);
        await controller.checkUpdates();
        expect(target.applied, isEmpty);
        expect(loader.loaded.last, [4, 5, 6, 7]);
      },
    );

    test('a second patch is made against the first', () async {
      await controller.connect(bytecodeTicket());
      link.verdict = patchTo([4, 5, 6, 7]);
      link.serve([4, 5, 6, 7]);
      await controller.checkUpdates();
      final afterFirst = link.manifest.digest;
      final members = (link.verdict! as PatchAvailable).patch.members;
      link.serve([4, 5, 6, 8]);
      link.verdict = PatchAvailable(
        ReloadPatch(
          base: afterFirst,
          target: manifestFor([4, 5, 6, 8]).digest,
          baseModule: 'm2',
          targetModule: 'm3',
          members: members,
        ),
      );
      await controller.checkUpdates();
      expect(target.applied, hasLength(2));
      expect(loader.loaded, hasLength(1));
    });
  });

  test(
    'load limit keeps the previous preview and survives new backends',
    () async {
      controller.dispose();
      final budget = BytecodeLoadBudget(maxAttempts: 1);
      final environment = BytecodeEnvironment(
        loader: loader,
        host: host,
        budget: budget,
      );
      controller = build(environment: environment);
      await controller.connect(bytecodeTicket());
      final previous = controller.bytecode;
      link.serve([9, 8, 7]);
      await controller.checkUpdates();
      expect(controller.bytecode, same(previous));
      expect(controller.status, BytecodeRestartRequired.message);
      expect(loader.loaded, hasLength(1));
      expect(loader.modules.single.disposed, isFalse);
      await controller.fullRestart();
      expect(controller.bytecode, same(previous));
      expect(link.restarts, isEmpty);
      expect(await controller.connect(bytecodeTicket()), isFalse);
      expect(controller.bytecode, same(previous));
      expect(created, 1);
      expect(environment.backend().budget, same(budget));
      expect(environment.backend().budget.exhausted, isTrue);
    },
  );

  test('a failed full rebuild keeps the current preview and assets', () async {
    link.serve([1, 2, 3], assets: {'assets/title.txt': 'hello'});
    await controller.connect(bytecodeTicket());
    final previous = controller.bytecode;
    final bundle = controller.projectBundle;
    link.buildFailed = true;
    await controller.fullRestart();
    expect(controller.bytecode, same(previous));
    expect(controller.projectBundle, same(bundle));
    expect(loader.modules.single.disposed, isFalse);
  });

  test(
    'a full rebuild that cannot load restores the previous preview',
    () async {
      link.serve([1, 2, 3], assets: {'assets/title.txt': 'old'});
      await controller.connect(bytecodeTicket());
      final previous = controller.bytecode;
      loader.onLoad = () => throw StateError('entry failed');
      await controller.fullRestart();
      expect(controller.bytecode, same(previous));
      expect(
        await controller.projectBundle!.loadString('assets/title.txt'),
        'old',
      );
      expect(loader.modules.single.disposed, isFalse);
    },
  );

  test('an unchanged project is not loaded again', () async {
    await controller.connect(bytecodeTicket());
    await controller.checkUpdates();
    await controller.checkUpdates();
    expect(loader.modules, hasLength(1));
  });

  test('bytecode for another runner build is not loaded', () async {
    link = _Link([1, 2, 3], forHost: 'b' * 64);
    expect(await controller.connect(bytecodeTicket()), isFalse);
    expect(loader.loaded, isEmpty);
    expect(
      controller.status,
      contains('is not the one your computer is set up for'),
    );
    expect(controller.bytecode, isNull);
  });

  test('a corrupted download is not loaded', () async {
    link.bytes = Uint8List.fromList([9, 9, 9]);
    expect(await controller.connect(bytecodeTicket()), isFalse);
    expect(loader.loaded, isEmpty);
    expect(controller.bytecode, isNull);
  });

  test('a corrupted update keeps the project that is running', () async {
    await controller.connect(bytecodeTicket());
    link.serve([4, 5, 6, 7]);
    link.bytes = Uint8List.fromList([0, 0, 0, 0]);
    await controller.checkUpdates();
    expect(loader.modules, hasLength(1));
    expect(loader.modules.single.disposed, isFalse);
    expect(controller.bytecode, isNotNull);
    expect(controller.status, 'Preview unavailable. Check the local server.');
  });

  test('a runner without the interpreter says so before pairing', () async {
    controller.dispose();
    controller = build(environment: const BytecodeEnvironment.unavailable());
    expect(await controller.connect(bytecodeTicket()), isFalse);
    expect(controller.status, BytecodeUnavailable.message);
    expect(created, 0);
  });

  group('hot reload, hot restart and full restart', () {
    test('a hot reload with nothing new says so and loads nothing', () async {
      await controller.connect(bytecodeTicket());
      await controller.hotReload();
      expect(controller.status, contains('already up to date'));
      expect(loader.modules, hasLength(1));
    });

    test('a hot reload takes new code from the computer', () async {
      await controller.connect(bytecodeTicket());
      link.serve([4, 5, 6, 7]);
      await controller.hotReload();
      expect(loader.loaded.last, [4, 5, 6, 7]);
      expect(controller.status, contains('new code is running'));
      expect(link.restarts, isEmpty);
    });

    test(
      'a hot restart asks the computer for a fresh module and runs it',
      () async {
        await controller.connect(bytecodeTicket());
        await controller.hotRestart();
        expect(link.restarts, [RestartMode.restart]);
        expect(loader.modules, hasLength(2));
        expect(loader.modules.first.disposed, isTrue);
        expect(controller.status, contains('first screen'));
      },
    );

    test(
      'the refresh button restarts instead of loading the same module again',
      () async {
        await controller.connect(bytecodeTicket());
        await controller.refresh();
        expect(link.restarts, [RestartMode.restart]);
        expect(controller.diagnostic, isNull);
        expect(loader.modules, hasLength(2));
      },
    );

    test(
      'a full restart rebuilds from nothing and reloads the assets',
      () async {
        link.serve([1, 2, 3], assets: {'assets/a.json': '{}'});
        await controller.connect(bytecodeTicket());
        final downloads = link.assetDownloads;
        await controller.fullRestart();
        expect(link.restarts, [RestartMode.full]);
        expect(loader.modules, hasLength(2));
        expect(link.assetDownloads, greaterThan(downloads));
        expect(controller.status, contains('Full restart'));
      },
    );

    test(
      'a restart of a project that does not build shows why, and keeps the old one',
      () async {
        await controller.connect(bytecodeTicket());
        link.buildFailed = true;
        link.diagnosticsText = 'lib/main.dart:3:5: Error: Expected a value.';
        await controller.hotRestart();
        expect(controller.log.latestError?.kind, ProjectErrorKind.build);
        expect(
          controller.log.latestError?.details,
          contains('lib/main.dart:3:5'),
        );
        expect(loader.modules, hasLength(1));
        expect(loader.modules.single.disposed, isFalse);
      },
    );

    test(
      'a build error found while saving is shown, then cleared by a good build',
      () async {
        await controller.connect(bytecodeTicket());
        link.buildFailed = true;
        link.diagnosticsText = 'lib/main.dart:9:1: Error: nope';
        await controller.checkUpdates();
        expect(controller.log.latestError?.summary, contains('Error: nope'));
        link.buildFailed = false;
        link.serve([8, 8, 8]);
        await controller.checkUpdates();
        expect(controller.log.latestError, isNull);
        expect(loader.loaded.last, [8, 8, 8]);
      },
    );

    test('a new module clears the old runtime error', () async {
      await controller.connect(bytecodeTicket());
      controller.log.error(StateError('boom'));
      expect(controller.log.latestError, isNotNull);
      link.serve([4, 5, 6, 7]);
      await controller.hotReload();
      expect(controller.log.latestError, isNull);
      expect(controller.log.lastError, isNotNull);
    });
  });

  group('when the computer is gone', () {
    test(
      'going offline keeps the app running with its state in memory',
      () async {
        await controller.connect(bytecodeTicket());
        final module = loader.modules.single;
        await controller.goOffline();
        expect(controller.connected, isFalse);
        expect(controller.offline, isTrue);
        expect(controller.canOpenOffline, isTrue);
        expect(controller.bytecode, isNotNull);
        expect(module.disposed, isFalse);
        expect(link.isClosed, isTrue);
        expect(controller.status, contains('keeps running'));
        expect(controller.projectName, 'demo');
      },
    );

    test('the time of the last build is kept', () async {
      expect(controller.lastBuildAt, isNull);
      await controller.connect(bytecodeTicket());
      final first = controller.lastBuildAt!;
      expect(first.difference(DateTime.now()).inSeconds.abs(), lessThan(5));
      await controller.goOffline();
      expect(controller.lastBuildAt, first);
    });

    test('a connection that drops leaves the app running too', () async {
      await controller.connect(bytecodeTicket());
      link.isClosed = true;
      // It is rejoined by itself, so it is not shown as offline.
      expect(controller.offline, isFalse);
      expect(controller.bytecode, isNotNull);
      expect(loader.modules.single.disposed, isFalse);
    });

    test('while connected it is not offline', () async {
      await controller.connect(bytecodeTicket());
      expect(controller.offline, isFalse);
    });

    test('before any project there is nothing offline', () {
      expect(controller.offline, isFalse);
      expect(controller.canOpenOffline, isFalse);
    });

    test('reloading and restarting say the computer is needed', () async {
      await controller.connect(bytecodeTicket());
      await controller.goOffline();
      await controller.hotReload();
      expect(controller.status, contains('reconnect'));
      await controller.hotRestart();
      expect(controller.status, contains('reconnect'));
      await controller.fullRestart();
      expect(controller.status, contains('reconnect'));
      expect(link.restarts, isEmpty);
      expect(loader.modules, hasLength(1));
      expect(controller.diagnostic, isNull);
    });

    test('closing the project frees it', () async {
      await controller.connect(bytecodeTicket());
      await controller.goOffline();
      await controller.disconnect();
      expect(loader.modules.single.disposed, isTrue);
      expect(controller.bytecode, isNull);
      expect(controller.offline, isFalse);
      expect(controller.lastBuildAt, isNull);
    });

    test('assets stay available while offline', () async {
      link.serve([1, 2, 3], assets: {'a.txt': 'one'});
      await controller.connect(bytecodeTicket());
      await controller.goOffline();
      expect(String.fromCharCodes(ProjectAssetOverlay.lookup('a.txt')!), 'one');
      expect(controller.projectBundle, isNotNull);
    });

    test(
      'terminal logs and editing stop when the computer is let go',
      () async {
        link.listing = const FileListing([]);
        await controller.connect(bytecodeTicket());
        await Future<void>.delayed(Duration.zero);
        expect(controller.editable, isTrue);
        await controller.goOffline();
        expect(controller.editable, isFalse);
        controller.log.print('after');
      },
    );

    test('opening another project replaces the offline one', () async {
      await controller.connect(bytecodeTicket());
      final first = loader.modules.single;
      await controller.goOffline();
      link = _Link([9, 9, 9]);
      await controller.connect(bytecodeTicket());
      expect(first.disposed, isTrue);
      expect(controller.offline, isFalse);
      expect(loader.loaded.last, [9, 9, 9]);
    });

    test('going offline with no project just disconnects', () async {
      await controller.goOffline();
      expect(controller.offline, isFalse);
    });
  });

  group('editing from the phone', () {
    test('editing is offered only when the computer allows it', () async {
      await controller.connect(bytecodeTicket());
      await Future<void>.delayed(Duration.zero);
      expect(controller.editable, isFalse);
      controller.dispose();
      link = _Link([1, 2, 3])..listing = const FileListing([]);
      controller = build();
      await controller.connect(bytecodeTicket());
      await Future<void>.delayed(Duration.zero);
      expect(controller.editable, isTrue);
    });

    test('files are read and written through the connection', () async {
      link.contents['lib/main.dart'] = 'void main() {}';
      await controller.connect(bytecodeTicket());
      final file = await controller.readFile('lib/main.dart');
      expect(file.content, 'void main() {}');
      await controller.writeFile(FileWrite('lib/main.dart', 'x', file.digest));
      expect(link.writes.single.content, 'x');
    });
  });

  group('assets', () {
    test('the assets are in place before the project starts', () async {
      link.serve([1, 2, 3], assets: {'assets/backend.json': '{"mode":"demo"}'});
      final seen = <String?>[];
      loader.onLoad = () => seen.add(
        ProjectAssetOverlay.lookup('assets/backend.json') == null
            ? null
            : 'present',
      );
      await controller.connect(bytecodeTicket());
      expect(seen, ['present']);
      expect(controller.projectBundle, isNotNull);
      expect(controller.status, startsWith('Verified preview'));
    });

    test('a project without assets has no bundle', () async {
      await controller.connect(bytecodeTicket());
      expect(controller.projectBundle, isNull);
      expect(link.assetDownloads, 0);
    });

    test('new assets replace the old ones with the new project', () async {
      link.serve([1, 2, 3], assets: {'a.txt': 'one'});
      await controller.connect(bytecodeTicket());
      final first = controller.projectBundle;
      link.serve([4, 5, 6, 7], assets: {'a.txt': 'two'});
      await controller.checkUpdates();
      expect(controller.projectBundle, isNot(same(first)));
      expect(String.fromCharCodes(ProjectAssetOverlay.lookup('a.txt')!), 'two');
    });

    test('assets that cannot be fetched keep the running project', () async {
      link.serve([1, 2, 3], assets: {'a.txt': 'one'});
      await controller.connect(bytecodeTicket());
      link.serve([4, 5, 6, 7], assets: {'a.txt': 'two'});
      link.assetFailure = StateError('stalled');
      await controller.checkUpdates();
      expect(loader.modules, hasLength(1));
      expect(String.fromCharCodes(ProjectAssetOverlay.lookup('a.txt')!), 'one');
      expect(controller.bytecode, isNotNull);
    });

    test('a project that fails to start gives the old assets back', () async {
      final flaky = _FlakyLoader();
      controller.dispose();
      controller = build(
        environment: BytecodeEnvironment(loader: flaky, host: host),
      );
      link.serve([1, 2, 3], assets: {'a.txt': 'one'});
      await controller.connect(bytecodeTicket());
      flaky.fail = StateError('nope');
      link.serve([4, 5, 6, 7], assets: {'a.txt': 'two'});
      await controller.checkUpdates();
      expect(String.fromCharCodes(ProjectAssetOverlay.lookup('a.txt')!), 'one');
    });

    test('disconnecting clears them', () async {
      link.serve([1, 2, 3], assets: {'a.txt': 'one'});
      await controller.connect(bytecodeTicket());
      await controller.disconnect();
      expect(ProjectAssetOverlay.lookup('a.txt'), isNull);
      expect(controller.projectBundle, isNull);
    });
  });

  test('a release build says kernel projects need bytecode instead', () async {
    controller.dispose();
    controller = PreviewController(
      recentStore: ProjectHistoryStore(),
      kernelAllowed: false,
      connectionFactory: (ticket, descriptor) {
        created++;
        return link;
      },
    )..allowApplications = true;
    expect(await controller.connect(projectTicket('demo')), isFalse);
    expect(controller.status, contains('--runtime bytecode'));
    expect(created, 0);
  });

  test('bytecode projects need Trusted Flutter apps', () async {
    controller.allowApplications = false;
    expect(await controller.connect(bytecodeTicket()), isFalse);
    expect(controller.status, contains('Trusted Flutter apps'));
    expect(loader.loaded, isEmpty);
  });

  test('disconnecting disposes the module', () async {
    await controller.connect(bytecodeTicket());
    await controller.disconnect();
    expect(loader.modules.single.disposed, isTrue);
    expect(controller.bytecode, isNull);
    expect(link.isClosed, isTrue);
  });

  test('a project that cannot start says why and is not retried', () async {
    final loader = _FlakyLoader();
    controller.dispose();
    controller = build(
      environment: BytecodeEnvironment(loader: loader, host: host),
    );
    await controller.connect(bytecodeTicket());
    expect(loader.attempts, 1);
    loader.fail = StateError('library is already loaded');
    link.serve([4, 5, 6, 7]);
    await controller.checkUpdates();
    expect(loader.attempts, 2);
    expect(controller.status, startsWith('Could not start the project'));
    expect(controller.status, contains('already loaded'));
    // The same artifact is not tried every second.
    await controller.checkUpdates();
    await controller.checkUpdates();
    expect(loader.attempts, 2);
    // A different one is, and so is a tap on refresh.
    link.serve([8, 9]);
    loader.fail = null;
    await controller.checkUpdates();
    expect(loader.attempts, 3);
    expect(controller.status, startsWith('Verified preview'));
  });

  test('refresh tries a failed project again', () async {
    final loader = _FlakyLoader();
    controller.dispose();
    controller = build(
      environment: BytecodeEnvironment(loader: loader, host: host),
    );
    await controller.connect(bytecodeTicket());
    loader.fail = StateError('nope');
    link.serve([4, 5, 6, 7]);
    await controller.checkUpdates();
    expect(loader.attempts, 2);
    loader.fail = null;
    await controller.refresh();
    expect(loader.attempts, 3);
    expect(controller.status, contains('Hot restart'));
    expect(controller.diagnostic, isNull);
  });

  test('a module that fails to load leaves nothing running', () async {
    final failing = _FailingLoader();
    controller.dispose();
    controller = build(
      environment: BytecodeEnvironment(loader: failing, host: host),
    );
    expect(await controller.connect(bytecodeTicket()), isFalse);
    expect(controller.bytecode, isNull);
  });
}

class _FlakyLoader implements BytecodeLoader {
  int attempts = 0;
  Object? fail;
  @override
  Future<BytecodeModule> load(Uint8List bytes) async {
    attempts++;
    final error = fail;
    if (error != null) throw error;
    return _Module('zapbird:application-started');
  }
}

class _FailingLoader implements BytecodeLoader {
  @override
  Future<BytecodeModule> load(Uint8List bytes) =>
      Future.error(StateError('bad bytecode'));
}
