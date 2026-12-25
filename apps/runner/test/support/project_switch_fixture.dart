import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:zapbird_protocol/zapbird_protocol.dart';
import 'package:zapbird_runner/history/recent_project_store.dart';
import 'package:zapbird_runner/kernel/kernel_host.dart';
import 'package:zapbird_runtime/zapbird_runtime.dart';
import 'package:zapbird_transport/zapbird_transport.dart';

PairingTicket projectTicket(String name) => PairingTicket.fromJson({
  'schemaVersion': 1,
  'project': name,
  'endpoint': 'https://192.168.1.10:8443',
  'runtime': kernelProfile.toJson(),
  'secret': 'a' * 43,
  'expiresAt': DateTime.now()
      .add(const Duration(minutes: 1))
      .millisecondsSinceEpoch,
  'certificate': base64Encode([1, 2, 3]),
});

class ProjectLink implements RunnerLink {
  ProjectLink(this.name, this.events) {
    final plugins = NativePluginManifest.fromJson({
      'schemaVersion': 1,
      'platforms': {'ios': <String, String>{}, 'android': <String, String>{}},
    });
    files = {
      'kernel_blob.bin': utf8.encode('program-$name'),
      NativePluginManifest.bundlePath: plugins.encode(),
    };
    final entries = files.entries
        .map(
          (e) => BundleFile.fromJson({
            'path': e.key,
            'digest': (StreamingDigest()..add(e.value)).close(),
            'size': e.value.length,
          }),
        )
        .toList();
    manifest = KernelBundleManifest.fromJson({
      'schemaVersion': 1,
      'runtime': kernelProfile.toJson(),
      'digest': kernelBundleDigest(entries),
      'flutter': {'version': '3.41.7', 'dart': '3.11.5', 'engine': 'd' * 40},
      'files': entries.map((e) => e.toJson()).toList(),
    });
  }
  final String name;
  final List<String> events;
  late final Map<String, List<int>> files;
  late final KernelBundleManifest manifest;
  Completer<void>? pairGate;
  Completer<void>? manifestGate;
  Completer<void>? updateGate;
  Object? pairFailure;
  Object? downloadFailure;
  Completer<KernelUpdateList>? waiting;
  int waits = 0, resumes = 0;
  final updates = <KernelUpdate>[];
  List<int> updateBytes = [1];
  @override
  bool isClosed = false;
  @override
  bool canResume = false;
  @override
  bool get canRepair => false;
  @override
  Future<void> repair() async =>
      throw const TransportException('cannot_repair');
  @override
  DateTime? get expiresAt => DateTime.now().add(const Duration(minutes: 15));
  @override
  Future<void> pair() async {
    events.add('pair:$name');
    await pairGate?.future;
    if (pairFailure != null) throw pairFailure!;
  }

  @override
  Future<void> enableResume() async {
    canResume = true;
  }

  @override
  Future<KernelBundleManifest> bundleManifest() async {
    await manifestGate?.future;
    return manifest;
  }

  @override
  Stream<List<int>> bundleFile(BundleFile file) async* {
    if (downloadFailure != null) throw downloadFailure!;
    yield files[file.path]!;
  }

  @override
  Future<KernelUpdateList> updateList() async {
    await updateGate?.future;
    return KernelUpdateList.fromJson({
      'schemaVersion': 1,
      'base': manifest.digest,
      'epoch': 0,
      'updates': updates.map((update) => update.toJson()).toList(),
      'error': null,
      'errorMessage': null,
    });
  }

  @override
  Future<KernelUpdateList> waitForUpdates({
    required String base,
    required int after,
    required bool failed,
    required int epoch,
  }) {
    waits++;
    events.add('wait:$name');
    return (waiting ??= Completer<KernelUpdateList>()).future;
  }

  @override
  Future<void> disconnect() async {
    events.add('disconnect:$name');
    canResume = false;
    close();
  }

  @override
  void close() {
    isClosed = true;
  }

  @override
  Future<void> resume() async {
    resumes++;
    isClosed = false;
  }

  @override
  Future<void> renew() async {}
  @override
  Future<void> attach(KernelAttachRequest request) async {}
  @override
  Future<void> requestRebase() async {
    events.add('rebase:$name');
  }

  @override
  Stream<List<int>> updateFile(KernelUpdate update) =>
      Stream.value(updateBytes);
  @override
  Future<KernelReloadResult> reloadOnServer(
    KernelReloadRequest request,
  ) async => throw UnsupportedError('No reload expected');
  @override
  Future<String> fetchDiagnostics() async => '';
  @override
  Future<PreviewStatus> restart(RestartMode mode) async =>
      throw UnsupportedError('Kernel project');
  @override
  Future<FileListing?> listFiles() async => null;
  @override
  Future<FileContent> readFile(String path) async =>
      throw UnsupportedError('Kernel project');
  @override
  Future<WriteResult> writeFile(FileWrite write) async =>
      throw UnsupportedError('Kernel project');
  @override
  Future<PreviewStatus> previewStatus() async =>
      throw UnsupportedError('Kernel project');
  @override
  Future<void> sendLogs(ProjectLogBatch batch) async {}
  @override
  Future<PreviewStatus> waitForPreview({
    String? digest,
    bool failed = false,
  }) async => throw UnsupportedError('Kernel project');
  @override
  Future<ArtifactDownload> fetch() async =>
      throw UnsupportedError('Kernel project');
}

class ProjectHost implements KernelHost {
  ProjectHost(this.events);
  final List<String> events;
  final launches = <String>[];
  Completer<void>? launchGate;
  bool failClose = false;
  @override
  void Function()? onClosed;
  @override
  void Function()? onRestart;
  @override
  Future<void> launch(
    Directory bundle, {
    bool present = true,
    bool force = false,
  }) async {
    final program = await File(
      '${bundle.path}/flutter_assets/kernel_blob.bin',
    ).readAsString();
    events.add('launch:$program');
    launches.add(program);
    await launchGate?.future;
  }

  @override
  Future<void> close() async {
    events.add('close');
    if (failClose) throw StateError('native close failed');
  }

  @override
  Future<bool> show() async => true;
  @override
  Future<void> notify(String message) async {
    events.add('notice:$message');
  }

  @override
  Future<void> showError(String message) async {
    events.add('error:$message');
  }

  @override
  Future<void> hideError() async {}
}

class ProjectHistoryStore extends RecentProjectStore {
  List<String> projects = [];
  @override
  Future<List<String>> load() async => List.of(projects);
  @override
  Future<bool> save(List<String> value) async {
    projects = List.of(value);
    return true;
  }
}
