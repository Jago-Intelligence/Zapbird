import 'package:zapbird_protocol/zapbird_protocol.dart';
import 'package:zapbird_runner/bytecode/project_log.dart';
import 'package:zapbird_runner/connection/preview_controller.dart';
import 'package:zapbird_transport/zapbird_transport.dart';

final digestA = 'a' * 64;
final digestB = 'b' * 64;

class FakeEditController extends PreviewController {
  FakeEditController({Map<String, String>? files})
    : files = files ?? {'lib/main.dart': 'void main() {}'},
      super(log: ProjectLog());

  final Map<String, String> files;
  final writes = <FileWrite>[];
  final calls = <String>[];
  bool allowed = true;
  bool isConnected = true;
  bool isOffline = false;
  DateTime? builtAt;
  final disconnects = <String>[];
  Object? readFailure;
  Object? writeFailure;
  String digest = digestA;

  @override
  String? get projectName => 'demoapp';

  @override
  bool get connected => isConnected;

  @override
  bool get offline => isOffline;

  @override
  bool get canOpenOffline => isOffline && !busy;

  @override
  DateTime? get lastBuildAt => builtAt;

  @override
  Future<void> disconnect() async => disconnects.add('close');

  @override
  Future<void> goOffline() async => disconnects.add('offline');

  @override
  bool get editable => allowed;

  @override
  Future<FileListing?> listFiles() async {
    if (!allowed) return null;
    return FileListing([
      for (final entry in files.entries)
        EditableFile(entry.key, entry.value.length, digest),
    ]);
  }

  @override
  Future<FileContent> readFile(String path) async {
    final failure = readFailure;
    if (failure != null) throw failure;
    return FileContent(path, files[path] ?? '', digest);
  }

  @override
  Future<WriteResult> writeFile(FileWrite write) async {
    final failure = writeFailure;
    if (failure != null) throw failure;
    writes.add(write);
    files[write.path] = write.content;
    digest = digest == digestA ? digestB : digestA;
    return WriteResult(digest);
  }

  @override
  Future<void> hotReload() async => calls.add('reload');

  @override
  Future<void> hotRestart() async => calls.add('restart');

  @override
  Future<void> fullRestart() async => calls.add('full');
}

TransportException failure(String code) => TransportException(code);
